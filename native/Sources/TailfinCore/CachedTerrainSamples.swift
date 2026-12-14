// CPU sample rules from MIT Tailfin dem-stitcher.ts and atlas-compositor.ts.
import Foundation

public struct CachedTerrainSamples:Sendable {
    public let anchor:GeoAnchor, origin:SIMD2<Double>,end:SIMD2<Double>
    private let dem:[TerrainStream.Address:TerrariumTile],color:[TerrainStream.Address:Data]
    private let demOrder,colorOrder:[Int]
    public init(anchor:GeoAnchor,origin:SIMD2<Double>,end:SIMD2<Double>,
                dem:[TerrainStream.Address:TerrariumTile],color:[TerrainStream.Address:Data],
                demOrder:[Int],colorOrder:[Int]) {
        self.anchor=anchor;self.origin=origin;self.end=end;self.dem=dem;self.color=color
        self.demOrder=demOrder;self.colorOrder=colorOrder
    }

    private func address(_ z:Int,_ x:Int,_ y:Int)->TerrainStream.Address? {
        guard (0...22).contains(z) else {return nil}
        let n=1<<z
        guard (0..<n).contains(y) else {return nil}
        return .init(zoom:z,x:(x%n+n)%n,y:y)
    }

    private func sample(_ p:SIMD2<Double>,zoom:Int)->(Int,Int,Double,Double)? {
        guard let t=anchor.tileFraction(world:p,zoom:zoom),
              t.x.isFinite,t.y.isFinite,abs(t.x)<Double(Int32.max),abs(t.y)<Double(Int32.max) else {return nil}
        let x=Int(floor(t.x)),y=Int(floor(t.y))
        return (x,y,(t.x-Double(x))*256,(t.y-Double(y))*256)
    }

    private func bilinear(_ x:Double,_ y:Double,_ read:(Int,Int)->SIMD3<Double>)->SIMD3<Double> {
        let ix=Int(floor(x)),iy=Int(floor(y)),u=x-Double(ix),v=y-Double(iy)
        let a=read(ix,iy),b=read(ix+1,iy),c=read(ix,iy+1),d=read(ix+1,iy+1)
        let top=a+(b-a)*u,bottom=c+(d-c)*u
        return top+(bottom-top)*v
    }

    public func height(_ p:SIMD2<Double>)->(metres:Double,zoom:Int)? {
        for z in demOrder {
            guard let (tx,ty,x,y)=sample(p,zoom:z),let key=address(z,tx,ty) else {return nil}
            guard let tile=dem[key] else {continue}
            let h=bilinear(x-0.5,y-0.5) {px,py in
                let dx=Int(floor(Double(px)/256)),dy=Int(floor(Double(py)/256))
                if let adjacent=address(z,tx+dx,ty+dy).flatMap({dem[$0]}) {
                    return SIMD3(repeating:Double(adjacent[px-dx*256,py-dy*256]))
                }
                return SIMD3(repeating:Double(tile[min(255,max(0,px)),min(255,max(0,py))]))
            }.x
            return (min(9_200,max(-450,h)),z)
        }
        return nil // No fabricated open-ocean bed or procedural polar elevation.
    }

    public func imagery(_ p:SIMD2<Double>)->(rgb:SIMD3<UInt8>,base:Int,top:Int)? {
        var out:SIMD3<Double>?,base=0,top=0
        for z in colorOrder {
            guard let (tx,ty,x,y)=sample(p,zoom:z),let key=address(z,tx,ty),
                  let image=color[key],image.count==TerrainSourceCascade.rgbBytes,
                  let lo=sample(origin,zoom:z),let hi=sample(end,zoom:z) else {continue}
            var alpha=1.0
            if out != nil {
                for (dx,dy,distance) in [(-1,0,x),(1,0,256-x),(0,-1,y),(0,1,256-y)] {
                    let nx=tx+dx,ny=ty+dy
                    if nx>=lo.0,nx<=hi.0,ny>=lo.1,ny<=hi.1,
                       address(z,nx,ny).flatMap({color[$0]})==nil {
                        alpha *= min(1,max(0,distance/36))
                    }
                }
            }
            guard alpha>0 else {continue}
            let rgb=bilinear(x-0.5,y-0.5) { px,py in
                let i=(min(255,max(0,py))*256+min(255,max(0,px)))*3
                return SIMD3(Double(image[i]),Double(image[i+1]),Double(image[i+2]))
            }
            if let previous=out {out=previous+(rgb-previous)*alpha}
            else {base=z;out=rgb}
            top=z
        }
        return out.map {rgb in
            let channels=SIMD3(UInt8(rgb.x.rounded()),UInt8(rgb.y.rounded()),UInt8(rgb.z.rounded()))
            return (channels,base,top)
        }
    }
}
