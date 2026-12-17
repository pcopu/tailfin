/// The original Survey near clip on a single admitted strict renderer
/// family. The native reverse projection and original finite-far gap remain.
enum StrictSurveyProjection {
    struct Selection:Equatable,Sendable {
        let source:Bool
        var near:Double {source ? 55:0.08}
        var eyeWord:Float {source ? 55:0}
    }

    static func select(strictInteractive:Bool,survey:Bool,sharedWriters:Bool)->Selection {
        .init(source:strictInteractive && survey && sharedWriters)
    }

    static func admitsStoredDepth(near:Double,selection:Selection)->Bool {
        near==selection.near
    }

    // Same source for opaque terrain, aircraft/decal and indexed vectors.
    // Disabled shader prototypes preprocess to the established literal.
    static let shader="""
    #ifdef TAILFIN_STRICT_SURVEY_NEAR
    #define TAILFIN_VIEW_NEAR(eye,baseline) ((eye).w==55.0f ? 55.0f : (baseline))
    #else
    #define TAILFIN_VIEW_NEAR(eye,baseline) baseline
    #endif
    """
}
