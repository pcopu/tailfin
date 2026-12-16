// Cockpit look smoothing and inertia from Felix Yang's MIT Tailfin camera rig.
import Foundation

public struct CockpitCameraPose: Sendable {
    public let eye, forward, right, up: SIMD3<Double>
}

public struct CockpitCamera: Sendable {
    private var initialized=false
    private var localYaw=0.0, localPitch=0.0
    private var head=SIMD3<Double>.zero
    public init() {}

    public mutating func snapLook(_ input:CameraInput) {
        localYaw=input.cockpitYaw;localPitch=input.cockpitPitch
    }

    public mutating func step(dt: Double, elapsed: Double, turbulence: Double, inCloud: Double,
                              load: Double, throttle: Double, position: SIMD3<Double>, yaw: Double,
                              pitch: Double, bank: Double, input: CameraInput,
                              pilotEye: SIMD3<Double> = .zero) -> CockpitCameraPose {
        let snap = !initialized || dt<=0
        initialized=true
        func damp(_ value:Double,_ target:Double,_ rate:Double)->Double {
            snap ? target : value+(target-value)*(1-exp(-rate*dt))
        }
        localYaw=damp(localYaw,input.cockpitYaw,14)
        localPitch=damp(localPitch,input.cockpitPitch,14)
        let shake=(turbulence*0.52+inCloud*0.44)*0.0075
        let gDip=max(-0.022,min(0.012,(load-1)*(-0.016)))
        let x=Atmosphere.turbulence(seconds:elapsed*2.1,phase:1.3)*shake
        let y=gDip+Atmosphere.turbulence(seconds:elapsed*2.4,phase:4.7)*shake
        let z=max(-0.008,min(0.008,(throttle-0.78)*0.008))
        head=SIMD3(damp(head.x,x,10),damp(head.y,y,10),damp(head.z,z,10))

        func body(_ v:SIMD3<Double>)->SIMD3<Double> { ExteriorCamera.rotate(v,yaw,pitch,-bank) }
        func look(_ v:SIMD3<Double>)->SIMD3<Double> {
            body(ExteriorCamera.rotate(v,-localYaw,localPitch,0))
        }
        return CockpitCameraPose(eye:position+body(pilotEye+SIMD3(0,0.08,-0.03)+head),
                                 forward:look(SIMD3(0,0,-1)),right:look(SIMD3(1,0,0)),up:look(SIMD3(0,1,0)))
    }
}
