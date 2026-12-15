// Session-only page selection, matching Tailfin's Flight Hub tab order.
public enum FlightHubPage: String, CaseIterable, Sendable {
    case atlas, hangar, flight, conditions, audio, graphics, album

    public static func available(atlas: Bool, hangar: Bool, audio: Bool, album: Bool) -> [Self] {
        allCases.filter {
            switch $0 {
            case .atlas: atlas
            case .hangar: hangar
            case .audio: audio
            case .album: album
            default: true
            }
        }
    }

    public static func opening(previous: Self, available: [Self]) -> Self {
        available.contains(previous) ? previous : available.first ?? .flight
    }
}
