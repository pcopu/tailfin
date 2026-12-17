import Foundation
import TailfinCore

/// Original moving cloud top on the strict renderer's phase clock only.
struct StrictRenderCloudColumn {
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

    func override(for weather:Weather)->WeatherStyle? {
        guard previous==weather,let style,style.cloudTop != weather.style.cloudTop else {return nil}
        return style
    }
}
