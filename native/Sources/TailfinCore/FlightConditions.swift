// Tailfin's Conditions and M/T shortcuts edit the live (possibly held) scene.
// Source: Felix Yang's MIT-licensed src/app/scene-director.ts and FlightOptions.tsx.
import Foundation

public struct FlightConditions: Sendable {
    public enum Action: Sendable {
        case weather(Weather), preset(Daylight), elevation(Double), direction(Double)
        case coverage(Double), automaticallyOnArrival(Bool), nextWeather, nextTime
    }
    public enum Effect: Sendable {case settleWeather, sun, coverage, arrivalOnly}
    public static let weatherOrder:[Weather]=[.skyClear,.goldenCumulus,.clearAlpine,.overcastRain,.thunderstorm,.imcStorm]
    public private(set) var weather:Weather
    public private(set) var sun:SIMD2<Double>
    public private(set) var coverage:Double
    public private(set) var automatic:Bool

    public init(weather:Weather,sun:SIMD2<Double>,coverage:Double,automatic:Bool) {
        self.weather=weather;self.sun=sun;self.coverage=coverage;self.automatic=automatic
    }
    public var selectedPreset:Daylight? {Daylight.allCases.first {$0.anglesDegrees==sun}}
    public var canSetCoverage:Bool {weather != .skyClear}

    public mutating func apply(_ action:Action)->Effect? {
        switch action {
        case .weather(let chosen): weather=chosen;automatic=false;return .settleWeather
        case .nextWeather:
            let index=Self.weatherOrder.firstIndex(of:weather) ?? -1
            return apply(.weather(Self.weatherOrder[(index+1)%Self.weatherOrder.count]))
        case .preset(let chosen): sun=chosen.anglesDegrees;automatic=false;return .sun
        case .nextTime:
            let presets=Daylight.allCases
            var best=0,error=Double.infinity
            for (i,preset) in presets.enumerated() {
                let value=preset.anglesDegrees
                let candidate=abs(sun.x-value.x)*3+abs(sun.y-value.y)*0.2
                if candidate<error {best=i;error=candidate}
            }
            return apply(.preset(presets[(best+1)%presets.count]))
        case .elevation(let value):
            guard value.isFinite else {return nil}
            sun.x=((max(-12,min(65,value))+12)*2).rounded()/2-12
            automatic=false;return .sun
        case .direction(let value):
            guard value.isFinite else {return nil}
            sun.y=max(0,min(359,value)).rounded()
            automatic=false;return .sun
        case .coverage(let value):
            guard canSetCoverage,value.isFinite else {return nil}
            coverage=(max(0.05,min(0.95,value))*100).rounded()/100
            automatic=false;return .coverage
        case .automaticallyOnArrival(let enabled): automatic=enabled;return .arrivalOnly
        }
    }
}
