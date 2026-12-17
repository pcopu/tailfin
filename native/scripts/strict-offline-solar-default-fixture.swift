import Foundation
import TailfinCore

@main struct StrictOfflineSolarDefaultFixture {
    static func main()throws {
        let original=SIMD2<Double>(12,318)
        let choices:[SIMD2<Double>?]=[nil,SIMD2(0,0),SIMD2(52,180),SIMD2(-12,278)]
        var rows=0,eligible=0,kept=0,resets=0
        for strict in [false,true] {for atlas in [false,true] {for alpine in [false,true] {
            for selected in choices {
                let prepared=atlas || alpine
                let seed=StrictOfflineSolarDefaults.missingSun(strict:strict,prepared:prepared,current:selected)
                let expected=strict && !prepared && selected==nil
                precondition(seed==(expected ? original:nil))
                if expected {eligible+=1}
                if let selected {precondition((seed ?? selected)==selected);kept+=1}
                if !prepared {
                    // Reset clears the prior local override; restoration of an
                    // actual prepared frame is tested separately and untouched.
                    let onReset=StrictOfflineSolarDefaults.missingSun(strict:strict,prepared:false,current:nil)
                    precondition((onReset ?? Daylight.midday.anglesDegrees)==(strict ? original:SIMD2(52,180)))
                    resets+=1
                }
                rows+=1
            }
        }}}
        let sun=Daylight.direction(for:original),midday=Daylight.midday.direction
        let maxError=abs(sun.y-sin(Double.pi/15))
        precondition(maxError<1e-15 && abs(midday.y-sin(52*Double.pi/180))<1e-15)
        let report:[String:Any]=["states":rows,"sourceDefault":eligible,"preservedSelections":kept,"resetControls":resets,
            "sourceDirectUp":sun.y,"legacyDirectUp":midday.y,"maxSourceYAxisError":maxError,"rendered":false]
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject:report))
    }
}
