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
