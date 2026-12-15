/// Original arrival conditions are session state, not a terrain-source setting.
public struct AtlasWeatherPolicy: Equatable, Sendable {
    public enum Arrival: Sendable { case atlasDestination, savedView }
    public private(set) var automatic = true
    public init() {}
    public mutating func chooseAutomatically(_ enabled: Bool) {automatic=enabled}
    public mutating func editConditions() {automatic=false}
    /// Saved Flybys explicitly restore their weather, light and coverage.
    public mutating func arrive(_ kind: Arrival) -> Bool {
        switch kind {
        case .atlasDestination: return automatic
        case .savedView: automatic=false;return true
        }
    }
}
