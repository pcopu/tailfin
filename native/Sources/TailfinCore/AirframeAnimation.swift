// Bounded, skinless glTF node clip evaluation for author-supplied aircraft.
import Foundation

public struct AirframeAffine:Sendable {
    public let x,y,z,origin:SIMD3<Double>
    public static let identity=Self(x:SIMD3(1,0,0),y:SIMD3(0,1,0),z:SIMD3(0,0,1),origin:.zero)
    public init(x:SIMD3<Double>,y:SIMD3<Double>,z:SIMD3<Double>,origin:SIMD3<Double>) {
        (self.x,self.y,self.z,self.origin)=(x,y,z,origin)
    }
    private static func cross(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->SIMD3<Double> {
        SIMD3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)
    }
    private static func dot(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Double {a.x*b.x+a.y*b.y+a.z*b.z}
    public func direction(_ v:SIMD3<Double>)->SIMD3<Double> {x*v.x+y*v.y+z*v.z}
    public func point(_ v:SIMD3<Double>)->SIMD3<Double> {direction(v)+origin}
    public func followed(by parent:Self)->Self {
        Self(x:parent.direction(x),y:parent.direction(y),z:parent.direction(z),origin:parent.point(origin))
    }
    public var inverse:Self? {
        let a=Self.cross(y,z),b=Self.cross(z,x),c=Self.cross(x,y),d=Self.dot(x,a)
        guard d.isFinite,abs(d)>1e-12 else {return nil}
        return Self(x:SIMD3(a.x,b.x,c.x)/d,y:SIMD3(a.y,b.y,c.y)/d,z:SIMD3(a.z,b.z,c.z)/d,
                    origin:SIMD3(-Self.dot(a,origin),-Self.dot(b,origin),-Self.dot(c,origin))/d)
    }
}

extension AirframeMesh {
    public struct Clip:Sendable {
        public let name:String
        public let duration:Double
        struct Track:Sendable {
            enum Path:String,Sendable {case translation,rotation,scale}
            let node:Int
            let path:Path
            let step:Bool
            let times:[Double]
            let values:[SIMD4<Double>]
            func sample(_ t:Double)->SIMD4<Double> {
                if t<=times[0] {return values[0]}
                if t>=times[times.count-1] {return values[values.count-1]}
                var lo=0,hi=times.count-1
                while hi-lo>1 {let mid=(lo+hi)/2;if times[mid]<=t {lo=mid} else {hi=mid}}
                let a=values[lo]
                guard !step else {return a}
                let amount=(t-times[lo])/(times[hi]-times[lo])
                var b=values[hi]
                if path != .rotation {return a+(b-a)*amount}
                let dots=a*b
                var dot=dots.x+dots.y+dots.z+dots.w
                if dot<0 {b = -b;dot = -dot}
                let q:SIMD4<Double>
                if dot>0.9995 {q=a+(b-a)*amount}
                else {
                    let angle=acos(min(1,dot)),s=sin(angle)
                    q=(a*sin((1-amount)*angle)+b*sin(amount*angle))/s
                }
                let sq=q*q
                return q/sqrt(sq.x+sq.y+sq.z+sq.w)
            }
        }
        let tracks:[Track]
    }

    public func pose(clip name:String,seconds:Double,loop:Bool=true)->[AirframeAffine]? {
        guard let clip=clips.first(where:{$0.name==name}),seconds.isFinite else {return nil}
        let nonnegative=max(0,seconds)
        let t=loop && clip.duration>0 ? nonnegative.truncatingRemainder(dividingBy:clip.duration) : min(nonnegative,clip.duration)
        var nodes=restNodes
        for track in clip.tracks {
            let v=track.sample(t)
            let point=SIMD3(v.x,v.y,v.z)
            switch track.path {
            case .translation: nodes[track.node].translation=point
            case .rotation: nodes[track.node].rotation=v
            case .scale: nodes[track.node].scale=point
            }
        }
        return deformedSurfaces(nodes)
    }

    func deformedSurfaces(_ nodes:[Transform])->[AirframeAffine]? {
        var world=[AirframeAffine?](repeating:nil,count:nodes.count)
        for i in nodeOrder {
            let parent=parents[i].flatMap {world[$0]} ?? .identity
            world[i]=nodes[i].affine.followed(by:parent)
        }
        var deltas=[AirframeAffine]()
        for surface in surfaces {
            let i=surface.node
            guard let now=world[i],let rest=restWorld[i]?.inverse else {return nil}
            let delta=rest.followed(by:now)
            guard let inv=delta.inverse,[delta.x,delta.y,delta.z,delta.origin,inv.x,inv.y,inv.z].allSatisfy({
                [$0.x,$0.y,$0.z].allSatisfy {$0.isFinite && abs($0)<1_000_000}
            }) else {return nil}
            deltas.append(delta)
        }
        return deltas
    }
}
