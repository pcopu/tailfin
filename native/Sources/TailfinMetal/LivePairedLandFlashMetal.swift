/// Host binding for the existing original biome lightning term. The arm
/// deliberately excludes the ordinary water, frozen, and legacy paths.
enum LivePairedLandFlashMetal {
    static func admits(admittedLand:Bool,storm:Bool)->Bool {admittedLand && storm}
    static func state(electrical:Bool,reduced:Bool,center:SIMD3<Double>?,intensity:Double)->SIMD4<Float> {
        guard electrical,!reduced,let center,intensity>0 else {return .zero}
        let value=SIMD4(SIMD3<Float>(center),Float(intensity))
        guard value.x.isFinite,value.y.isFinite,value.z.isFinite,value.w.isFinite else {return .zero}
        return value
    }
    static let enabled="""
    #define PAIRED_LAND_FLASH_ARGS ,constant float4 &pairedLandFlash [[buffer(22)]]
    #define PAIRED_LAND_FLASH_VALUE pairedLandFlash
    """
    static let disabled="""
    #define PAIRED_LAND_FLASH_ARGS
    #define PAIRED_LAND_FLASH_VALUE float4(0)
    """
}
