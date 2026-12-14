// The station order and cabin-radio transport state are from Felix Yang's MIT Tailfin.
import Foundation

public struct CabinRadio:Sendable {
    public enum Station:String,CaseIterable,Sendable {
        case off
        case firstLight="first-light",saltAir="salt-air",nocturne,driftwood
        case swissJazz="swiss-jazz",swissClassic="swiss-classic"
        case paradiseMellow="paradise-mellow",paradiseWorld="paradise-world",radioParadise="radio-paradise"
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
    public private(set) var station:Station = .off
    public private(set) var phase:Phase = .off
    public private(set) var volume=0.55
    private var request:UInt64=0
    private var disposed=false
    public init() {}
    public var duck:Double {phase == .playing ? 1-volume*0.93 : 1}
    public func gain(muted:Bool)->Double {
        guard !muted,phase == .playing else {return 0}
        return station==Station.firstLight || station==Station.saltAir || station==Station.nocturne || station==Station.driftwood ? volume : 0.53*volume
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
