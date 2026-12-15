import Foundation

/// MaterialX noise subset from MIT Three.js r187 (see native/THREE-NOTICE.txt).
public enum CirrusMaterialX {
    static func hash(_ x:Int,_ y:Int,_ z:Int)->UInt32 {
        let s:UInt32=0xdeadbf08
        return final(s &+ UInt32(truncatingIfNeeded:x),s &+ UInt32(truncatingIfNeeded:y),s &+ UInt32(truncatingIfNeeded:z))
    }
    static func rot(_ n:UInt32,_ k:Int)->UInt32 {(n<<k)|(n>>(32-k))}
    static func final(_ i:UInt32,_ j:UInt32,_ k:UInt32)->UInt32 {
        var a=i,b=j,c=k
        c ^= b;c &-= rot(b,14);a ^= c;a &-= rot(c,11);b ^= a;b &-= rot(a,25)
        c ^= b;c &-= rot(b,16);a ^= c;a &-= rot(c,4);b ^= a;b &-= rot(a,14);c ^= b;c &-= rot(b,24)
        return c
    }
    static func feature(_ x:Int,_ y:Int,_ z:Int)->SIMD3<Double> {
        let s:UInt32=0xdeadbf0c
        var a=s &+ UInt32(truncatingIfNeeded:x),b=s &+ UInt32(truncatingIfNeeded:y),c=s &+ UInt32(truncatingIfNeeded:z)
        a &-= c;a ^= rot(c,4);c &+= b;b &-= a;b ^= rot(a,6);a &+= c;c &-= b;c ^= rot(b,8);b &+= a
        a &-= c;a ^= rot(c,16);c &+= b;b &-= a;b ^= rot(a,19);a &+= c;c &-= b;c ^= rot(b,4);b &+= a
        return SIMD3(Double(final(a,b,c)),Double(final(a &+ 1,b,c)),Double(final(a &+ 2,b,c)))/4294967295
    }
    static func valid(_ p:SIMD3<Double>)->Bool {
        [p.x,p.y,p.z].allSatisfy {$0.isFinite && abs($0)<Double(Int32.max)-2}
    }
    public static func noise(_ p:SIMD3<Double>)->Double {
        guard valid(p) else {return 0}
        let x=floor(p.x),y=floor(p.y),z=floor(p.z)
        let f=p-SIMD3(x,y,z)
        func fade(_ t:Double)->Double {t*t*t*(t*(t*6-15)+10)}
        let a=fade(f.x),b=fade(f.y),c=fade(f.z)
        func g(_ dx:Int,_ dy:Int,_ dz:Int)->Double {
            let h=hash(Int(x)+dx,Int(y)+dy,Int(z)+dz)&15
            let px=f.x-Double(dx),py=f.y-Double(dy),pz=f.z-Double(dz)
            let u=h<8 ? px:py,v=h<4 ? py:(h==12 || h==14 ? px:pz)
            return (h&1==0 ? u:-u)+(h&2==0 ? v:-v)
        }
        func mix(_ x:Double,_ y:Double,_ t:Double)->Double {x+(y-x)*t}
        func plane(_ z:Int)->Double {mix(mix(g(0,0,z),g(1,0,z),a),mix(g(0,1,z),g(1,1,z),a),b)}
        return mix(plane(0),plane(1),c)*0.9820
    }
    public static func worley(_ p:SIMD3<Double>)->Double {
        guard valid(p) else {return 0}
        let x=floor(p.x),y=floor(p.y),z=floor(p.z)
        let f=p-SIMD3(x,y,z)
        var d=Double.infinity
        for i in -1...1 {for j in -1...1 {for k in -1...1 {
            let offset=SIMD3(Double(i),Double(j),Double(k))
            let q=offset+feature(Int(x)+i,Int(y)+j,Int(z)+k)-f
            d=min(d,q.x*q.x+q.y*q.y+q.z*q.z)
        }}}
        return sqrt(d)
    }
}
public enum CirrusLeather {
    public struct Values:Sendable {
        public let color,sheen:SIMD3<Double>
        public let rough,height,sheenRough,specular,relief,ao:Double
    }
    public struct Fields:Sendable {
        public let color,sheen:SIMD3<Double>
        public let rough,height:Double
    }
    static func aa(_ size:Double,_ footprint:Double)->Double {1-CirrusProceduralCabin.smooth(footprint,size*0.3,size*0.8)}
    static func mix(_ a:Double,_ b:Double,_ w:Double)->Double {a+(b-a)*w}
    static func mix(_ a:SIMD3<Double>,_ b:SIMD3<Double>,_ w:Double)->SIMD3<Double> {a+(b-a)*w}
    public static func nappa(at p:SIMD3<Double>,footprint:Double)->Fields {
        let g=aa(0.0009,footprint),w=aa(0.022,footprint)
        let crease=1-CirrusProceduralCabin.smooth(CirrusMaterialX.worley(p*1100),0,0.35)
        let wrinkle=CirrusMaterialX.noise(p*45)*0.18, pebble=CirrusMaterialX.noise(p*216)*aa(0.0046,footprint)
        let color=CirrusProceduralCabin.color(0x353330)*(1-crease*g*0.075+wrinkle*w*0.08+pebble*0.135)
        return .init(color:color,sheen:CirrusProceduralCabin.color(0x888d96)*0.25,
                     rough:0.51+mix(0.22,crease,g)*0.14+pebble*0.085,height:-crease*g+wrinkle*w+pebble*0.22)
    }
    public static func suede(at p:SIMD3<Double>,footprint:Double)->Fields {
        let fibre=CirrusMaterialX.noise(p*4000)*aa(0.00025,footprint),nap=CirrusMaterialX.noise(p*60)*aa(0.016,footprint)
        return .init(color:CirrusProceduralCabin.color(0x827566)*(1+nap*0.075),sheen:CirrusProceduralCabin.color(0xb2a698)*0.44,
                     rough:min(0.95,max(0.9,0.925+nap*0.025)),height:fibre*0.75+nap*0.25)
    }
    public static func carpet(at p:SIMD3<Double>,footprint:Double)->Fields {
        let l=aa(0.0025,footprint),t=aa(0.008,footprint)
        let loop=CirrusMaterialX.worley(p*400),tuft=CirrusMaterialX.noise(p*125)
        let color=CirrusProceduralCabin.color(0x1a1b1e)*(1-loop*l*0.14+tuft*t*0.08)
        return .init(color:color,sheen:CirrusProceduralCabin.color(0x5c6068)*0.35,
                     rough:0.97,height:(1-loop)*0.65*l+tuft*0.35*t)
    }
    public static func procedural(role:AircraftCockpitRole,at p:SIMD3<Double>,normalY:Double,footprint:Double,vertexAO:Double,
                                  validAtlas:Bool,u:Double,v:Double)->Values? {
        guard role == .hull || role == .trim || role == .interior,
              CirrusMaterialX.valid(p*4000),[normalY,footprint,vertexAO].allSatisfy(\.isFinite) else {return nil}
        if role.canUseAtlas && validAtlas && CirrusCabinSheen.mappedAtlas(u:u,v:v) != nil {return nil}
        let a=nappa(at:p,footprint:footprint)
        func s(_ x:Double,_ a:Double,_ b:Double)->Double {CirrusProceduralCabin.smooth(x,a,b)}
        if role == .hull {
            let b=suede(at:p,footprint:footprint),w=s(p.y,0.1985,0.2015)
            let seam=(1-s(abs(p.y-0.2),0.0008,0.0018))*aa(0.003,footprint)
            return Values(color:mix(a.color,b.color,w)*(1-seam*0.42),sheen:mix(a.sheen,b.sheen,w),
                          rough:mix(a.rough,b.rough,w),height:mix(a.height,b.height,w)-seam*1.2,
                          sheenRough:mix(0.5,0.45,w),specular:mix(0.5,0.25,w),relief:mix(0.0006,0.00015,w),ao:vertexAO)
        }
        let w=role == .interior ? (1-s(p.y,-0.24,-0.2))*s(normalY,0.55,0.68):0
        let b=w>0 ? carpet(at:p,footprint:footprint):a
        return Values(color:mix(a.color,b.color,w),sheen:mix(a.sheen,b.sheen,w),rough:mix(a.rough,b.rough,w),
                      height:mix(a.height,b.height,w),sheenRough:mix(0.5,0.65,w),specular:mix(0.5,0.15,w),
                      relief:mix(0.0006,0.0012,w),ao:vertexAO)
    }
}
