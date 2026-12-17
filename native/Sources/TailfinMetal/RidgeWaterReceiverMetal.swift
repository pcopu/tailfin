// Reuse the stock optics after positively admitting the same known-wet
// interiors in both partitions. This does not install a new classifier.
enum RidgeWaterReceiverMetal {
    struct Evidence:Encodable,Sendable {
        let transform="original-browser"
        let scope="finite-refined-clear-ridge-wet-interiors"
        let sampleGrid=257
        let geometryChanged=false,classificationChanged=false,landChanged=false,aerialChanged=false
        let minimumFullWet=0.9999
    }
    static let shader="""
    #define TAILFIN_RIDGE_CLEAR_WATER 1
    bool ridgeMayReplaceWater(bool sealed, float observedWet, float legacyWeight, float sourceWeight, float height) {
        return sealed && observedWet>=.9999f && observedWet<=1.f &&
            legacyWeight>=.9999f && legacyWeight<=1.f && sourceWeight>=.9999f && sourceWeight<=1.f &&
            isfinite(height) && height<=9.f;
    }
    """
}
