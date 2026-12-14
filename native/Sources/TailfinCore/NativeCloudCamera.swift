import Foundation

/// Matrix bridge between the native flight camera's infinite reverse-depth
/// projection and the cloud passes' world-space ray/projection contract.
public struct NativeCloudCamera:Sendable {
    public let eye,right,up,forward:SIMD3<Double>
    public let lens:SIMD2<Double>
    public let near:Double
    public init(eye:SIMD3<Double>,right:SIMD3<Double>,up:SIMD3<Double>,forward:SIMD3<Double>,
                lens:SIMD2<Double>,near:Double=0.08) {
        (self.eye,self.right,self.up,self.forward,self.lens,self.near)=(eye,right,up,forward,lens,near)
    }
    public var world:CloudHistory.Transform {
        .init(SIMD4(right,0),SIMD4(up,0),SIMD4(-forward,0),SIMD4(eye,1))
    }
    public var inverseProjection:CloudHistory.Transform {
        .init(SIMD4(1/lens.x,0,0,0),SIMD4(0,1/lens.y,0,0),SIMD4(0,0,0,1/near),SIMD4(0,0,-1,0))
    }
    public var viewProjection:CloudHistory.Transform {
        .init(SIMD4(lens.x*right.x,lens.y*up.x,0,forward.x),
              SIMD4(lens.x*right.y,lens.y*up.y,0,forward.y),
              SIMD4(lens.x*right.z,lens.y*up.z,0,forward.z),
              SIMD4(-lens.x*dot(eye,right),-lens.y*dot(eye,up),near,-dot(eye,forward)))
    }
    public var rotation:SIMD4<Double> {
        // Matrix-to-quaternion branches follow Three's orthonormal camera basis.
        let back = -forward,m11=right.x,m12=up.x,m13=back.x,m21=right.y,m22=up.y,m23=back.y
        let m31=right.z,m32=up.z,m33=back.z,trace=m11+m22+m33
        if trace>0 {
            let s=0.5/sqrt(trace+1)
            return SIMD4((m32-m23)*s,(m13-m31)*s,(m21-m12)*s,0.25/s)
        }
        if m11>m22 && m11>m33 {
            let s=2*sqrt(1+m11-m22-m33)
            return SIMD4(0.25*s,(m12+m21)/s,(m13+m31)/s,(m32-m23)/s)
        }
        if m22>m33 {
            let s=2*sqrt(1+m22-m11-m33)
            return SIMD4((m12+m21)/s,0.25*s,(m23+m32)/s,(m13-m31)/s)
        }
        let s=2*sqrt(1+m33-m11-m22)
        return SIMD4((m13+m31)/s,(m23+m32)/s,0.25*s,(m21-m12)/s)
    }
    private func dot(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Double {a.x*b.x+a.y*b.y+a.z*b.z}
}

private extension SIMD4 where Scalar==Double {
    init(_ v:SIMD3<Double>,_ w:Double) {self.init(v.x,v.y,v.z,w)}
}
