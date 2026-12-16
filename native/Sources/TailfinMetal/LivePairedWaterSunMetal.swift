// The source terrain shader sends ground-projected cloud sunlight to water,
// not the already curvature-shifted position used to draw the horizon.
enum LivePairedWaterSunMetal {
    static func admits(pairedWater:Bool,cloudReceiver:Bool)->Bool { pairedWater && cloudReceiver }

    static func needsCloudCache(receiver:Bool,terrainVisible:Bool,waterVisible:Bool,waterSun:Bool)->Bool {
        receiver && (terrainVisible || (waterVisible && waterSun))
    }

    static let shader="""
    #define TAILFIN_LIVE_PAIRED_WATER_SUN 1
    bool liveWaterSunReceiver(float wet,float enabled,float active) {
        return wet>.001f && enabled>.5f && active>.5f;
    }
    float3 liveWaterSunPosition(float2 seaXZ,float terrainHeight) {
        return float3(seaXZ.x,max(terrainHeight,0.f),seaXZ.y);
    }
    float liveWaterSunTransmission(float terrain,float clouds) {
        return terrain*clamp(clouds,.24f,1.f);
    }
    """
}
