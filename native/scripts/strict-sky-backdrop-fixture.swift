import Foundation
import TailfinCore

@main struct BackdropFixture {
    struct Plan:Decodable {
        struct Shot:Decodable {
            struct Camera:Decodable {
                let eye,right,up,forward:[Double]
                let verticalFOVDeg:Double
            }
            let camera:Camera
        }
        let drawable:[Int]
        let maximumTerrainHeightMetres:Double
        let shots:[Shot]
    }

    static func main()throws {
        let plan=try JSONDecoder().decode(Plan.self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])))
        let held=plan.shots[0].camera,ceiling=plan.maximumTerrainHeightMetres
        func v(_ a:[Double])->SIMD3<Double> {SIMD3(a[0],a[1],a[2])}
        let eye=v(held.eye),f=v(held.forward),up=v(held.up),right=v(held.right)
        let y=1/tan(held.verticalFOVDeg*Double.pi/360)
        let lens=SIMD2(y*Double(plan.drawable[1])/Double(plan.drawable[0]),y)
        func camera(_ E:SIMD3<Double>?=nil,_ R:SIMD3<Double>?=nil,_ U:SIMD3<Double>?=nil,
                    _ F:SIMD3<Double>?=nil,_ L:SIMD2<Double>?=nil,_ N:Double=0.08)->NativeCloudCamera {
            .init(eye:E ?? eye,right:R ?? right,up:U ?? up,forward:F ?? f,lens:L ?? lens,near:N)
        }
        let c=camera(),sun=SIMD2(14.0,238.0),wind=SIMD2(12.0,-8.4),elapsed=2.0
        func radiance(_ e:SIMD3<Double>,sunAt:SIMD2<Double>?=nil,offset:SIMD2<Double>?=nil,time:Double?=nil)->SkyRadiance.Input {
            let angles=sunAt ?? sun
            return AircraftEnvironment.Radiance(weather:.goldenCumulus,enabled:true,effects:true,cockpit:false,
                coverage:0.51,camera:e,elevation:angles.x,azimuth:angles.y,elapsed:time ?? elapsed,wind:offset ?? wind).sky
        }
        let palette=FlightAtmosphere(weather:.goldenCumulus,cloudsVisible:true,weatherEffects:true,cockpit:false,
            rawCoverage:0.51,altitude:eye.y,sunElevation:sun.x).palette
        func allow(_ a:NativeCloudCamera,_ b:NativeCloudCamera,peak:Double=2500,sky:SkyRadiance.Input?=nil)->Bool {
            StrictOfflineSkyBackdrop.eligible(strict:true,hdr:true,paired:true,completeInputs:true,transitioning:false,
                camera:a,scene:b,sky:sky ?? radiance(a.eye),planetCeiling:ceiling,pairCeiling:peak)
        }
        precondition(allow(c,c))
        var maskAdmissions=0
        for q in 0..<32 {
            let flags=(0..<5).map {q&(1<<$0) != 0}
            let ok=StrictOfflineSkyBackdrop.eligible(strict:flags[0],hdr:flags[1],paired:flags[2],
                completeInputs:flags[3],transitioning:flags[4],camera:c,scene:c,sky:radiance(c.eye),
                planetCeiling:ceiling,pairCeiling:2500)
            precondition(ok==(q==15))
            if ok {maskAdmissions+=1}
        }
        let low=camera(.init(eye.x,ceiling,eye.z))
        let below=camera(.init(eye.x,6000,eye.z))
        let facingDown=camera(nil,nil,nil,-f)
        let oneCornerDown=camera(nil,nil,.init(0,1,0),.init(1,0.2,0))
        let tangent=camera(nil,.init(1,0,0),.init(0,1,0),.init(1,1/lens.y,0))
        let invalidLens=camera(nil,nil,nil,nil,.init(.nan,lens.y))
        let invalidNear=camera(nil,nil,nil,nil,nil,0)
        let moved=camera(eye + SIMD3<Double>(1,0,0))
        let rolled=camera(nil,.init(right.x,0.07,right.z))
        let resized=camera(nil,nil,nil,nil,lens*1.01)
        let rails:[(NativeCloudCamera,NativeCloudCamera,Double)]=[(low,low,2500),(below,below,2500),
            (facingDown,facingDown,2500),(oneCornerDown,oneCornerDown,2500),(tangent,tangent,2500),
            (invalidLens,invalidLens,2500),(invalidNear,invalidNear,2500),(c,moved,2500),(c,rolled,2500),
            (c,resized,2500),(c,c,eye.y),(c,c,.nan)]
        for (bg,scene,max) in rails {precondition(!allow(bg,scene,peak:max))}
        precondition(!allow(c,c,sky:radiance(moved.eye)))
        let D=Daylight.direction(for:sun)
        func same(_ stage:SkyRadiance.Input)->Bool {
            StrictOfflineSkyBackdrop.matches(stage,palette:palette,sun:D,wind:wind,elapsed:elapsed)
        }
        let valid=radiance(c.eye)
        precondition(same(valid))
        precondition(!same(radiance(c.eye,sunAt:sun + SIMD2<Double>(1,1))))
        precondition(!same(radiance(c.eye,offset:wind + SIMD2<Double>(1,0))))
        precondition(!same(radiance(c.eye,time:elapsed+0.1)))
        let width=22_000.0,n=257,spacing=width/Double(n-1)
        let mesh=GroundMesh(count:n,spacing:spacing,origin:SIMD2(repeating:-width/2),sample:{xy in
            1250+xy.x/1200+xy.y/1500
        })!
        let grid=SIMD4(Float(mesh.origin.x),Float(mesh.origin.y),Float(mesh.spacing),Float(n))
        let pair=StrictOfflineSkyBackdrop.Coverage(mesh:mesh,rgbaCount:n*n*4,drawGrid:grid)!
        let peak=Double(mesh.heights.max()!),coarseLensY=1/tan(16*Double.pi/180)
        let coarseLens=SIMD2(coarseLensY*1300/2000,coarseLensY)
        func local(_ ey:Double=6000,_ x:Double=0,_ z:Double=0,_ pitch:Double=50,
                   _ invalidBasis:Bool=false)->NativeCloudCamera {
            let t=pitch*Double.pi/180
            return NativeCloudCamera(eye:SIMD3(x,ey,z),right:SIMD3(1,invalidBasis ? 0.1:0,0),
                up:SIMD3(0,cos(t),sin(t)),forward:SIMD3(0,sin(t),-cos(t)),lens:coarseLens)
        }
        let take=local()
        func alternate(_ a:NativeCloudCamera,_ b:NativeCloudCamera,
                       peak limit:Double?=nil,pair proof:StrictOfflineSkyBackdrop.Coverage?=nil,
                       complete:Bool=true,transition:Bool=false)->Bool {
            StrictOfflineSkyBackdrop.eligible(strict:true,hdr:true,paired:true,completeInputs:complete,transitioning:transition,
                camera:a,scene:b,sky:radiance(a.eye),planetCeiling:ceiling,pairCeiling:limit ?? peak,coverage:proof)
        }
        precondition(alternate(take,take,pair:pair))
        precondition(!alternate(take,take)) // same view and no certified pair
        precondition(!alternate(take,take,pair:pair,complete:false))
        precondition(!alternate(take,take,pair:pair,transition:true))
        precondition(!alternate(take,local(6000,1),pair:pair))
        precondition(!alternate(take,take,peak:6000,pair:pair))
        precondition(!alternate(take,take,peak:.nan,pair:pair))
        let rejected=[local(6000,0,-5600),local(6000,11000-spacing/2),
                      local(6000,11001),local(6000,0,0,16),local(6000,0,0,-50),
                      local(6000,0,0,50,true),local(.nan)]
        for view in rejected {precondition(!alternate(view,view,pair:pair))}
        precondition(StrictOfflineSkyBackdrop.Coverage(mesh:mesh,rgbaCount:n*n*4-1,drawGrid:grid)==nil)
        precondition(StrictOfflineSkyBackdrop.Coverage(mesh:mesh,rgbaCount:n*n*4,drawGrid:grid+SIMD4(0,0,0.01,0))==nil)
        var localAdmissions=0
        for q in 0..<32 {
            let flags=(0..<5).map {q&(1<<$0) != 0}
            let ok=StrictOfflineSkyBackdrop.eligible(strict:flags[0],hdr:flags[1],paired:flags[2],
                completeInputs:flags[3],transitioning:flags[4],camera:take,scene:take,sky:radiance(take.eye),
                planetCeiling:ceiling,pairCeiling:peak,coverage:pair)
            precondition(ok==(q==15))
            if ok {localAdmissions+=1}
        }
        print(#"{"certifiedHeldCamera":true,"booleans":32,"eligibleBooleanArm":\#(maskAdmissions),"refusedGeometryAndInputs":\#(rails.count+4),"localCertificateArms":32,"localAdmissions":\#(localAdmissions),"localRefusals":\#(rejected.count+8),"rendered":false}"#)
    }
}
