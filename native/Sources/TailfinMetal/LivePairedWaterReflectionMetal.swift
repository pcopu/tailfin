// Keep the original reflection term in the normal paired terrain material.
// It is not an alternate land PSO and never treats unobserved water as mapped.
enum LivePairedWaterReflectionMetal {
    static func admits(hdr:Bool,sourceClouds:Bool,classifiedPair:Bool,localWater:Bool,otherMaterial:Bool)->Bool {
        hdr && sourceClouds && classifiedPair && localWater && !otherMaterial
    }
    static let shader="""
    #define TAILFIN_LIVE_PAIRED_WATER_REFLECTION 1
    bool livePairedReflectionReceiver(float wet,float measuredWet,float cacheBound,float waterEnabled) {
        return wet>.001f && measuredWet>.001f && cacheBound>.5f && waterEnabled>.5f;
    }
    #define LIVE_PAIRED_REFLECTION_ARGS ,constant WaterCloudUniforms &liveWaterCloud [[buffer(3)]],texture3d<float> liveNearField [[texture(7)]],texture3d<float> liveFarField [[texture(8)]],texture3d<float> liveNearLight [[texture(9)]],texture3d<float> liveFarLight [[texture(10)]]
    """
    static let disabled="#define LIVE_PAIRED_REFLECTION_ARGS\n"
}
