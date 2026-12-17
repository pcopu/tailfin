// The station order and cabin-radio transport state are from Felix Yang's MIT Tailfin.
import Foundation

public struct CabinRadio:Sendable {
    public enum Station:String,CaseIterable,Sendable {
        case off
        case firstLight="first-light",saltAir="salt-air",nocturne,driftwood
        case swissJazz="swiss-jazz",swissClassic="swiss-classic"
        case paradiseMellow="paradise-mellow",paradiseWorld="paradise-world",radioParadise="radio-paradise"
        public var isStudio:Bool {
            switch self {
            case .firstLight,.saltAir,.nocturne,.driftwood: return true
            default: return false
            }
        }
        /// A launch-time opt-in, not a fallback for missing local files.
        /// Only the five public HTTPS station entries from the source catalog.
        public func streamURL(enabled:Bool)->URL? {
            guard enabled else {return nil}
            switch self {
            case .swissJazz: return URL(string:"https://stream.srg-ssr.ch/m/rsj/mp3_128")
            case .swissClassic: return URL(string:"https://stream.srg-ssr.ch/srgssr/rsc_de/mp3/128")
            case .paradiseMellow: return URL(string:"https://stream.radioparadise.com/mellow-128")
            case .paradiseWorld: return URL(string:"https://stream.radioparadise.com/world-128")
            case .radioParadise: return URL(string:"https://stream.radioparadise.com/aac-128")
            default: return nil
            }
        }
        public var metadata:(label:String,callsign:String,frequency:String) {
            switch self {
            case .off: ("Radio Off","STBY","121.50")
            case .firstLight: ("First Light","DAWN","122.10")
            case .saltAir: ("Salt Air","TIDE","125.25")
            case .nocturne: ("Nocturne","LUNA","129.45")
            case .driftwood: ("Driftwood","COVE","121.85")
            case .swissJazz: ("Radio Swiss Jazz","JAZZ","118.75")
            case .swissClassic: ("Radio Swiss Classic","CLSC","124.40")
            case .paradiseMellow: ("Mellow Mix","SLOW","127.15")
            case .paradiseWorld: ("Global Mix","GLOB","131.60")
            case .radioParadise: ("Radio Paradise","PRDS","133.90")
            }
        }
    }
    public enum Phase:String,Sendable {case off,connecting,playing,error}

    public enum MenuAction:Sendable {case choose(Station),next,stop,retry,toggleMute}
    public struct MenuSnapshot:Sendable,Equatable {
        public let station:Station
        public let phase:Phase
        public let muted:Bool
        public init(station:Station,phase:Phase,muted:Bool) {
            self.station=station;self.phase=phase;self.muted=muted
        }
        public static func mayUnlockOnInput(enabled:Bool,muted:Bool,effectsPlaying:Bool)->Bool {
            enabled && !muted && !effectsPlaying
        }
        public static func presentationMuted(outputMuted:Bool,effectsPlaying:Bool,station:Phase)->Bool {
            outputMuted || (!effectsPlaying && station != .playing)
        }
        public static func changesEnginePlaying(current:Bool,requestedMute:Bool)->Bool {
            current == requestedMute
        }
        public var statusKey:String {
            if station == .off {return "radio.standby"}
            if muted {return "radio.muted"}
            return "radio."+(phase == .off ? "ready":phase.rawValue)
        }
        public var retryKey:String? {phase == .error ? (station.isStudio ? "radio.retry":"radio.localFallback"):nil}
        public func resolve(_ action:MenuAction)->(station:Station?,toggleMute:Bool) {
            switch action {
            case .choose(let selected):return (selected,selected != .off && muted)
            case .next:
                let all=Station.allCases,i=all.firstIndex(of:station)!
                return (all[(i+1)%all.count],false)
            case .stop:return (.off,false)
            case .retry:
                guard phase == .error else {return (nil,false)}
                return (station.isStudio ? station:.firstLight,false)
            case .toggleMute:return (nil,true)
            }
        }
    }
    /// A fresh timeout for an initial connection or any later uninterrupted wait.
    /// Repeated waiting events never push the deadline out. A retry owns a new clock.
    public struct StreamClock:Sendable {
        private var waitingSince:Double?
        private var failed=false
        public init(started:Double) {waitingSince=started}
        public mutating func observe(now:Double,playing:Bool,unavailable:Bool)->Phase {
            if failed || unavailable || !now.isFinite || waitingSince.map({now-$0>=14})==true {
                failed=true;return .error
            }
            if playing {waitingSince=nil;return .playing}
            if waitingSince==nil {waitingSince=now}
            return .connecting
        }
    }
    public private(set) var station:Station = .off
    public private(set) var phase:Phase = .off
    public private(set) var volume=0.55
    private var request:UInt64=0
    private var disposed=false
    public init() {}
    public var duck:Double {phase == .playing ? 1-volume*0.93 : 1}
    public func gain(muted:Bool)->Double {
        guard !muted,phase == .playing else {return 0}
        return station.isStudio ? volume : 0.53*volume
    }
    public mutating func setVolume(_ value:Double) {
        if !disposed,value.isFinite {volume=max(0,min(value,1))}
    }
    public mutating func select(_ station:Station)->UInt64? {
        guard !disposed,station != self.station || phase != .playing else {return nil}
        request &+= 1
        self.station=station
        phase=station == .off ? .off : .connecting
        return request
    }
    public mutating func advance()->UInt64? {
        let all=Station.allCases
        return select(all[(all.firstIndex(of:station)!+1)%all.count])
    }
    public mutating func report(_ phase:Phase,ticket:UInt64) {
        guard !disposed,ticket==request,station != .off,self.phase != .error else {return}
        self.phase=phase
    }
    public mutating func dispose() {
        disposed=true;request &+= 1;station = .off;phase = .off
    }
}
