// Rendering choices at the flight/atmosphere boundary from MIT Tailfin.
import Foundation

public struct FlightAtmosphere:Sendable {
    public let enabled:Bool
    public let exposure,coverage,heroClearance,sunVisibility,skyCover,imc,nearStart,rain,density,sigma,horizonDip:Double
    public let palette:SkyLighting

    public init(weather:Weather,cloudsVisible:Bool,weatherEffects:Bool,cockpit:Bool,rawCoverage:Double,
                altitude:Double,sunElevation:Double,styleOverride:WeatherStyle?=nil) {
        let s=styleOverride ?? weather.style, h=max(0,altitude)
        var layers=FlightLayers()
        layers.clouds=cloudsVisible;layers.weatherEffects=weatherEffects
        let plan=layers.plan(weather:weather,coverage:rawCoverage,reduceFlashes:false,rain:s.rainIntensity)
        enabled=plan.clouds
        density=enabled ? s.densityMultiplier : 0
        sigma=s.extinctionSigma
        nearStart=cockpit ? 3.4 : 14.8
        coverage=enabled ? min(0.98,max(0.06,rawCoverage*s.coverageScale+s.coverageBias)) : 0
        heroClearance=s.heroClearance*(1-Self.smooth(0.62,0.89,rawCoverage))
        exposure=Self.smooth(s.cloudTop-1800,s.cloudTop+300,h)
        let occlusion=1-0.95*exposure
        skyCover=s.overcastMix*occlusion
        sunVisibility=s.sunVisibility+(1-s.sunVisibility)*exposure
        imc=enabled ? s.imcCoreStrength : 0
        rain=plan.rainColumn ? s.rainIntensity : 0
        horizonDip=sqrt(2*h/6371000)
        palette=SkyLighting(elevation:sunElevation,altitude:h,overcast:skyCover,storm:s.stormDarkening*occlusion,
                            sunScale:s.sunIntensityScale+(1.03-s.sunIntensityScale)*exposure,
                            hemiScale:s.hemiIntensityScale+(1-s.hemiIntensityScale)*exposure)
    }
    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {
        let t=min(1,max(0,(x-a)/(b-a)));return t*t*(3-2*t)
    }
}
