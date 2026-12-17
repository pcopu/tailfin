// Scoped foreground distance for the strict HDR raw marcher. The scene's
// stored depth, depth conversion, resolve and output passes are not changed.
enum StrictRawSceneDepth {
    static let textureSlot=11
    static let source="""
    float tailfinStrictRawSceneDepth(float baseline,float reversedDepth,float2 uv,float4x4 inverseProjection) {
        // Keep the pre-existing clipping convention, including clear depth,
        // the 115 km sentinel and any capped or otherwise invalid sample.
        if(!isfinite(baseline)||baseline<=0.f||baseline>=115000.f
            ||!isfinite(reversedDepth)||reversedDepth<=0.f||reversedDepth>1.f) return baseline;
        const float4 homogeneous=inverseProjection*float4(uv.x*2.f-1.f,1.f-uv.y*2.f,reversedDepth,1.f);
        if(!isfinite(homogeneous.w)||homogeneous.w<=0.f) return baseline;
        const float hit=length(homogeneous.xyz/homogeneous.w);
        return isfinite(hit)&&hit>0.f&&hit<115000.f ? hit:baseline;
    }
    """
}
