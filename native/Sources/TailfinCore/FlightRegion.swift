// Geographic anchors and spawn poses from Felix Yang's MIT Tailfin region catalog.
public enum FlightRegion: String, CaseIterable, Sendable {
    case swissAlps = "swiss-alps"
    case norwegianFjords = "norwegian-fjords"
    case sanFranciscoBay = "sf-bay"

    public var label: String {
        switch self { case .swissAlps: "Swiss Alps"; case .norwegianFjords: "Norway Fjords"; case .sanFranciscoBay: "SF Bay" }
    }
    public var icao: String {
        switch self { case .swissAlps: "LSZS"; case .norwegianFjords: "ENAL"; case .sanFranciscoBay: "KSFO" }
    }

    public var reference: SIMD2<Double> {
        switch self {
        case .swissAlps: SIMD2(46.58,7.98)
        case .norwegianFjords: SIMD2(62.12,7.05)
        case .sanFranciscoBay: SIMD2(37.82,-122.46)
        }
    }
    public var origin: SIMD2<Double> {
        switch self {
        case .swissAlps: SIMD2(0,-12000)
        case .norwegianFjords: SIMD2(-36000,-12000)
        case .sanFranciscoBay: SIMD2(12000,36000)
        }
    }
    public var localMeshCenter: SIMD2<Double> {
        self == .swissAlps ? SIMD2(0,4000) : origin
    }
    public var spawn: SIMD2<Double> {
        switch self {
        case .swissAlps: SIMD2(4200,1800)
        case .norwegianFjords: SIMD2(-29500,-5500)
        case .sanFranciscoBay: SIMD2(2500,45500)
        }
    }
    public var yaw: Double {
        switch self { case .swissAlps: 0.34; case .norwegianFjords: 0.72; case .sanFranciscoBay: -0.76 }
    }
    public var route: [ScenicRoute.Waypoint] { self == .swissAlps ? ScenicRoute.alpine : [] }
}
