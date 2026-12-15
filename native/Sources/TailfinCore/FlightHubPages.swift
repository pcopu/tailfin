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

    /// The bracket shortcuts wrap across *present* tabs, not all seven nominal pages.
    public static func adjacentIndex(current: Int, count: Int, forward: Bool) -> Int? {
        guard (1...allCases.count).contains(count), (0..<count).contains(current) else {return nil}
        return (current + count + (forward ? 1 : -1)) % count
    }
}
