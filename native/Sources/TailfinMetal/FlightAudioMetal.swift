#if os(macOS)
import Foundation
import AVFoundation
import TailfinCore

/// An opt-in local audio adapter. No asset URLs or outbound requests.
@MainActor final class FlightAudioMetal {
    private struct Voice {
        let player:AVAudioPlayerNode
        let speed:AVAudioUnitVarispeed
        let band:AVAudioUnitEQ
        func aim(volume:Double,rate:Double=1,pan:Double=0,hz:Double?=nil) {
            player.volume=Float(max(0,min(1,volume)))
            player.pan=Float(max(-1,min(1,pan)))
            speed.rate=Float(max(0.25,min(4,rate)))
            if let hz {band.bands[0].frequency=Float(max(20,min(18_000,hz)))}
        }
    }
    private let engine:AVAudioEngine
    private let fan:[Voice],nacelles:[[Voice]],wind:Voice,piston:Voice,cabin:Voice,glass:Voice
    private let hasPiston,hasCabin:Bool
    private let localAssets:URL?
    private var radio=CabinRadio()
    private var radioPlayer:AVAudioPlayer?
    private var flapPlayer:AVAudioPlayer?
    private var motor=FlightAudio.FlapMotor()
    private let flapAsset:URL?
    private var playing=false
    private var flightMix=FlightAudioMix()
    private let thunderPlayer=AVAudioPlayerNode()
    private var thunderQueue=FlightThunder.Queue()
    private var thunderRender:Task<Void,Never>?
    private var generation:UInt64=0
    private var burstSeed:UInt32=191
    private var lastUpdate = -1.0
    enum Issue:Error {case format,asset}

