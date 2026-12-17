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
        print("{\"certifiedHeldCamera\":true,\"booleans\":32,\"eligibleBooleanArm\":\(maskAdmissions),\"refusedGeometryAndInputs\":\(rails.count+4),\"rendered\":false}")
    }
}
