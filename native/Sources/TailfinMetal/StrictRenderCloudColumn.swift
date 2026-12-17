import Foundation
import TailfinCore

/// Original moving cloud top on the strict renderer's phase clock only.
struct StrictRenderCloudColumn:Sendable {
    struct Cue {
        let weather:Weather
        let coverage:Double
        func matches(_ wind:SIMD2<Double>)->Bool {
            let preset=weather.style
            return (0.05...0.95).contains(coverage) && wind==SIMD2(preset.windX,preset.windZ)
        }
    }

    private var filter=LiveCloudTurrets()
    private var previous:Weather?
    private var unknown=false
    private var style:WeatherStyle?

    mutating func advance(_ cue:Cue?,seconds:Double,wind:SIMD2<Double>) {
        guard let cue,cue.matches(wind),seconds.isFinite else {
            previous=cue?.weather;style=nil;unknown=true
            return
        }
        if unknown {
            // An unobserved Golden column is position-independent but still
            // history-dependent. A positively different preset resets every
            // style coefficient. All non-Golden target tops are constant.
            if cue.weather == .goldenCumulus && (previous==nil || previous==cue.weather) {return}
            filter=LiveCloudTurrets();unknown=false
        }
        style=filter.advance(weather:cue.weather,rawCoverage:cue.coverage,seconds:seconds)
        previous=cue.weather
    }

    var knownPreset:Weather? {unknown || style==nil ? nil:previous}

    func knownTop(for weather:Weather)->Double? {
        guard !unknown,previous==weather,let style,style.cloudTop.isFinite else {return nil}
        return style.cloudTop
    }

    func override(for weather:Weather)->WeatherStyle? {
        guard previous==weather,let style,style.cloudTop != weather.style.cloudTop else {return nil}
        return style
    }

    /// Bound actual optical style, not a guessed top or an arbitrary override.
    /// Only the Golden column top can differ from its stock preset.
    static func encodedGoldenTop(_ s:WeatherStyle)->Double? {
        let p=Weather.goldenCumulus.style
        guard (p.cloudTop...p.cloudTop+3000).contains(s.cloudTop),
              (s.cloudBase,s.coverageBias,s.coverageScale,s.densityMultiplier,s.extinctionSigma) ==
                (p.cloudBase,p.coverageBias,p.coverageScale,p.densityMultiplier,p.extinctionSigma),
              (s.overcastMix,s.stormDarkening,s.sunVisibility,s.cirrusStrength,s.aerialExtinction) ==
                (p.overcastMix,p.stormDarkening,p.sunVisibility,p.cirrusStrength,p.aerialExtinction),
              (s.rainIntensity,s.rainWetness,s.windX,s.windZ,s.heroClearance) ==
                (p.rainIntensity,p.rainWetness,p.windX,p.windZ,p.heroClearance),
              (s.sunIntensityScale,s.hemiIntensityScale,s.imcCoreStrength) ==
                (p.sunIntensityScale,p.hemiIntensityScale,p.imcCoreStrength)
        else {return nil}
        return s.cloudTop
    }
}