    init(localAssets:URL?)throws {
        self.localAssets=localAssets
        flapAsset=try localAssets.flatMap { base -> URL? in
            let url=base.standardizedFileURL.resolvingSymlinksInPath().appendingPathComponent("flaps.mp3")
            guard FileManager.default.fileExists(atPath:url.path) else {return nil}
            let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard info.isRegularFile==true,info.isSymbolicLink != true,let size=info.fileSize,(1...12_000_000).contains(size)
            else {throw Issue.asset}
            return url
        }
        guard let format=AVAudioFormat(standardFormatWithSampleRate:48_000,channels:1),
              let harmonic=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:2400),
              let noise=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:96_000),
              let tone=harmonic.floatChannelData?[0],let air=noise.floatChannelData?[0]
        else {throw Issue.format}
        harmonic.frameLength=2400
        for i in 0..<2400 {
            let phase=Double(i)*2*Double.pi*40/48_000
            tone[i]=Float(FlightAudio.fanPartials.reduce(0) { $0+$1.1*sin(phase*Double($1.0)) }*0.29)
        }
        noise.frameLength=96_000
        var state:UInt32=85,brown=0.0
        for i in 0..<96_000 {
            state=1664525 &* state &+ 1013904223
            let n=Double(state>>8)/8_388_608-1
            brown=(brown+0.025*n)/1.025
            let edge=min(1,Double(min(i,95_999-i))/480)
            air[i]=Float(2.8*brown*edge)
        }
        let engine=AVAudioEngine()
        self.engine=engine
        func make(_ loop:AVAudioPCMBuffer,filter:Bool=false)->Voice {
            let player=AVAudioPlayerNode(),rate=AVAudioUnitVarispeed(),eq=AVAudioUnitEQ(numberOfBands:1)
            for node in [player,rate,eq] as [AVAudioNode] {engine.attach(node)}
            eq.bands[0].filterType = .bandPass
            eq.bands[0].frequency=109
            eq.bands[0].bandwidth=1.25
            eq.bands[0].bypass = !filter
            engine.connect(player,to:rate,format:loop.format)
            engine.connect(rate,to:eq,format:loop.format)
            engine.connect(eq,to:engine.mainMixerNode,format:loop.format)
            player.volume=0
            player.scheduleBuffer(loop,at:nil,options:.loops)
            return Voice(player:player,speed:rate,band:eq)
        }
        func local(_ name:String,overlap:Double)throws -> AVAudioPCMBuffer? {
            guard let localAssets else {return nil}
            let base=localAssets.standardizedFileURL.resolvingSymlinksInPath()
            let url=base.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath:url.path) else {return nil}
            let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard info.isRegularFile==true,info.isSymbolicLink != true,let bytes=info.fileSize,(1...12_000_000).contains(bytes)
            else {throw Issue.asset}
            let file=try AVAudioFile(forReading:url)
            let format=file.processingFormat
            guard (1...2).contains(format.channelCount),(8_000...48_000).contains(format.sampleRate),
                  file.length>0,Double(file.length)<=format.sampleRate*45,
                  let pcm=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(file.length))
            else {throw Issue.asset}
            try file.read(into:pcm)
            let frames=Int(pcm.frameLength)
            let shortened=frames-FlightAudio.overlapLength(frames:frames,sampleRate:format.sampleRate,seconds:overlap)
            guard shortened>0,let from=pcm.floatChannelData,
                  let loop=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(shortened)),
                  let to=loop.floatChannelData else {throw Issue.asset}
            loop.frameLength=AVAudioFrameCount(shortened)
            for channel in 0..<Int(format.channelCount) {
                let data=Array(UnsafeBufferPointer(start:from[channel],count:frames))
                FlightAudio.overlapLoop(data,sampleRate:format.sampleRate,seconds:overlap).withUnsafeBufferPointer {
                    to[channel].update(from:$0.baseAddress!,count:shortened)
                }
            }
            return loop
        }
        let recordedPiston=try local("piston.mp3",overlap:0.59),recordedCabin=try local("cabin.mp3",overlap:1.12)
        let droplets=FlightAudio.droplets(sampleRate:48_000)
        guard let stereo=AVAudioFormat(standardFormatWithSampleRate:48_000,channels:2),
              let rain=AVAudioPCMBuffer(pcmFormat:stereo,frameCapacity:AVAudioFrameCount(droplets.left.count)),
              let channels=rain.floatChannelData else {throw Issue.format}
        rain.frameLength=AVAudioFrameCount(droplets.left.count)
        for (channel,values) in [droplets.left,droplets.right].enumerated() {
            values.withUnsafeBufferPointer {channels[channel].update(from:$0.baseAddress!,count:$0.count)}
        }
        hasPiston=recordedPiston != nil;hasCabin=recordedCabin != nil
        fan=[make(harmonic),make(harmonic)]
        nacelles=(0..<2).map {_ in (0..<4).map {_ in make(noise,filter:true)}}
        wind=make(noise,filter:true);glass=make(rain)
        piston=make(recordedPiston ?? harmonic);cabin=make(recordedCabin ?? noise,filter:true)
        engine.attach(thunderPlayer)
        guard let thunderFormat=AVAudioFormat(standardFormatWithSampleRate:24000,channels:2) else {throw Issue.format}
        engine.connect(thunderPlayer,to:engine.mainMixerNode,format:thunderFormat)
        engine.mainMixerNode.outputVolume=0.25
    }

    func toggle()throws {
        if playing {clearThunder(stop:true);engine.pause();flapPlayer?.stop();playing=false;return}
        try engine.start()
        for v in fan+nacelles.flatMap({$0})+[wind,piston,cabin,glass] where !v.player.isPlaying {v.player.play()}
        playing=true;lastUpdate = -1
    }

    func clearThunder(stop:Bool=false) {
        thunderQueue.clear()
        generation &+= 1
        thunderRender?.cancel();thunderRender=nil
        if stop {thunderPlayer.stop()}
    }
    func stormAudio(event:FlightThunder.Arrival?,cabin:Bool,dt:Double,active:Bool) {
        guard playing && active else {if !active {clearThunder()};return}
        if let event {thunderQueue.add(event)}
        guard let arrival=thunderQueue.step(dt).last,thunderRender==nil else {return}
        let ticket=generation
        burstSeed=1664525 &* burstSeed &+ 1013904223
        let seed=burstSeed
        thunderRender=Task.detached(priority:.utility) { [weak self] in
            let pcm=ThunderPCM.render(proximity:arrival.proximity,pan:arrival.pan,cabin:cabin,seed:seed)
            guard !Task.isCancelled else {return}
            await self?.playThunder(pcm,ticket:ticket)
        }
    }

    private func playThunder(_ pcm:FlightThunder.Noise,ticket:UInt64) {
        guard generation==ticket else {return}
        thunderRender=nil
        guard playing,!pcm.left.isEmpty,
              let format=AVAudioFormat(standardFormatWithSampleRate:24000,channels:2),
              let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(pcm.left.count)),
              let channel=buffer.floatChannelData else {return}
        buffer.frameLength=AVAudioFrameCount(pcm.left.count)
        pcm.left.withUnsafeBufferPointer {channel[0].update(from:$0.baseAddress!,count:$0.count)}
        pcm.right.withUnsafeBufferPointer {channel[1].update(from:$0.baseAddress!,count:$0.count)}
        thunderPlayer.scheduleBuffer(buffer,at:nil,options:.interrupts)
        thunderPlayer.play()
    }

    var radioStation:CabinRadio.Station {radio.station}
    var radioPhase:CabinRadio.Phase {radio.phase}
    var radioVolume:Double {radio.volume}
    var effectsVolume:Double {flightMix.effects}
    func changeEffectsVolume(_ value:Double) {flightMix.setEffectsVolume(value)}
    func changeRadioVolume(_ volume:Double)->String {
        radio.setVolume(volume)
        radioPlayer?.volume=Float(radio.gain(muted:false))
        return "Radio volume "+String(Int((radio.volume*100).rounded()))+"%"
    }
    func nextStation()->String {
        _=radio.advance().map(startStation)
        return stationStatus
    }
    func selectStation(_ station:CabinRadio.Station)->String {
        _=radio.select(station).map(startStation)
        return stationStatus
    }
    private var stationStatus:String {
        let label=radio.station.metadata.label
        switch radio.phase {
        case .off: return label
        case .error: return label+" · no playable local file"
        default: return label+" · local audio"
        }
    }
    private func startStation(_ ticket:UInt64) {
        radioPlayer?.stop();radioPlayer=nil
        guard radio.station != .off else {return}
        do {
            guard let directory=localAssets else {throw Issue.asset}
            let url=directory.standardizedFileURL.resolvingSymlinksInPath()
                .appendingPathComponent(radio.station.rawValue+".mp3")
            let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard info.isRegularFile==true,info.isSymbolicLink != true,let bytes=info.fileSize,(1...20_000_000).contains(bytes)
            else {throw Issue.asset}
            let player=try AVAudioPlayer(contentsOf:url)
            guard player.duration.isFinite,(0.1...1200).contains(player.duration) else {throw Issue.asset}
            player.numberOfLoops = -1
            player.volume=0
            guard player.prepareToPlay(),player.play() else {throw Issue.asset}
            radio.report(.playing,ticket:ticket)
            player.volume=Float(radio.gain(muted:false))
            radioPlayer=player
        } catch {radio.report(.error,ticket:ticket)}
    }
    private func stopFlaps() {
        guard let player=flapPlayer else {return}
        flapPlayer=nil
        player.setVolume(0,fadeDuration:0.18)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds:180_000_000)
            player.stop()
        }
    }
    func update(_ t:FlightAudio.Targets,now:Double,paused:Bool,aircraft:FlightAirframe,mode:FlightCameraMode,selectedFlaps:Double) {
        let action=motor.update(aircraft:aircraft,mode:mode,selectedFlaps:selectedFlaps)
        if playing {
            switch action {
            case .silent: break
            case .stop: stopFlaps()
            case .play(let level):
                stopFlaps()
                if let flapAsset,let player=try? AVAudioPlayer(contentsOf:flapAsset),
                   player.duration.isFinite,(0.05...45).contains(player.duration) {
                    player.volume=Float(level*0.45*(flightMix.effects/FlightAudioMix.defaultEffects)*radio.duck*(paused ? 0.24 : 1))
                    if player.prepareToPlay(),player.play() {flapPlayer=player}
                }
            }
        }
        guard playing,now-lastUpdate>=0.045 else {return}
        lastUpdate=now
        let gain=flightMix.update(now:now,playingRadio:radio.phase == .playing,radioVolume:radio.volume,paused:paused,muted:false)
        // Keep the established native default level; upstream nodes and mixer differ.
        engine.mainMixerNode.outputVolume=Float(gain*(0.25/(FlightAudioMix.master*FlightAudioMix.defaultEffects)))
        for i in fan.indices {
            let f=t.fans[i]
            fan[i].aim(volume:f.level*f.tone,rate:f.hz/40,pan:f.pan)
            let gains=[f.jetGain,f.shearGain,f.inletGain,f.spoolGain]
            let frequencies=[f.jetHz,f.shearHz,f.inletHz,f.spoolHz]
            for j in 0..<4 {nacelles[i][j].aim(volume:f.level*gains[j]*0.07,pan:f.pan,hz:frequencies[j])}
        }
        wind.aim(volume:(t.flow+t.speed*0.25)*t.windGain,hz:t.windHz)
        piston.aim(volume:t.pistonGain*(hasPiston ? 0.40 : 0.16),rate:hasPiston ? t.pistonRate : t.chopHz/40)
        cabin.aim(volume:t.cabinGain*(hasCabin ? 0.30 : 0.10),hz:165)
        glass.aim(volume:t.glassGain)
    }
}
#endif
