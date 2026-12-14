// Ported from Felix Yang's MIT-licensed src/simulation/flight-atmosphere.ts.
import Foundation

public struct FlightInstruments: Sendable {
    public let tasKnots, indicatedKnots, altitudeFeet, heightFeet, verticalFeetPerMinute: Double
    public let headingDegrees, pitchDegrees, rollDegrees, angleOfAttackDegrees: Double
    public let rpm, throttle, load, flaps, airTemperatureCelsius: Double
    public let stallWarning: Bool
    public let barometerInHg = 29.92

    public init(positionY: Double, groundY: Double, speedMPS: Double, climbMPS: Double,
                yaw: Double, pitch: Double, roll: Double, throttle: Double, rpm: Double,
                baseLoad: Double, load: Double, flaps: Double) {
        let atmosphere = Altitude.isa(altitude:positionY)
        tasKnots=speedMPS*1.94384449
        indicatedKnots=tasKnots*sqrt(atmosphere.sigma)
        let speedRatio=min(2.2,max(0.72,120/max(70,indicatedKnots)))
        angleOfAttackDegrees=min(11.5,max(0.5,1.8*speedRatio*baseLoad-flaps*1.4))
        let feet=1/0.3048, degrees=180/Double.pi
        altitudeFeet=positionY*feet
        heightFeet=max(0,(positionY-groundY)*feet)
        verticalFeetPerMinute=climbMPS*196.850394
        let heading=(-yaw*degrees).truncatingRemainder(dividingBy:360)
        headingDegrees=heading<0 ? heading+360 : heading
        pitchDegrees=pitch*degrees
        rollDegrees=roll*degrees
        (self.throttle,self.rpm,self.load,self.flaps) = (throttle,rpm,load,flaps)
        stallWarning=indicatedKnots < 64 - flaps*8
        airTemperatureCelsius=atmosphere.oatC
    }
}

public enum TerrainLookahead {
    public static func peak(at point: SIMD2<Double>, yaw: Double,
                            elevation: (SIMD2<Double>) -> Double,
                            regionalMax: ((SIMD2<Double>,Double) -> Double?)? = nil) -> Double {
        let forward=SIMD2(-sin(yaw),-cos(yaw)), right=SIMD2(cos(yaw),-sin(yaw))
        var peak=max(0,elevation(point),elevation(point+forward*600),elevation(point+forward*1600),
                     elevation(point+forward*900-right*300),elevation(point+forward*900+right*300),
                     elevation(point-right*1200),elevation(point+right*1200))
        if let value=regionalMax?(point,2500),value.isFinite { peak=max(peak,value) }
        return peak
    }
}
