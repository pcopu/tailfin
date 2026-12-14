// Exact wing spill coordinates/timing from the MIT Tailfin fleet and atmosphere.
import Foundation

public struct WingLighting:Encodable,Sendable {
    public let enabled:Bool,pulse:Double,port,starboard:SIMD3<Double>
    public static let off=Self(enabled:false,pulse:0,port:.zero,starboard:.zero)
    public static func sample(aircraft:FlightAirframe?,position:SIMD3<Double>,
                              right:SIMD3<Double>,up:SIMD3<Double>,forward:SIMD3<Double>,elapsed:Double)->Self {
        guard let aircraft else {return .off}
        let offsets:SIMD3<Double>=aircraft == .light ? SIMD3(5.84,0.15,0) : SIMD3(30.405,3.12,6.994)
        let center=position+up*offsets.y-forward*offsets.z
        let phase=((elapsed.truncatingRemainder(dividingBy:1.35)+1.35).truncatingRemainder(dividingBy:1.35))
        let pulse=phase<0.045 ? 1 : phase<0.09 ? exp(-(phase-0.045)/0.015) : 0
        return Self(enabled:true,pulse:pulse,port:center-right*offsets.x,starboard:center+right*offsets.x)
    }
}
