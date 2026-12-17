// The pinned MIT Tailfin city-shadows.ts scheduler. A newly encoded
// height atlas is not an available snapshot until its command completes.
public enum CityShadowCadence {
    public struct Stamp:Sendable,Equatable {
        public let cut:Int,elapsed:Double,sun:SIMD3<Double>
        fileprivate init(cut:Int,elapsed:Double,sun:SIMD3<Double>) {
            self.cut=cut;self.elapsed=elapsed;self.sun=sun
        }
    }
    public enum Action:Sendable,Equatable {
        case dormant, reuse(Stamp), draw(Stamp,active:Bool)
    }
    public static func action(previous:Stamp?,cut:Int,elapsed:Double,sun:SIMD3<Double>,
                              terrainVisible:Bool,hasCaster:Bool)->Action? {
        guard cut>=0,elapsed.isFinite,sun.x.isFinite,sun.y.isFinite,sun.z.isFinite else {return nil}
        let enabled=terrainVisible && hasCaster && sun.y>0.035
        if let previous {
            if !enabled {return .dormant}
            let delta=previous.sun-sun
            if previous.cut==cut && abs(elapsed-previous.elapsed)<0.42 &&
                delta.x*delta.x+delta.y*delta.y+delta.z*delta.z<0.000001 {
                return .reuse(previous)
            }
        }
        return .draw(.init(cut:cut,elapsed:elapsed,sun:sun),active:enabled)
    }
}

// Local live geometry remains in one physical atlas. Reject superseded or
// failed GPU completions instead of sampling a texture with another state.
public struct LiveCityAtlasCadence:Sendable {
    public struct Geometry:Sendable,Equatable {
        public let buffer:UInt64,reset:Int,draw:Range<Int>
        public init(buffer:UInt64,reset:Int,draw:Range<Int>) {self.buffer=buffer;self.reset=reset;self.draw=draw}
    }
    public struct Ticket:Sendable,Equatable {
        public let serial:UInt64,stamp:CityShadowCadence.Stamp
    }
    public enum Action:Sendable,Equatable {case dormant,reuse(Ticket),draw(Ticket)}
    private var geometry:Geometry?
    private var lastSerial:UInt64=0
    private var pending,completed:Ticket?
    public init() {}
    public mutating func reset() {
        geometry=nil;pending=nil;completed=nil
    }
    public mutating func action(geometry next:Geometry?,elapsed:Double,sun:SIMD3<Double>)->Action? {
        guard elapsed.isFinite,sun.x.isFinite,sun.y.isFinite,sun.z.isFinite,
              next.map({$0.reset>=0 && $0.draw.lowerBound>=0 && $0.draw.lowerBound%3==0 && $0.draw.count%3==0}) ?? true
        else {reset();return nil}
        if geometry != next {reset();geometry=next}
        guard let next,!next.draw.isEmpty else {return .dormant}
        guard let selected=CityShadowCadence.action(previous:completed?.stamp,cut:0,
            elapsed:elapsed,sun:sun,terrainVisible:true,hasCaster:true) else {reset();return nil}
        switch selected {
        case .dormant,.draw(_,false):return .dormant
        case .reuse(let stamp):
            guard let completed,completed.stamp==stamp else {reset();return nil}
            return .reuse(completed)
        case .draw(let stamp,true):
            lastSerial &+= 1
            let ticket=Ticket(serial:lastSerial,stamp:stamp)
            completed=nil;pending=ticket
            return .draw(ticket)
        }
    }
    @discardableResult public mutating func finish(_ ticket:Ticket,success:Bool)->Bool {
        guard pending==ticket else {return false}
        pending=nil
        completed=success ? ticket:nil
        return success
    }
}
