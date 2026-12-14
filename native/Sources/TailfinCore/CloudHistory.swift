// Frame invalidation and wind/rebase history from Felix Yang's MIT Tailfin.
import Foundation

public struct CloudHistory: Sendable {
    public struct Transform:Sendable {
        public let c0,c1,c2,c3:SIMD4<Double>
        public static let identity=Transform(SIMD4(1,0,0,0),SIMD4(0,1,0,0),SIMD4(0,0,1,0),SIMD4(0,0,0,1))
        public init(_ c0:SIMD4<Double>,_ c1:SIMD4<Double>,_ c2:SIMD4<Double>,_ c3:SIMD4<Double>) {
            (self.c0,self.c1,self.c2,self.c3)=(c0,c1,c2,c3)
        }
        public func map(_ v:SIMD4<Double>)->SIMD4<Double> {
            let a=c0*v.x+c1*v.y,b=c2*v.z+c3*v.w
            return a+b
        }
        public func rebased(x:Double,z:Double)->Transform {
            Transform(c0,c1,c2,map(SIMD4(x,0,z,1)))
        }
    }
    public struct Step:Sendable {
        public let previous:Transform
        public let wind:SIMD2<Double>
        public let motion:Double
        public let valid:Bool
        public let sample:Int
    }
    private var ready=false, sample=0
    private var previousPosition=SIMD3<Double>.zero, pendingWind=SIMD2<Double>.zero
    private var previousRotation=SIMD4<Double>(0,0,0,1)
    private var previousTransform=Transform.identity
    public init() {}
    public mutating func reset() {ready=false;pendingWind = .zero }
    public mutating func advect(x:Double,z:Double) {pendingWind+=SIMD2(x,z)}
    public mutating func rebase(x:Double,z:Double) {
        previousPosition-=SIMD3(x,0,z)
        previousTransform=previousTransform.rebased(x:x,z:z)
    }
    public mutating func begin(position:SIMD3<Double>,rotation:SIMD4<Double>,viewProjection:Transform)->Step {
        let d=position-previousPosition,q=rotation*previousRotation
        let turn=2*acos(abs(min(1,max(-1,q.x+q.y+q.z+q.w))))
        let valid=ready && d.x*d.x+d.y*d.y+d.z*d.z<=120*120 && turn<=0.45
        let motion=valid ? min(1,max(0,turn/0.09)) : 0
        sample=(sample+1)%4096
        let step=Step(previous:valid ? previousTransform : viewProjection,wind:valid ? pendingWind : .zero,
                      motion:motion,valid:valid,sample:sample)
        previousPosition=position;previousRotation=rotation;previousTransform=viewProjection
        pendingWind = .zero;ready=true
        return step
    }
}
