#if os(macOS)
import Foundation
import AVFoundation
import TailfinCore

// Created outside the main actor: AVAudioEngine calls this block on the render thread.
private func windSource(format:AVAudioFormat, channel:SlipstreamChannel)->AVAudioSourceNode {
    AVAudioSourceNode(format:format) { silence, _, frames, buffers in
        let list=UnsafeMutableAudioBufferListPointer(buffers)
        let bytes=Int(frames)*MemoryLayout<Float>.stride
        guard list.count==2,Int(list[0].mDataByteSize)>=bytes,Int(list[1].mDataByteSize)>=bytes,
              let left=list[0].mData,let right=list[1].mData else {return -50}
        silence.pointee=false
        channel.render(count:Int(frames),left:left.assumingMemoryBound(to:Float.self),
                       right:right.assumingMemoryBound(to:Float.self))
        return 0
    }
}

/// Local by default. Only a separately authorized live station can start a stream.
@MainActor final class FlightAudioMetal {
    private struct Voice {
        let player:AVAudioPlayerNode
        let speed:AVAudioUnitVarispeed
        let band:AVAudioUnitEQ
        static func width(_ q:Double)->Float {
            // AVAudioUnitEQ uses octaves rather than the source biquad Q.
            Float(max(0.05,min(5,2*asinh(0.5/q)/log(2.0))))
        }
        func aim(volume:Double,rate:Double=1,pan:Double=0,hz:Double?=nil,q:Double?=nil) {
            player.volume=Float(max(0,min(1,volume)))
            player.pan=Float(max(-1,min(1,pan)))
            speed.rate=Float(max(0.25,min(4,rate)))
            if let hz {band.bands[0].frequency=Float(max(20,min(18_000,hz)))}
            if let q {band.bands[0].bandwidth=Self.width(q)}
        }
    }
    private let engine:AVAudioEngine
    private let isolation:AVAudioUnitEQ
    private let fan:[Voice],nacelles:[[Voice]],piston:Voice?,cabin:Voice,glass:Voice
    private let crank:Voice,turbo:Voice,air:Voice,cloud:Voice,rainfall:Voice,beep:Voice,avionics:Voice
    private let hasCabin:Bool
    private let wind:SlipstreamChannel
    private var motion=FlightAirMotion()
    private var previousMix:FlightAudio.Targets?
    private let localAssets:URL?
    private var radio=CabinRadio()
    private var radioPlayer:AVAudioPlayer?
    private let internetRadio:Bool
    private let originalAudioUnlock:Bool
    private var streamPlayer:AVPlayer?
    private var streamMonitor:Task<Void,Never>?
    private var streamNotice:String?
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
    private var soundClock=FlightSoundscape.Clock()
    private var controls:FlightSoundscape.Targets?
    private var muted=false
    enum Issue:Error {case format,asset}

