// Pinned Tailfin atmosphere geographic reset + the clamped settleWeather update.
// This offsets only cloud-space sampling; it is not a terrain-origin shift.
import Foundation

public struct CloudLaunchPhase:Codable,Sendable,Equatable {
    public let geographic,hero,wind:SIMD2<Double>
    public let settleSteps:Int
    public let requestedStep,timePerStep,weatherTextureSpan:Double

    public static func originalFlyby(latitude:Double,longitude:Double,aircraft:SIMD2<Double>,
                                    windMetresPerSecond:SIMD2<Double>)->Self? {
        guard (-90...90).contains(latitude),(-180...180).contains(longitude),
              aircraft.x.isFinite,aircraft.y.isFinite,
              windMetresPerSecond.x.isFinite,windMetresPerSecond.y.isFinite else {return nil}
        let degrees=Double.pi/180,metres=40_075_016.685_578_49/360
        let latitude=min(85,max(-85,latitude))
        let lon=(((longitude+180).truncatingRemainder(dividingBy:360)+360).truncatingRemainder(dividingBy:360))-180
        let texture=64_000.0,span=4*texture
        let geographic=SIMD2(((lon-7.98)*metres*cos(latitude*degrees)).truncatingRemainder(dividingBy:span),
                             ((46.58-latitude)*metres).truncatingRemainder(dividingBy:span))
        // The recorder requests 0.45 s, but atmosphere.update clamps every
        // call to 0.1 s. These steps do not advance the flight or video clock.
        let count=6,requested=0.45,step=min(0.1,max(0,requested))
        var offset=geographic*(1/texture)
        for _ in 0..<count {offset+=(windMetresPerSecond*step)*(1/texture)}
        return Self(geographic:geographic,hero:geographic+aircraft,wind:offset*texture,
                    settleSteps:count,requestedStep:requested,timePerStep:step,weatherTextureSpan:texture)
    }
}
