// The original spectral receiver is an inference from loaded elevation
// and photographs, not permission to paint a missing base or outer skirt.
enum PackedSpectralWaterMetal {
    static let source="""
    #define TAILFIN_DIRECTOR_PACKED_SPECTRAL_WATER 1
    bool packedSpectralSupport(float heldBaseWeight,float2 rawBaseUV) {
        return heldBaseWeight==1.f && all(rawBaseUV>=.0005f) && all(rawBaseUV<=.9995f);
    }
    """
}
