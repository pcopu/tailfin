// Exterior directional-shadow camera from MIT Tailfin's atmosphere-rig.
// PCF sampling equations follow Three.js r187 ShadowFilterNode / PostProcessingUtils.
import Foundation

public struct AirbusSelfShadow: Sendable {
    public static let size=2048
    public static let half=42.0, near=2.0, far=85.0, lightOffset=42.0, radius=1.6
    public static let texel=half*2/Double(size)
    public static let normalBias=texel*1.7, bias = -texel/(far-near)
    public let anchor,right,up,key:SIMD3<Double>

    public init?(position:SIMD3<Double>,light:SIMD3<Double>) {
        guard [position.x,position.y,position.z,light.x,light.y,light.z].allSatisfy(\.isFinite),
              let key=Self.unit(light) else {return nil}
        let grid=Self.texel
        func snap(_ x:Double)->Double {floor(x/grid+0.5)*grid}
        let y=SIMD3<Double>(0,1,0)
        var shadowKey=key
        if abs(key.y)==1 && key.x==0 && key.z==0 {
            // Three Matrix4.lookAt breaks a parallel up/direction with +Z.
            guard let n=Self.unit(key+SIMD3(0,0,0.0001)) else {return nil}
            shadowKey=n
        }
        guard let right=Self.unit(Self.cross(y,shadowKey)) else {return nil}
        self.anchor=SIMD3(snap(position.x),snap(position.y),snap(position.z))
        self.right=right
        let up=Self.cross(shadowKey,right)
        self.up=up
        self.key=shadowKey
        lateralCenter=SIMD2(Self.dot(right,key),Self.dot(up,key))*(-Self.lightOffset/Self.half)
        // The actual light camera is placed along the unperturbed key.
        depthCenter=(Self.dot(shadowKey,key)*Self.lightOffset-Self.near)/(Self.far-Self.near)
    }

    public let depthCenter:Double
    public let lateralCenter:SIMD2<Double>
    public func caster(_ point:SIMD3<Double>)->SIMD3<Double> {
        let d=point-anchor
        return SIMD3(lateralCenter.x+Self.dot(d,right)/Self.half,lateralCenter.y+Self.dot(d,up)/Self.half,
                     depthCenter-Self.dot(d,key)/(Self.far-Self.near))
    }
    public func receiver(_ point:SIMD3<Double>,normal:SIMD3<Double>)->SIMD3<Double> {
        let q=caster(point+normal*Self.normalBias)
        return SIMD3(0.5+0.5*q.x,0.5-0.5*q.y,q.z+Self.bias)
    }
    public static func inside(_ q:SIMD3<Double>)->Bool {
        (0...1).contains(q.x) && (0...1).contains(q.y) && q.z<=1
    }

    /// Fragment pixel coordinates use the native top-left origin, as the
    /// original WebGPU screenCoordinate does. Coordinates include pixel centers.
    public static func offsets(pixel:SIMD2<Float>)->[SIMD2<Float>] {
        func fract(_ x:Float)->Float {x-floor(x)}
        let phi=fract(52.9829189*fract(pixel.x*0.06711056+pixel.y*0.00583715))*6.28318530718
        return (0..<5).map { i in
            let r=sqrt((Float(i)+0.5)/5),theta=Float(i)*2.399963229728653+phi
            return SIMD2(cos(theta),sin(theta))*(r*Float(radius)/Float(size))
        }
    }

    private static func dot(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Double {a.x*b.x+a.y*b.y+a.z*b.z}
    private static func cross(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->SIMD3<Double> {
        SIMD3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)
    }
    private static func unit(_ v:SIMD3<Double>)->SIMD3<Double>? {
        let len=dot(v,v).squareRoot()
        return len.isFinite && len>0 ? v/len:nil
    }
}
