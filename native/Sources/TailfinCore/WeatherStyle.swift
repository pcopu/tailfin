// Native weather inputs from Felix Yang's MIT-licensed Tailfin weather.presets.ts.
import Foundation

public struct WeatherStyle: Sendable {
    public let cloudBase, cloudTop, coverageBias, coverageScale, densityMultiplier: Double
    public let extinctionSigma, overcastMix, stormDarkening, sunVisibility, cirrusStrength: Double
    public let aerialExtinction, rainIntensity, rainWetness: Double
    public let windX, windZ, heroClearance, sunIntensityScale, hemiIntensityScale, imcCoreStrength: Double

    fileprivate init(_ x: [Double]) {
        precondition(x.count == 19)
        (cloudBase,cloudTop,coverageBias,coverageScale,densityMultiplier) = (x[0],x[1],x[2],x[3],x[4])
        (extinctionSigma,overcastMix,stormDarkening,sunVisibility,cirrusStrength) = (x[5],x[6],x[7],x[8],x[9])
        (aerialExtinction,rainIntensity,rainWetness,windX,windZ) = (x[10],x[11],x[12],x[13],x[14])
        (heroClearance,sunIntensityScale,hemiIntensityScale,imcCoreStrength) = (x[15],x[16],x[17],x[18])
    }
    public func withCloudTop(_ top:Double)->Self {
        .init([cloudBase,top,coverageBias,coverageScale,densityMultiplier,extinctionSigma,overcastMix,
               stormDarkening,sunVisibility,cirrusStrength,aerialExtinction,rainIntensity,rainWetness,
               windX,windZ,heroClearance,sunIntensityScale,hemiIntensityScale,imcCoreStrength])
    }
}

/// The pinned original snaps all optical style fields on a preset change,
/// then animates the only moving target: Golden Cumulus at high coverage.
public struct LiveCloudTurrets: Sendable {
    private var preset:Weather?,top=0.0
    public init() {}
    public mutating func advance(weather:Weather,rawCoverage:Double,seconds:Double)->WeatherStyle {
        let base=weather.style
        if preset != weather {preset=weather;top=base.cloudTop}
        let amount=rawCoverage.isFinite ? max(0,min(1,(rawCoverage-0.72)/(0.95-0.72))):0
        let t=seconds.isFinite ? max(0,min(0.1,seconds)):0
        let lift=weather == .goldenCumulus ? amount*amount*(3-2*amount)*3000:0
        top+=(base.cloudTop+lift-top)*(1-exp(-3.4*t))
        return base.withCloudTop(top)
    }
}

extension Weather {
    public var style: WeatherStyle {
        switch self {
        case .skyClear: .init([3200,6800,-1,0,0,1.2,0,0,1,0,0.0000049,0,0,10,-6,1,1.06,1,0])
        case .goldenCumulus: .init([2800,8400,0.24,0.92,0.0235,1.22,0.02,0,1,0.28,0.0000105,0,0,20,-14,0.62,1.08,0.96,0])
        case .clearAlpine: .init([3200,6800,-0.02,0.6,0.0186,1.16,0,0,1,0.18,0.0000068,0,0,14,-9,0.7,1.12,1.02,0])
        case .overcastRain: .init([3320,7150,0.64,0.94,0.021,1.2,0.88,0.22,0.5,0.08,0.000016,0.74,0.88,30,-20,0,0.56,0.94,0])
        case .thunderstorm: .init([2500,15800,0.12,0.84,0.023,1.36,0.1,0.58,0.94,0.22,0.00001,0.92,1,42,-28,0.68,0.9,0.88,0])
        case .imcStorm: .init([1400,18500,0.76,0.98,0.022,1.58,0.98,0.9,0.04,0,0.000055,1,1,52,-34,0,0.14,0.36,1])
        }
    }
}

public enum Daylight: String, CaseIterable, Sendable {
    case dawn, midday, sunset, dusk, night
    public var anglesDegrees: SIMD2<Double> {
        switch self {
        case .dawn: SIMD2(6,95)
        case .midday: SIMD2(52,180)
        case .sunset: SIMD2(3,263)
        case .dusk: SIMD2(-3,268)
        case .night: SIMD2(-12,278)
        }
    }
    public var direction: SIMD3<Double> {
        Self.direction(for:anglesDegrees)
    }
    public static func direction(for degrees:SIMD2<Double>)->SIMD3<Double> {
        let a = degrees * (.pi / 180)
        return SIMD3(sin(a.y)*cos(a.x),sin(a.x),-cos(a.y)*cos(a.x))
    }
}
