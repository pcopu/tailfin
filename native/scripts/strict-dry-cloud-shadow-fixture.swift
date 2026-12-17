import Foundation
import TailfinCore

@main struct StrictDryCloudFixture {
    struct Result:Encodable {
        let requestArms,admitted,phaseRefusals,cacheControls,receiptRefusals:Int
        let rendered=false
    }
    final class Identity {}
    static func main()throws {
        typealias S=StrictDryCloudShadow
        let chart=GeoAnchor(latitude:-14.27,longitude:35.45)!
        let changed=GeoAnchor(latitude:-14.27,longitude:35.45,center:.init(1e-15,0))!
        let origin=SIMD2<Double>(88,-19),local=SIMD2<Double>(-38,91)
        let preset=SIMD2<Double>(20,-14)
        var cloud=StrictRenderCloudPhase()
        precondition(cloud.install(anchor:chart,installed:chart,local:local,origin:origin,wind:preset,arrival:.geographicOnly))
        let phase=cloud.cameraPhase(chart:chart,origin:origin)!
        let solar=Daylight.direction(for:SIMD2(35,100)),eye=SIMD3<Double>(75,3300,17)
        let basis=S.Basis(eye:eye,wind:phase.sample.wind,sun:solar,base:2800,top:8400,elapsed:2)!
        let moved=S.Basis(eye:eye,wind:basis.wind+SIMD2(0.01,0),sun:solar,base:2800,top:8400,elapsed:2)!
        let changedTop=S.Basis(eye:eye,wind:basis.wind,sun:solar,base:2800,top:8450,elapsed:2)!
        let night=S.Basis(eye:eye,wind:basis.wind,sun:Daylight.direction(for:SIMD2(-12,100)),base:2800,top:8400,elapsed:2)
        let invalid=S.Basis(eye:eye,wind:basis.wind,sun:solar,base:2800,top:Double.infinity,elapsed:2)
        precondition(night==nil && invalid==nil)
        var admitted=0,refusals=0,cacheControls=0,receiptRefusals=0
        for bits in 0..<128 {
            let pass=S.request(strict:bits&1 != 0,hdr:bits&2 != 0,cloudy:bits&4 != 0,
                controlled:bits&8 != 0,shared:bits&16 != 0,dry:bits&32 != 0,
                chart:chart,origin:origin,phase:bits&64 != 0 ? phase:nil,hero:phase.sample.hero,basis:basis)
            precondition(pass==(bits==103))
            if pass {admitted+=1}
        }
        func invalidPhase(_ current:GeoAnchor?,_ offset:SIMD2<Double>,_ p:StrictRenderCloudPhase.CameraPhase?,
                          _ b:S.Basis?,_ hero:SIMD2<Double>) {
            precondition(!S.request(strict:true,hdr:true,cloudy:true,controlled:false,shared:false,dry:true,
                                   chart:current,origin:offset,phase:p,hero:hero,basis:b))
            refusals+=1
        }
        invalidPhase(nil,origin,phase,basis,phase.sample.hero)
        invalidPhase(changed,origin,phase,basis,phase.sample.hero)
        invalidPhase(chart,.zero,phase,basis,phase.sample.hero)
        invalidPhase(chart,origin,phase,moved,phase.sample.hero)
        invalidPhase(chart,origin,phase,basis,phase.sample.hero+SIMD2(0,0.01))
        invalidPhase(chart,origin,phase,nil,phase.sample.hero)

        let ids=(0..<11).map {_ in Identity()}
        let command=ObjectIdentifier(ids[0]),otherCommand=ObjectIdentifier(ids[1])
        let near=ObjectIdentifier(ids[2]),far=ObjectIdentifier(ids[3])
        let nField=ObjectIdentifier(ids[4]),fField=ObjectIdentifier(ids[5])
        let noise=ObjectIdentifier(ids[6]),weather=ObjectIdentifier(ids[7]),wrongWeather=ObjectIdentifier(ids[8])
        func input(_ n:Bool,top:Float=8400,sigma:Float=0.025,source:ObjectIdentifier?=nil)->S.Input {
            .init(field:.init(output:n ? nField:fField,noise:noise,weather:source ?? weather,
                         layers:.init(2800,top,0,0.02),style:.init(88,100,0.28,0),coverage:.init(0.71,0,0,0),
                         placement:.init(37,15,n ? 30000:66000,2400),dimensions:.init(96,24,top-2400+280)),
                  lightOutput:n ? near:far,ray:SIMD4(SIMD3<Float>(solar),0),sigma:sigma)
        }
        let a=input(true),b=input(false)
        var state=S.History()
        precondition(!state.admits(near:a,far:b));cacheControls+=1
        state.near.record(a,fieldWrote:true,lightWrote:true)
        precondition(!state.admits(near:a,far:b));cacheControls+=1
        state.far.record(b,fieldWrote:true,lightWrote:false)
        precondition(!state.admits(near:a,far:b));cacheControls+=1
        state.far.record(b,fieldWrote:false,lightWrote:true)
        precondition(state.admits(near:a,far:b));cacheControls+=1
        precondition(!state.admits(near:b,far:a));cacheControls+=1
        precondition(!state.admits(near:input(true,source:wrongWeather),far:b));cacheControls+=1
        let high=input(true,top:8450),farHigh=input(false,top:8450)
        // A real scheduler may keep a <105 m top change. Its reused cache
        // can't stand in for the requested actual frame.
        precondition(!state.admits(near:high,far:farHigh));cacheControls+=1
        state.near.record(high,fieldWrote:false,lightWrote:true)
        precondition(!state.admits(near:high,far:b));cacheControls+=1
        state.near.record(high,fieldWrote:true,lightWrote:true)
        precondition(!state.admits(near:high,far:farHigh));cacheControls+=1
        state.far.record(farHigh,fieldWrote:true,lightWrote:true)
        precondition(state.admits(near:high,far:farHigh));cacheControls+=1
        let brighter=input(true,top:8450,sigma:0.04)
        precondition(!state.admits(near:brighter,far:farHigh));cacheControls+=1
        state.near.record(brighter,fieldWrote:false,lightWrote:true)
        precondition(state.admits(near:brighter,far:farHigh));cacheControls+=1

        let proof=S.Receipt(command:command,near:near,far:far,basis:basis)
        precondition(proof.matches(command:command,near:near,far:far,basis:basis))
        precondition(!proof.matches(command:otherCommand,near:near,far:far,basis:basis));receiptRefusals+=1
        precondition(!proof.matches(command:command,near:far,far:near,basis:basis));receiptRefusals+=1
        precondition(!proof.matches(command:command,near:near,far:near,basis:basis));receiptRefusals+=1
        precondition(!proof.matches(command:command,near:near,far:far,basis:moved));receiptRefusals+=1
        precondition(!proof.matches(command:command,near:near,far:far,basis:changedTop));receiptRefusals+=1
        FileHandle.standardOutput.write(try JSONEncoder().encode(Result(requestArms:128,admitted:admitted,
            phaseRefusals:refusals,cacheControls:cacheControls,receiptRefusals:receiptRefusals)))
    }
}
