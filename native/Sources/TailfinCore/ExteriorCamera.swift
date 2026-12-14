// Exterior placement formulas from Felix Yang's MIT-licensed Tailfin camera rig.
import Foundation

public struct ExteriorCameraPose: Sendable {
    public let eye, target, up: SIMD3<Double>
    public let fovDegrees: Double
}

public struct ExteriorCamera: Sendable {
    private var offset = SIMD3<Double>.zero, aim = SIMD3<Double>.zero
    private var chaseYaw = 0.0, chaseBank = 0.0
    private var previousMode: FlightCameraMode?
    public init() {}

    public mutating func pose(input: CameraInput, heavy: Bool, position: SIMD3<Double>,
                              yaw: Double, pitch: Double, bank: Double, elapsed: Double,
                              dt: Double, elevation: (SIMD2<Double>) -> Double) -> ExteriorCameraPose {
        let mode=input.mode
        let snap=previousMode != mode || dt <= 0
        previousMode=mode
        let oYaw=input.orbitYaw,oPitch=input.orbitPitch,zoom=input.zoom
        let worldUp=SIMD3<Double>(0,1,0)
        func body(_ v: SIMD3<Double>) -> SIMD3<Double> { Self.rotate(v,yaw,pitch,-bank) }
        func orbit(_ v: SIMD3<Double>) -> SIMD3<Double> { Self.rotate(v,yaw+oYaw,0,0) }
        var eye, target: SIMD3<Double>
        var up=worldUp
        let fov: Double
        switch mode {
        case .wing:
            if heavy {
                let a=0.72+Self.clamp(oYaw,-1.14,0.65)
                eye=body(SIMD3(-3.11,0.585,-15.2))
                target=body(SIMD3(-3.11-19*cos(a),-2.4-oPitch*16,-15.2+19*sin(a)))
                fov=Self.clamp(58*zoom,34,73)
            } else {
                eye=body(SIMD3(-7.95*zoom,1.32+oPitch*2.2,2.35+oYaw*2.6))
                target=body(SIMD3(0.9,-0.15,-3.6))
                fov=50
            }
            let blended=worldUp*0.35+body(worldUp)*0.65
            up=blended/sqrt(blended.x*blended.x+blended.y*blended.y+blended.z*blended.z)
        case .airToAir:
            fov=34
            let dx=sin(elapsed*0.41)*0.28,dy=sin(elapsed*0.57+1.1)*0.16,dz=cos(elapsed*0.33)*0.24
            eye=orbit(SIMD3(8.2+dx,1.72+dy+oPitch*4.2,-11.1+dz)*zoom)*(heavy ? 8.2 : 1)
            target=body(SIMD3(-0.12,0.06,0.25))*(heavy ? 5.7 : 1)
        case .valley:
            fov=54
            eye=orbit(SIMD3(11.2,4.9+oPitch*6.5,20.6)*zoom)*(heavy ? 7.15 : 1)
            target=orbit(SIMD3(-1.6,-4.6,-16.5))*(heavy ? 5.7 : 1)
        default:
            fov=46
            if snap { chaseYaw=yaw; chaseBank=bank }
            else {
                let a=1-exp(-4.2*dt)
                chaseYaw=Self.wrap(chaseYaw+Self.wrap(yaw-chaseYaw)*a)
                chaseBank+=(bank-chaseBank)*a
            }
            let length=hypot(5.6,hypot(3.05,14.2))
            let s=Self.clamp((oPitch-0.06)/(0.73-0.06),0,1), overhead=s*s*(3-2*s)
            let dist=length*zoom*(1+0.105*overhead), az=atan2(-5.6,14.2)
            let el=Self.clamp(asin(3.05/length)+oPitch,-0.35,0.92)
            func chase(_ v: SIMD3<Double>) -> SIMD3<Double> {
                Self.rotate(v,chaseYaw+oYaw,pitch*0.3,-chaseBank*0.26)
            }
            eye=chase(SIMD3(sin(az)*cos(el)*dist,sin(el)*dist,cos(az)*cos(el)*dist))*(heavy ? 7.15 : 1)
            target=chase(SIMD3(0.8-overhead*0.63,-0.55,-5.2+overhead*3.85))*(heavy ? 3.2 : 1)
        }
        let a=snap ? 1 : 1-exp(-(mode == .wing || mode == .airToAir ? 24 : 6.5*1.4)*dt)
        if snap { offset=eye; aim=target }
        else { offset+=(eye-offset)*a; aim+=(target-aim)*a }
        var camera=position+offset
        camera.y=max(camera.y,max(0,elevation(SIMD2(camera.x,camera.z)))+6)
        return ExteriorCameraPose(eye:camera,target:position+aim,up:up,fovDegrees:fov)
    }

    private static func rotate(_ v: SIMD3<Double>,_ y: Double,_ p: Double,_ r: Double) -> SIMD3<Double> {
        // Intrinsic YXZ orientation, applied to a vector from right to left.
        let a=SIMD3(v.x*cos(r)-v.y*sin(r),v.x*sin(r)+v.y*cos(r),v.z)
        let b=SIMD3(a.x,a.y*cos(p)-a.z*sin(p),a.y*sin(p)+a.z*cos(p))
        return SIMD3(b.x*cos(y)+b.z*sin(y),b.y,-b.x*sin(y)+b.z*cos(y))
    }
    private static func clamp(_ x:Double,_ lo:Double,_ hi:Double)->Double { min(hi,max(lo,x)) }
    private static func wrap(_ x:Double)->Double {
        let y=(x+Double.pi).truncatingRemainder(dividingBy:2*Double.pi)
        return (y < 0 ? y + 2*Double.pi : y)-Double.pi
    }
}
