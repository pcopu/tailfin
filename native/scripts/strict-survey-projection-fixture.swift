import Foundation
import TailfinCore

@main struct StrictSurveyProjectionFixture {
    static func main()throws {
        var choices=0,admitted=0,dualCases=0,maxError=0.0
        let lens=SIMD2<Double>(1.23,1.97)
        for strict in [false,true] {for survey in [false,true] {for writers in [false,true] {
            let selection=StrictSurveyProjection.select(strictInteractive:strict,survey:survey,sharedWriters:writers)
            let expected=strict && survey && writers
            precondition(selection.source==expected && selection.near==(expected ? 55:0.08))
            precondition(selection.eyeWord==(expected ? 55:0))
            precondition(StrictSurveyProjection.admitsStoredDepth(near:selection.near,selection:selection))
            precondition(!StrictSurveyProjection.admitsStoredDepth(near:expected ? 0.08:55,selection:selection))
            precondition(!StrictSurveyProjection.admitsStoredDepth(near:.nan,selection:selection))
            if expected {admitted+=1}
            let camera=NativeCloudCamera(eye:SIMD3(0,0,0),right:SIMD3(1,0,0),up:SIMD3(0,1,0),
                forward:SIMD3(0,0,-1),lens:lens,near:selection.near)
            for nx in [-1.0,-0.50,0.0,0.80,1.0] {for ny in [-1.0,-0.34,0.0,0.61,1.0] {
                for z in [0.079,0.08,3.2,54.999999,55.0,55.000001,65,100,1200,115000,360001] {
                    let q=SIMD4(nx*z/lens.x,ny*z/lens.y,-z,1)
                    let clip=camera.viewProjection.map(q)
                    precondition(clip.w==z && clip.z==selection.near)
                    let clipped=clip.z>clip.w
                    precondition(clipped==(z<selection.near))
                    let recovered=camera.inverseProjection.map(SIMD4(clip.x/clip.w,clip.y/clip.w,clip.z/clip.w,1))
                    let actual=SIMD3(recovered.x,recovered.y,recovered.z)/recovered.w
                    for component in 0...2 {maxError=max(maxError,abs(actual[component]-q[component]))}
                    precondition(abs(actual.z-q.z)<1e-9)
                    if z>360000 {precondition(!clipped)} // This was not a far-plane change.
                    dualCases+=1
                }
            }}
            choices+=1
        }}}
        precondition(choices==8 && admitted==1 && dualCases==2200 && maxError<1e-9)
        let report:[String:Any]=["scopeCases":choices,"admitted":admitted,"transformRows":dualCases,
            "maxMetres":maxError,"farUnchanged":true,"rendered":false]
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject:report))
    }
}
