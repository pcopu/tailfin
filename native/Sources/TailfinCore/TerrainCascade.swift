// Native paired-window selection, porting the MIT terrain-dem-sampler TSL mask.
import Foundation

public struct TerrainCascade:Sendable {
    public enum Issue:Error {case invalid}
    public struct Ring:Sendable {
        public let surface:SurfaceStream.Snapshot
        public let opacity:Double
        public var mesh:GroundMesh {surface.mesh}
        public var span:Double {Double(mesh.count-1)*mesh.spacing}
        public init?(_ s:SurfaceStream.Snapshot,opacity:Double=1) {
            guard s.rgba.count==s.mesh.count*s.mesh.count*4,opacity.isFinite,(0...1).contains(opacity) else {return nil}
            for i in stride(from:3,to:s.rgba.count,by:4) where s.rgba[i] != 255 {return nil}
            surface=s;self.opacity=opacity
        }
        public func contains(_ p:SIMD2<Double>)->Bool {
            let uv=(p-mesh.origin)/span
            return (0...1).contains(uv.x)&&(0...1).contains(uv.y)
        }
        public func weight(at p:SIMD2<Double>)->Double {
            TerrainCascade.weight(uv:(p-mesh.origin)/span,opacity:opacity)
        }
    }
    public let far:Ring,mid:Ring?,detail:Ring?
    public init(far:Ring,mid:Ring?,detail:Ring?)throws {
        let outer=far.mesh.origin+SIMD2(repeating:far.span)
        func admitted(_ ring:Ring?)->Bool {
            guard let ring else {return true}
            let a=ring.mesh.origin,b=a+SIMD2(repeating:ring.span)
            return ring.span<far.span && ring.mesh.spacing<far.mesh.spacing &&
                a.x>=far.mesh.origin.x && a.y>=far.mesh.origin.y && b.x<=outer.x && b.y<=outer.y
        }
        guard far.opacity==1,admitted(mid),admitted(detail),
              mid==nil || detail==nil || (detail!.span<mid!.span && detail!.mesh.spacing<mid!.mesh.spacing)
        else {throw Issue.invalid}
        self.far=far;self.mid=mid;self.detail=detail
    }
    public static func weight(uv:SIMD2<Double>,opacity:Double)->Double {
        let x=abs(uv.x-0.5)*2,y=abs(uv.y-0.5)*2
        let distance=(max(x,y)+hypot(x,y))/2
        let v=min(1,max(0,(distance-0.72)/(0.98-0.72)))
        return (1-v*v*(3-2*v))*opacity
    }
    public func weights(at p:SIMD2<Double>)->SIMD3<Double>? {
        guard far.contains(p) else {return nil}
        let m=mid?.weight(at:p) ?? 0,d=detail?.weight(at:p) ?? 0
        return SIMD3((1-m)*(1-d),m*(1-d),d)
    }
    /// Physics is not the visual shader feather. Preserve upstream first
    /// eligible DEM and the distinct 4% and 3% safety margins.
    public func flightHeight(at p:SIMD2<Double>)->Double? {
        for (ring,margin) in [(detail,0.04),(mid,0.03),(Optional(far),0.0)] {
            guard let ring else {continue}
            let g=ring.mesh,uv=(p-g.origin)/ring.span
            guard uv.x>margin,uv.x<1-margin,uv.y>margin,uv.y<1-margin else {continue}
            let sample=uv*Double(g.count-1),x=Int(floor(sample.x)),y=Int(floor(sample.y))
            let t=sample-SIMD2(Double(x),Double(y)),d=g.heights,n=g.count
            let a=Double(d[y*n+x]),b=Double(d[y*n+min(n-1,x+1)])
            let c=Double(d[min(n-1,y+1)*n+x]),e=Double(d[min(n-1,y+1)*n+min(n-1,x+1)])
            let top=a+(b-a)*t.x,bottom=c+(e-c)*t.x
            return top+(bottom-top)*t.y
        }
        return nil
    }
    public func flightMaximum(at p:SIMD2<Double>,radius:Double)->Double? {
        guard radius.isFinite else {return nil}
        return [detail,mid,far].compactMap {$0?.mesh.maximum(near:p,radius:max(250,radius))}.max()
    }

    public func height(at p:SIMD2<Double>)->Double? {
        guard let weights=weights(at:p),let h=far.mesh.height(at:p) else {return nil}
        func refined(_ r:Ring?,_ w:Double)->Double {
            guard w>0,let r else {return 0}
            // Texture interpolation uses both authored endpoints as the source DEM shader does.
            let uv=(p-r.mesh.origin)/r.span
            let s=SIMD2(min(0.9992,max(0.0008,uv.x)),min(0.9992,max(0.0008,uv.y)))*Double(r.mesh.count-1)
            let x=Int(floor(s.x)),y=Int(floor(s.y)),n=r.mesh.count
            let f=s-SIMD2(Double(x),Double(y)),d=r.mesh.heights
            let a=Double(d[y*n+x]),b=Double(d[y*n+x+1]),c=Double(d[(y+1)*n+x]),e=Double(d[(y+1)*n+x+1])
            return ((a+(b-a)*f.x)*(1-f.y)+(c+(e-c)*f.x)*f.y)*w
        }
        return h*weights.x+refined(mid,weights.y)+refined(detail,weights.z)
    }
}