    init(localAssets:URL?,internetRadio:Bool=false,originalAudioUnlock:Bool=false)throws {
        self.localAssets=localAssets
        self.internetRadio=internetRadio;self.originalAudioUnlock=originalAudioUnlock
        flapAsset=try localAssets.flatMap { base -> URL? in
            let url=base.standardizedFileURL.resolvingSymlinksInPath().appendingPathComponent("flaps.mp3")
            guard FileManager.default.fileExists(atPath:url.path) else {return nil}
            let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard info.isRegularFile==true,info.isSymbolicLink != true,let size=info.fileSize,(1...12_000_000).contains(size)
            else {throw Issue.asset}
            return url
        }
        guard let mono=AVAudioFormat(standardFormatWithSampleRate:48_000,channels:1),
              let stereo=AVAudioFormat(standardFormatWithSampleRate:48_000,channels:2)
        else {throw Issue.format}
        // Offset each loop once, before playback. There is no PCM allocation on a draw.
        func pcm(_ left:[Float],_ right:[Float]?=nil,offset:Double=0)throws->AVAudioPCMBuffer {
            let n=left.count,at=Int((offset*48_000).rounded())
            guard n>0,at>=0,at<n,right==nil || right?.count==n,
                  let loop=AVAudioPCMBuffer(pcmFormat:right==nil ? mono:stereo,frameCapacity:AVAudioFrameCount(n)),
                  let channels=loop.floatChannelData else {throw Issue.format}
            loop.frameLength=AVAudioFrameCount(n)
            func copy(_ values:[Float],_ channel:Int) {
                values.withUnsafeBufferPointer { data in
                    let source=data.baseAddress!,target=channels[channel]
                    target.update(from:source.advanced(by:at),count:n-at)
                    if at>0 {target.advanced(by:n-at).update(from:source,count:at)}
                }
            }
            copy(left,0)
            if let right {copy(right,1)}
            return loop
        }
        var tone=[Float](repeating:0,count:2400)
        for i in tone.indices {
            let phase=Double(i)*2*Double.pi*40/48_000
            tone[i]=Float(FlightAudio.fanPartials.reduce(0) { $0+$1.1*sin(phase*Double($1.0)) }*0.29)
        }
        let harmonic=try pcm(tone)
        let pink=FlightThunder.noise(sampleRate:48000,color:.pink,seed:85)
        let brown=FlightThunder.noise(sampleRate:48000,color:.brown,seed:875)
        let white=FlightThunder.noise(sampleRate:48000,seconds:8,color:.white,seed:113)
        func texture(_ n:FlightThunder.Noise,_ offset:Double)throws->AVAudioPCMBuffer {
            try pcm(n.left,n.right,offset:offset)
        }
        let engine=AVAudioEngine(),outside=AVAudioMixerNode(),filter=AVAudioUnitEQ(numberOfBands:2)
        self.engine=engine;isolation=filter
        engine.attach(outside);engine.attach(filter)
        filter.bands[0].filterType = .lowPass
        filter.bands[0].frequency=3600;filter.bands[0].bypass=false
        filter.bands[1].filterType = .parametric
        filter.bands[1].frequency=108;filter.bands[1].bandwidth=Voice.width(1.4)
        filter.bands[1].gain=0;filter.bands[1].bypass=false
        engine.connect(outside,to:filter,format:stereo)
        engine.connect(filter,to:engine.mainMixerNode,format:stereo)
        func make(_ loop:AVAudioPCMBuffer,q:Double?=nil,lowpass:Bool=false,inside:Bool=false)->Voice {
            let player=AVAudioPlayerNode(),rate=AVAudioUnitVarispeed(),eq=AVAudioUnitEQ(numberOfBands:1)
            for node in [player,rate,eq] as [AVAudioNode] {engine.attach(node)}
            eq.bands[0].filterType = lowpass ? .resonantLowPass : .bandPass
            eq.bands[0].frequency=109
            eq.bands[0].bandwidth=Voice.width(q ?? 1)
            eq.bands[0].bypass = q==nil
            engine.connect(player,to:rate,format:loop.format)
            engine.connect(rate,to:eq,format:loop.format)
            engine.connect(eq,to:inside ? engine.mainMixerNode:outside,format:loop.format)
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
        hasCabin=recordedCabin != nil
        fan=[make(harmonic),make(harmonic)]
        var pairs=[[Voice]]()
        for delay in [2.83,0] {
            pairs.append([
                make(try texture(brown,delay+0.27),q:0.72),
                make(try texture(pink,delay+1.34),q:0.56),
                make(try texture(pink,delay+2.09),q:1.4),
                make(try texture(pink,delay+5.06),q:24)
            ])
        }
        nacelles=pairs
        guard let slip=FlightSlipstream(brown:brown) else {throw Issue.format}
        let slipChannel=SlipstreamChannel(slip)
        wind=slipChannel
        let draft=windSource(format:stereo,channel:slipChannel)
        engine.attach(draft);engine.connect(draft,to:outside,format:stereo)
        glass=make(try pcm(droplets.left,droplets.right),inside:true)
        if let recordedPiston {piston=make(recordedPiston)} else {piston=nil}
        if let recordedCabin {cabin=make(recordedCabin,inside:true)}
        else {cabin=make(try texture(brown,0),q:1.1,inside:true)}
        crank=make(try pcm(FlightSoundscape.tone(.piston)),q:1.1,lowpass:true)
        turbo=make(try texture(pink,0.3),q:9)
        air=make(try texture(pink,1.7),q:0.78)
        cloud=make(try texture(brown,3.1),q:0.65)
        rainfall=make(try texture(white,0.9),q:1.1,inside:true)
        beep=make(try pcm(FlightSoundscape.tone(.stall)),q:2.6,inside:true)
        avionics=make(try pcm(FlightSoundscape.tone(.avionics)),inside:true)
        engine.attach(thunderPlayer)
        guard let thunderFormat=AVAudioFormat(standardFormatWithSampleRate:24000,channels:2) else {throw Issue.format}
        engine.connect(thunderPlayer,to:engine.mainMixerNode,format:thunderFormat)
        engine.mainMixerNode.outputVolume=0.25
    }

    func unlockAfterInteraction()throws {
        guard CabinRadio.MenuSnapshot.mayUnlockOnInput(enabled:originalAudioUnlock,muted:muted,effectsPlaying:playing)
        else {return}
        try toggle()
    }

    func toggle()throws {
        if playing {
            clearThunder(stop:true);engine.pause();flapPlayer?.stop()
            playing=false;muted=true;applyRadioGain()
            return
        }
        try engine.start()
        var voices=fan+nacelles.flatMap({$0})
        voices += [cabin,glass,crank,turbo,air,cloud,rainfall,beep,avionics]
        if let piston {voices.append(piston)}
        for v in voices where !v.player.isPlaying {v.player.play()}
        playing=true;muted=false
        applyRadioGain()
        controls=nil;soundClock.resume()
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
    private func applyRadioGain() {
        radioPlayer?.volume=Float(radio.gain(muted:muted))
        streamPlayer?.isMuted=muted
        streamPlayer?.volume=Float(0.53*radio.volume)
    }
    func takeStreamNotice()->String? {
        defer {streamNotice=nil}
        return streamNotice
    }
    func changeRadioVolume(_ volume:Double)->String {
        radio.setVolume(volume)
        applyRadioGain()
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
    func radioMenu(_ action:CabinRadio.MenuAction?)->CabinRadio.MenuSnapshot {
        func snapshot()->CabinRadio.MenuSnapshot {
            .init(station:radio.station,phase:radio.phase,muted:CabinRadio.MenuSnapshot.presentationMuted(
                outputMuted:muted,effectsPlaying:playing,station:radio.phase))
        }
        let initial=snapshot()
        guard let action else {return initial}
        let request=initial.resolve(action)
        if request.toggleMute {
            let requested = !initial.muted
            // Keyboard radio can play with the effects engine still stopped.
            // Muting that radio must not accidentally start the engine.
            if CabinRadio.MenuSnapshot.changesEnginePlaying(current:playing,requestedMute:requested) {try? toggle()}
            else {muted=requested;applyRadioGain()}
        }
        if let station=request.station {_=selectStation(station)}
        return snapshot()
    }
    private var stationStatus:String {
        let label=radio.station.metadata.label
        switch radio.phase {
        case .off: return label
        case .error: return label+(radio.station.streamURL(enabled:internetRadio) != nil ? " · stream unavailable":" · no playable local file")
        case .connecting: return label+" · connecting"
        case .playing: return label+(streamPlayer == nil ? " · local audio":" · live radio")
        }
    }
    private func stopStream() {
        streamMonitor?.cancel();streamMonitor=nil
        streamPlayer?.pause()
        streamPlayer?.replaceCurrentItem(with:nil)
        streamPlayer=nil
    }
    private func startStream(_ url:URL,ticket:UInt64) {
        let player=AVPlayer(url:url)
        player.allowsExternalPlayback=false
        streamPlayer=player
        applyRadioGain()
        var clock=CabinRadio.StreamClock(started:ProcessInfo.processInfo.systemUptime)
        player.play()
        streamMonitor=Task { @MainActor [weak self,weak player] in
            while !Task.isCancelled {
                do {try await Task.sleep(nanoseconds:100_000_000)} catch {return}
                guard let self,let player,self.streamPlayer===player else {return}
                let failed=player.status == .failed || player.currentItem == nil || player.currentItem?.status == .failed
                let ended=player.timeControlStatus == .paused && self.radio.phase == .playing
                let phase=clock.observe(now:ProcessInfo.processInfo.systemUptime,playing:player.timeControlStatus == .playing,
                                        unavailable:failed || ended)
                if phase != self.radio.phase {
                    self.radio.report(phase,ticket:ticket)
                    self.streamNotice=self.stationStatus
                }
                if phase == .error {self.stopStream();return}
            }
        }
    }
    private func startStation(_ ticket:UInt64) {
        stopStream();streamNotice=nil
        radioPlayer?.stop();radioPlayer=nil
        guard radio.station != .off else {return}
        if let url=radio.station.streamURL(enabled:internetRadio) {
            startStream(url,ticket:ticket)
            return
        }
        do {
            guard let directory=localAssets else {throw Issue.asset}
            let base=directory.standardizedFileURL.resolvingSymlinksInPath()
            let track=base.appendingPathComponent(radio.station.rawValue+".mp3")
            let prepared=radio.station.isStudio && !FileManager.default.fileExists(atPath:track.path)
            let url=prepared ? base.appendingPathComponent(radio.station.rawValue+".studio.wav") : track
            let limit=prepared ? 50_000_000 : 20_000_000
            let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard info.isRegularFile==true,info.isSymbolicLink != true,let bytes=info.fileSize,(1...limit).contains(bytes)
            else {throw Issue.asset}
            let player=try AVAudioPlayer(contentsOf:url)
            guard player.duration.isFinite,(0.1...1200).contains(player.duration) else {throw Issue.asset}
            player.numberOfLoops = -1
            player.volume=0
            guard player.prepareToPlay(),player.play() else {throw Issue.asset}
            radio.report(.playing,ticket:ticket)
            player.volume=Float(radio.gain(muted:muted))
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
    func update(_ t:FlightAudio.Targets,now:Double,dt:Double,aircraft:FlightAirframe,mode:FlightCameraMode,selectedFlaps:Double,
                altitudeFeet:Double,inCloud:Double,weather:Weather,stall:Bool) {
        let paused=dt==0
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
        guard playing,let gap=soundClock.advance(now:now,dt:dt,aircraft:aircraft) else {return}
        let goal=FlightSoundscape.targets(t,aircraft:aircraft,mode:mode,weather:weather,altitudeFeet:altitudeFeet,
                                          inCloud:inCloud,stall:stall,phase:soundClock.phase)
        var next=controls ?? goal
        next.approach(goal,dt:gap)
        controls=next
        let gain=flightMix.update(now:now,playingRadio:radio.phase == .playing,radioVolume:radio.volume,paused:paused,muted:false)
        // Keep the established native default level; upstream nodes and mixer differ.
        engine.mainMixerNode.outputVolume=Float(gain*(0.25/(FlightAudioMix.master*FlightAudioMix.defaultEffects)))
        if let previousMix {motion.advance(toward:previousMix,seconds:gap)}
        previousMix=t
        wind.publish(.init(t,aircraft:aircraft))
        for i in fan.indices {
            let f=motion.fans[i]
            fan[i].aim(volume:f.level*f.tone,rate:motion.detunedHz(i)/40,pan:f.pan)
            let gains=[f.jetGain,f.shearGain,f.inletGain,f.spoolGain]
            let frequencies=[f.jetHz,f.shearHz,f.inletHz,f.spoolHz]
            for j in 0..<4 {nacelles[i][j].aim(volume:f.level*gains[j]*0.07,pan:f.pan,hz:frequencies[j])}
        }
        isolation.bands[0].frequency=Float(next.cutoffHz)
        isolation.bands[1].gain=Float(next.resonanceDB)
        crank.aim(volume:next.engineGain,rate:next.shaftHz/40,hz:next.engineHz)
        turbo.aim(volume:next.turboGain,hz:next.turboHz)
        air.aim(volume:next.windGain,hz:next.windHz)
        cloud.aim(volume:next.cloudGain,hz:next.cloudHz)
        rainfall.aim(volume:next.rainGain,hz:next.rainHz,q:next.rainQ)
        beep.aim(volume:next.stallGain,hz:2350)
        avionics.aim(volume:next.avionicsGain)
        piston?.aim(volume:motion.piston*0.40,rate:motion.pistonRate)
        cabin.aim(volume:motion.cabin*(hasCabin ? 0.30 : 0.10),hz:165)
        glass.aim(volume:motion.glass)
    }
}
#endif
