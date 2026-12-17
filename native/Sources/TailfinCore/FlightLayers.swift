// Visibility dependencies ported from Tailfin's MIT flight-layers, atmosphere and cockpit shutter.
public struct FlightLayers: Sendable, Equatable {
    public var aircraft=true,clouds=true,terrain=true,ocean=true,weatherEffects=true
    public init() {}

    public enum Layer:String,CaseIterable,Sendable {
        case aircraft,clouds,terrain,ocean,weatherEffects="weatherFx"
    }
    public struct Edit:Equatable,Sendable {
        public let resetCloudHistory,stopWeatherEffects:Bool
    }
    /// Like the source viewport, only invoke the actual layer callback on
    /// a changed value. Do not use the original menu's stale sibling values.
    public mutating func set(_ layer:Layer,visible:Bool)->Edit? {
        let key:WritableKeyPath<FlightLayers,Bool>
        switch layer {
        case .aircraft:key=\.aircraft
        case .clouds:key=\.clouds
        case .terrain:key=\.terrain
        case .ocean:key=\.ocean
        case .weatherEffects:key=\.weatherEffects
        }
        guard self[keyPath:key] != visible else {return nil}
        self[keyPath:key]=visible
        return Edit(resetCloudHistory:layer == .clouds,stopWeatherEffects:layer == .weatherEffects && !visible)
    }

    public struct Plan: Sendable, Encodable {
        public let aircraft,terrain,clouds,imc,electric,rainColumn,shutter:Bool
        /// Input to the original audio mixer. Its IMC rain floor is independent.
        public let rainInput:Double
    }
    public func plan(weather:Weather,coverage:Double,reduceFlashes:Bool,rain:Double)->Plan {
        let cloudy=clouds && weather != .skyClear && coverage>0.005
        let imc=cloudy && weather == .imcStorm
        let electric=weatherEffects && (weather == .thunderstorm || imc)
        // The shutter uses the raw cloud toggle for IMC and has a separate visual safety gate.
        let shutter=weatherEffects && !reduceFlashes && (weather == .thunderstorm || (clouds && weather == .imcStorm))
        return Plan(aircraft:aircraft,terrain:terrain,clouds:cloudy,imc:imc,electric:electric,
                    rainColumn:cloudy && weatherEffects,shutter:shutter,rainInput:weatherEffects ? rain : 0)
    }
}
