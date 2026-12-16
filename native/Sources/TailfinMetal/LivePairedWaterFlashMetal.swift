// Original local surface-emission flash, not the existing volumetric bolt pass.
enum LivePairedWaterFlashMetal {
    static func admits(classifiedPair:Bool,storm:Bool)->Bool {classifiedPair && storm}
    static let shader="""
    #define TAILFIN_LIVE_PAIRED_WATER_FLASH 1
    #define LIVE_WATER_FLASH_ARGS ,constant float4 &liveWaterFlash [[buffer(21)]]
    float3 liveWaterFlashTint(float3 world,float fresnel,float4 flash) {
        const float3 delta=world-flash.xyz;
        const float d=flash.w/(1.f+dot(delta,delta)/40000000.f);
        return oceanSRGB(float3(182,214,255)/255.f)*d*(fresnel*.65f+.04f);
    }
    """
    static let disabled="#define LIVE_WATER_FLASH_ARGS\n"
}
