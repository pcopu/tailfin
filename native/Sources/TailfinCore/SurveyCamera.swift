// Survey release and formation framing from Felix Yang's MIT Tailfin camera sources.
import Foundation

public struct SurveyCamera: Sendable {
    public struct Subject: Sendable {
        public let point: SIMD2<Double>
        public let elevation: Double?
        public let fov: Double
        public init(point: SIMD2<Double>, elevation: Double?=nil, fov: Double=26) {
            (self.point,self.elevation,self.fov)=(point,elevation,fov)
        }
    }

    public struct Pose: Sendable {
        public let eye, forward, right, up: SIMD3<Double>
        public let fov, focus: Double
    }

    private struct Basis {
        var right, up, forward: SIMD3<Double>
        func world(_ v:SIMD3<Double>)->SIMD3<Double> { right*v.x+up*v.y-forward*v.z }
    }

    private var initialized=false
    private var altitude=0.0, releaseAzimuth=0.0
    public init() {}

    public mutating func pose(position:SIMD3<Double>, yaw:Double, dt:Double, aspect:Double,
                              input:CameraInput, subject:Subject?, wingspan:Double,
                              elevation:(SIMD2<Double>)->Double)->Pose {
        let worldUp=SIMD3<Double>(0,1,0), plane=SIMD2(position.x,position.z)
        let formation=input.mode == .formation
        let point=subject?.point ?? plane
        let delta=point-plane
        let range=subject == nil ? Double.infinity : hypot(delta.x,delta.y)
        let release=Self.smooth(range,16000,23000)
        var distance=0.0,depression=0.0,eye=position
        var basis=Self.euler(yaw,0)
        if let subject, release<1 {
            let height=subject.elevation ?? max(0,elevation(point))
            altitude = initialized && dt>0 ? altitude+(height-altitude)*(1-exp(-4.8*dt)) : height
            let y=altitude-(delta.x*delta.x+delta.y*delta.y)/12742000
            let target=SIMD3(point.x,y,point.y), baseline=target-position
            distance=Self.length(baseline)
            depression=atan2(position.y-y,range)
            let ahead = -delta.x*sin(yaw)-delta.y*cos(yaw)
            let upYaw = yaw+Double.pi*Self.smooth(-ahead,0,max(1450,position.y*0.46))
            let a=Self.smooth(formation ? range : max(abs(ahead),range-2000),
                              position.y*(formation ? 0.1 : 0.57),
                              position.y*(formation ? 0.44 : 1.1))
            let reference=SIMD3(-sin(upYaw),0,-cos(upYaw))*(1-a)+worldUp*a
            if distance>1e-9 {
                let f=baseline/distance
                let r=Self.unit(Self.cross(f,reference),fallback:basis.right)
                basis=Basis(right:r,up:Self.cross(r,f),forward:f)
            }
            let heading=atan2(-delta.x,-delta.y)-yaw
            releaseAzimuth=release>0 ? releaseAzimuth+Self.wrap(heading-releaseAzimuth) : Self.wrap(heading)
        }
        if release>0 {
            let p=depression+(atan(0.77)-depression)*release
            basis=Self.euler(yaw+releaseAzimuth*(1-release),-p)
        }
        let freeFocus=max(0,position.y-elevation(plane))*hypot(1,0.77)/0.77
        var focus=distance+(freeFocus-distance)*release
        let s=subject?.fov ?? 26
        let fov=min(57,max(3.5,(s+(26-s)*release)*input.zoom))
        if formation {
            let d=max(1,focus),height=tan(fov*Double.pi/360),width=height*max(0.1,aspect)
            let portrait=Self.smooth(aspect,0.76,1.45),framing=0.405+(0.33-0.405)*portrait
            let depth=min(0.74*d,wingspan/(2*framing*min(width,height*1.95)))
            let ax=min(0.52,max(-0.52,-0.435*portrait+input.orbitYaw))*width
            let ay=min(0.53,max(-0.53,-0.46+0.23*portrait+input.orbitPitch))*height
            let tx = -0.61*ax, ty = -0.58*ay
            let dx=(tx-ax)*depth,dy=(ty-ay)*depth
            let a=1+tx*tx+ty*ty,b=tx*dx+ty*dy,c=dx*dx+dy*dy-d*d
            let gap=(sqrt(max(0,b*b-a*c))-b)/a
            let local=Self.unit(SIMD3(dx+tx*gap,dy+ty*gap,-gap),fallback:SIMD3(0,0,-1))
            // Quaternion carrying the chosen local line onto the optical axis.
            let optical=SIMD3<Double>(0,0,-1),v=Self.cross(local,optical)
            let w=1-local.z, k=1/sqrt(w*w+Self.length(v)*Self.length(v))
            func map(_ p:SIMD3<Double>)->SIMD3<Double> {
                let q=v*k,t=Self.cross(q,p)*2
                return basis.world(p+t*(w*k)+Self.cross(q,t))
            }
            eye -= map(SIMD3(ax*depth,ay*depth,-depth))
            basis=Basis(right:map(SIMD3(1,0,0)),up:map(SIMD3(0,1,0)),forward:map(SIMD3(0,0,-1)))
            focus=depth+gap
        } else {
            func map(_ p:SIMD3<Double>)->SIMD3<Double> {
                basis.world(ExteriorCamera.rotate(p,input.orbitYaw,-input.orbitPitch,0))
            }
            basis=Basis(right:map(SIMD3(1,0,0)),up:map(SIMD3(0,1,0)),forward:map(SIMD3(0,0,-1)))
        }
        initialized=true
        return Pose(eye:eye,forward:basis.forward,right:basis.right,up:basis.up,fov:fov,focus:focus)
    }

    private static func euler(_ yaw:Double,_ pitch:Double)->Basis {
        func r(_ v:SIMD3<Double>)->SIMD3<Double> { ExteriorCamera.rotate(v,yaw,pitch,0) }
        return Basis(right:r(SIMD3(1,0,0)),up:r(SIMD3(0,1,0)),forward:r(SIMD3(0,0,-1)))
    }
    private static func cross(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->SIMD3<Double> {
        SIMD3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)
    }
    private static func length(_ v:SIMD3<Double>)->Double { sqrt(v.x*v.x+v.y*v.y+v.z*v.z) }
    private static func unit(_ v:SIMD3<Double>,fallback:SIMD3<Double>)->SIMD3<Double> {
        let n=length(v)
        return n > 1e-9 ? v/n : fallback
    }
    private static func smooth(_ x:Double,_ low:Double,_ high:Double)->Double {
        if x<=low { return 0 }; if x>=high { return 1 }
        let t=(x-low)/(high-low)
        return t*t*(3-2*t)
    }
    private static func wrap(_ x:Double)->Double {
        let y=(x+Double.pi).truncatingRemainder(dividingBy:2*Double.pi)
        return (y<0 ? y+2*Double.pi : y)-Double.pi
    }
}
