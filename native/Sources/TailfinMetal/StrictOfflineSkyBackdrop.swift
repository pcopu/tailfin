import Foundation
import TailfinCore

/// A background choice, never a visible-sky or cloud classification.
/// Uncertified rays keep the existing strict HDR background.
enum StrictOfflineSkyBackdrop {
    /// Only a full local, finite, visible mesh in the already-bound render
    /// basis may supply this proof. The host binds the immutable resources.
    struct Coverage {
        let grid:SIMD4<Float>
        private let lo,hi:SIMD2<Double>

        init?(mesh:GroundMesh,rgbaCount:Int,drawGrid:SIMD4<Float>) {
            let n=mesh.count
            guard (2...257).contains(n),mesh.heights.count==n*n,rgbaCount==n*n*4 else {return nil}
            let grid=SIMD4(Float(mesh.origin.x),Float(mesh.origin.y),Float(mesh.spacing),Float(n))
            guard grid==drawGrid,grid.x.isFinite,grid.y.isFinite,grid.z.isFinite,grid.z>0 else {return nil}
            let origin=SIMD2(Double(grid.x),Double(grid.y)),span=Double(grid.z)*Double(n-1)
            // Contract by a full cell plus a Float32 coordinate margin. This
            // also bounds either fused or separately rounded vertex multiply/add.
            let edgeError=(abs(origin.x)+abs(origin.y)+span+1)*64*Double(Float.ulpOfOne)
            let inset=Double(grid.z)+edgeError
            guard inset.isFinite,span>2*inset else {return nil}
            self.grid=grid;lo=origin+SIMD2(repeating:inset)
            hi=origin+SIMD2(repeating:span-inset)
        }

        func clears(_ camera:NativeCloudCamera,planet:Double,peak:Double)->Bool {
            guard planet.isFinite,peak.isFinite,planet>0,
                  StrictOfflineSkyBackdrop.upward(camera) else {return false}
            // Use the actual Float32 sky/terrain pose. Requiring the eye
            // above the whole measured pair avoids local near/depth ambiguity.
            func gpu(_ v:SIMD3<Double>)->SIMD3<Double> {SIMD3<Double>(SIMD3<Float>(v))}
            let eye=gpu(camera.eye),cap=max(planet,peak)+1
            func inside(_ point:SIMD2<Double>)->Bool {
                point.x>lo.x && point.x<hi.x && point.y>lo.y && point.y<hi.y
            }
            guard eye.y>peak+1,cap.isFinite,inside(SIMD2(eye.x,eye.z)),eye.y<cap else {return false}
            let f=gpu(camera.forward),right=gpu(camera.right),up=gpu(camera.up)
            let invX=1/Double(Float(camera.lens.x)),invY=1/Double(Float(camera.lens.y))
            let r=right*invX,u=up*invY
            func dot(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Double {a.x*b.x+a.y*b.y+a.z*b.z}
            let ru=abs(dot(right,up)),rf=abs(dot(right,f)),uf=abs(dot(up,f))
            let gram=max(abs(dot(right,right)-1)+ru+rf,abs(dot(up,up)-1)+ru+uf,abs(dot(f,f)-1)+rf+uf)
            guard gram.isFinite,gram<=1e-5,invX.isFinite,invY.isFinite else {return false}
            let clamp=64*Double(Float.ulpOfOne)
            let inverseMismatch=max(1,invX,invY)*gram/(1-gram)
            // B^T is the terrain's world-to-view basis. Relative to the sky
            // ray B*t, its exact inverse is B*(B^T*B)^-1*t. Bound that small
            // Gram error as well as the shader's Float32 arithmetic.
            func error(_ i:Int)->Double {
                (abs(f[i])+abs(r[i])+abs(u[i])+1)*clamp +
                    (abs(f[i])+abs(right[i])+abs(up[i]))*inverseMismatch
            }
            let ex=error(0),ey=error(1),ez=error(2),rise=cap-eye.y
            for h in [-1.0,1] {for v in [-1.0,1] {
                let d=f+r*h+u*v,low=d.y-ey,high=d.y+ey
                guard low.isFinite,high.isFinite,low>0 else {return false}
                // With positive denominators, project all extremal corners
                // of each error box. Any interior direction plus bounded
                // roundoff is in their convex hull. Perspective maps that
                // hull inside the hull of the projected extrema.
                for dy in [low,high] {for dx in [d.x-ex,d.x+ex] {for dz in [d.z-ez,d.z+ez] {
                    let travel=rise/dy
                    guard inside(SIMD2(eye.x+travel*dx,eye.z+travel*dz)) else {return false}
                }}}
            }}
            return true
        }
    }

    static func eligible(strict:Bool,hdr:Bool,paired:Bool,completeInputs:Bool,transitioning:Bool,
                         camera:NativeCloudCamera,scene:NativeCloudCamera,sky:SkyRadiance.Input,
                         planetCeiling:Double,pairCeiling:Double,coverage:Coverage?=nil)->Bool {
        guard strict,hdr,paired,completeInputs,!transitioning,
              camera.eye==scene.eye,camera.right==scene.right,camera.up==scene.up,
              camera.forward==scene.forward,camera.lens==scene.lens,camera.near==scene.near,
              sky.camera==camera.eye,planetCeiling.isFinite,pairCeiling.isFinite,
              camera.lens.x>0,camera.lens.y>0,upward(camera) else {return false}
        return camera.eye.y>max(planetCeiling,pairCeiling) ||
            coverage?.clears(camera,planet:planetCeiling,peak:pairCeiling)==true
    }

    // The vector's unnormalized Y is affine over the rectangle. Test its
    // lowest possible corner with the same Float32 inputs as the Metal draw.
    // Refuse roundoff-sized margins, rather than promising a tangent ray.
    static func upward(_ c:NativeCloudCamera)->Bool {
        let values=[c.eye,c.right,c.up,c.forward]
        guard values.allSatisfy({$0.x.isFinite && $0.y.isFinite && $0.z.isFinite}),
              c.near.isFinite,c.near>0,c.lens.x.isFinite,c.lens.y.isFinite,
              c.lens.x>0,c.lens.y>0 else {return false}
        let forward=Float(c.forward.y)
        let halfX=abs(Float(c.right.y))/Float(c.lens.x),halfY=abs(Float(c.up.y))/Float(c.lens.y)
        let error=(abs(forward)+halfX+halfY)*(8*Float.ulpOfOne)
        let minimum=forward-halfX-halfY
        return minimum.isFinite && minimum>error
    }

    // Same actual frame palette and solar/weather coordinates, not a
    // replacement HDR graph, exposure control, or cloud representation.
    static func matches(_ sky:SkyRadiance.Input,palette:SkyLighting,sun:SIMD3<Double>,
                        wind:SIMD2<Double>,elapsed:Double)->Bool {
        sky.sun==sun && sky.wind==wind && sky.elapsed==elapsed &&
        sky.sunColor==palette.sun && sky.zenith==palette.zenith && sky.mid==palette.mid &&
        sky.horizon==palette.horizon && sky.warm==palette.warm &&
        sky.cloudTop==palette.cloudTop && sky.cloudBase==palette.cloudBase
    }
}
