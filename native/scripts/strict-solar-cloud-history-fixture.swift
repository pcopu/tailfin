import Foundation
import TailfinCore

@main struct StrictSolarHistoryFixture {
    final class Identity {}
    struct Summary: Encodable {
        let optionArms,admitted,phaseRefusals,completionRefusals,coexistingReset,successfulConsumptions:Int
        let sampleSequence:[Int]
        let rendered=false
    }
    struct Output: Encodable {let numeric:[Bool];let summary:Summary}
    static func main()throws {
        typealias S=StrictSolarCloudHistory
        let rows=try JSONDecoder().decode([[Double]].self,from:FileHandle.standardInput.readDataToEndOfFile())
        let numeric=rows.map { r in
            precondition(r.count==4)
            var t=S()
            precondition(!t.observe(SIMD2(r[0],r[1])))
            return t.observe(SIMD2(r[2],r[3]))
        }
        let owner=Identity(),other=Identity(),cmd=ObjectIdentifier(owner),badCmd=ObjectIdentifier(other)
        let chart=GeoAnchor(latitude:0,longitude:0)!,wrongChart=GeoAnchor(latitude:0,longitude:0,center:SIMD2(0,8))!
        let origin=SIMD2<Double>(48,-36)
        var cloud=StrictRenderCloudPhase()
        precondition(cloud.install(anchor:chart,installed:chart,local:.zero,origin:origin,wind:.zero,arrival:.geographicOnly))
        let phase=cloud.cameraPhase(chart:chart,origin:origin)!
        let sun=SIMD2<Double>(14,359),next=SIMD2<Double>(14,1)
        func request(_ t:inout S,serial:UInt64=8,bits:Int=11,chartMode:Int=0,badOrigin:Bool=false,
                     missingPhase:Bool=false,wind:SIMD2<Double>?=nil,hero:SIMD2<Double>?=nil,sun:SIMD2<Double>?=nil)->S.Attempt? {
            t.stage(serial:serial,command:cmd,strict:bits&1 != 0,originalClouds:bits&2 != 0,
                controlled:bits&4 != 0,cloudy:bits&8 != 0,
                chart:chartMode==0 ? chart:(chartMode==1 ? nil:wrongChart),
                origin:badOrigin ? .zero:origin,phase:missingPhase ? nil:phase,
                wind:wind ?? phase.sample.wind,hero:hero ?? phase.sample.hero,solar:sun ?? next)
        }
        var t=S()
        precondition(!t.observe(SIMD2(13,353)))
        for entry in [SIMD2(13.5,355),SIMD2(14,357),sun] {
            precondition(!t.observe(entry) && !t.pending)
        }
        precondition(!t.observe(SIMD2(.nan,359)) && !t.observe(SIMD2(14,360)))
        precondition(t.observe(next) && t.pending)
        var admitted=0
        for option in 0..<16 {
            var isolated=t
            let pass=request(&isolated,bits:option) != nil
            precondition(pass==(option==11))
            if pass { admitted+=1 }
        }
        precondition(request(&t,chartMode:1)==nil)
        precondition(request(&t,chartMode:2)==nil)
        precondition(request(&t,badOrigin:true)==nil)
        precondition(request(&t,missingPhase:true)==nil)
        precondition(request(&t,wind:phase.sample.wind+SIMD2(0.5,0))==nil)
        precondition(request(&t,hero:phase.sample.hero+SIMD2(0,0.5))==nil)
        precondition(t.pending)

        let a=request(&t)!
        precondition(request(&t)==nil && t.pending) // busy
        precondition(!t.finish(a,serial:7,command:cmd,gpuCompleted:true,samePhase:true) && t.pending)
        precondition(!t.finish(a,serial:8,command:badCmd,gpuCompleted:true,samePhase:true) && t.pending)
        precondition(!t.finish(a,serial:8,command:cmd,gpuCompleted:false,samePhase:true) && t.pending)
        let b=request(&t,serial:9)!
        precondition(!t.finish(b,serial:9,command:cmd,gpuCompleted:true,samePhase:false) && t.pending)
        let c=request(&t,serial:10)!
        precondition(!t.finish(b,serial:9,command:cmd,gpuCompleted:true,samePhase:true) && t.pending)
        let newer=SIMD2<Double>(15,1)
        precondition(t.observe(newer) && t.pending)
        precondition(t.finish(c,serial:10,command:cmd,gpuCompleted:true,samePhase:true) && t.pending)
        precondition(request(&t)==nil) // old solar input
        let d=request(&t,serial:11,sun:newer)!
        precondition(t.finish(d,serial:11,command:cmd,gpuCompleted:true,samePhase:true) && !t.pending)
        precondition(!t.finish(d,serial:11,command:cmd,gpuCompleted:true,samePhase:true) && !t.pending)
        precondition(request(&t,serial:12,sun:newer)==nil)
        precondition(t.observe(SIMD2(16,1)))
        let e=request(&t,serial:13,sun:SIMD2(16,1))!
        // The host coalesces a geographic/layer reset with this solar reset.
        let strictBaseHistoryReset=true
        var coexistingReset=0
        var history=CloudHistory()
        var sequence=[Int]()
        func draw() -> CloudHistory.Step {history.begin(position:.zero,rotation:SIMD4(0,0,0,1),viewProjection:.identity)}
        sequence.append(draw().sample)
        if strictBaseHistoryReset {history.reset();coexistingReset+=1}
        if !strictBaseHistoryReset {history.reset();coexistingReset+=1}
        let invalid=draw();precondition(!invalid.valid && invalid.wind == .zero);sequence.append(invalid.sample)
        let resumed=draw();precondition(resumed.valid);sequence.append(resumed.sample)
        precondition(t.finish(e,serial:13,command:cmd,gpuCompleted:true,samePhase:true) && !t.pending)
        FileHandle.standardOutput.write(try JSONEncoder().encode(Output(numeric:numeric,
           summary:.init(optionArms:16,admitted:admitted,phaseRefusals:6,completionRefusals:6,
                         coexistingReset:coexistingReset,successfulConsumptions:3,sampleSequence:sequence))))
    }
}
