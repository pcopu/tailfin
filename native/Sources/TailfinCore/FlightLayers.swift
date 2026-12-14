// Visibility dependencies ported from Tailfin's MIT flight-layers, atmosphere and cockpit shutter.
public struct FlightLayers: Sendable, Equatable {
    public var aircraft=true,clouds=true,terrain=true,ocean=true,weatherEffects=true
    public init() {}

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
