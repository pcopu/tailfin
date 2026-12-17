// The native local layers are single-level image textures; all five taps
// explicitly share level 0. Do not claim an anisotropic production mip chain.
enum TerrainImageTapsMetal {
    /// Independent current/previous photographic levels. Mix each tap before
    /// nonlinear contrast; masks and ordinary L0 color remain elsewhere.
    static let pairedMipSource="""
    #define TAILFIN_LIVE_PAIRED_PHOTO_MIPS 1
    #define LIVE_PHOTO_MIP_ARGS ,texture2d<float> currentPhotoMip [[texture(25)]],texture2d<float> previousPhotoMip [[texture(26)]]
    TerrainImageTaps terrainPairedMipTaps(float2 uv,float size,texture2d<float> now,texture2d<float> previous,float blend) {
        constexpr sampler mipFootprint(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear,max_anisotropy(16));
        const float3 w=float3(.2126f,.7152f,.0722f);
        const float2 dx=dfdx(uv)*.84f,dy=dfdy(uv)*.84f;
        const float2 r=clamp(max(abs(dx),abs(dy))*1.15f,1.2f/size,6.f/size);
        const float2 ox=float2(r.x,0.f),oy=float2(0.f,r.y);
        #define LIVE_PHOTO_TAP(q) mix(previous.sample(mipFootprint,q,gradient2d(dx,dy)).rgb,now.sample(mipFootprint,q,gradient2d(dx,dy)).rgb,blend)
        const float3 c=LIVE_PHOTO_TAP(uv),n=LIVE_PHOTO_TAP(uv-oy),s=LIVE_PHOTO_TAP(uv+oy),e=LIVE_PHOTO_TAP(uv+ox),west=LIVE_PHOTO_TAP(uv-ox);
        #undef LIVE_PHOTO_TAP
        const float luma=dot(c,w),avg=dot((n+s+e+west)*.25f,w);
        return {c,clamp((luma-avg)/(luma+.028f)*.61f,-.16f,.24f),float2(dot(e-west,w),dot(s-n,w))};
    }
    """
    static let pairedMipDisabled="#define LIVE_PHOTO_MIP_ARGS"
    static let fixedMipSlots=[32,33,34]
    static let fixedMipSource="""
    #define TAILFIN_FIXED_PHOTO_MIPS 1
    #define FIXED_PHOTO_MIP_ARGS ,texture2d<float> fixedFarPhoto [[texture(32)]],texture2d<float> fixedMidPhoto [[texture(33)]],texture2d<float> fixedDetailPhoto [[texture(34)]]
    """
    static let fixedMipDisabled="#define FIXED_PHOTO_MIP_ARGS"
    static func admitsFixedSampling(hdr:Bool,sourceClouds:Bool,biome:Bool,far:Int?,mid:Int?,detail:Int?,otherSource:Bool)->Bool {
        hdr && sourceClouds && biome && !otherSource && [far,mid,detail].allSatisfy {$0==129 || $0==257}
    }
    static let source=taps+"\n"+outer
    static let taps="""
    struct TerrainImageTaps {float3 center;float detail;float2 grad;};
    TerrainImageTaps terrainTaps(float2 uv,float size,texture2d<float> now,texture2d<float> previous,float blend) {
        constexpr sampler sampleImage(coord::normalized,address::clamp_to_edge,filter::linear);
        const float3 w=float3(.2126f,.7152f,.0722f);
        const float2 dx=dfdx(uv)*.84f,dy=dfdy(uv)*.84f;
        const float2 r=clamp(max(abs(dx),abs(dy))*1.15f,1.2f/size,6.f/size);
        const float2 ox=float2(r.x,0.f),oy=float2(0.f,r.y);
        #define TERRAIN_TAP(q) mix(previous.sample(sampleImage,q,level(0.f)).rgb,now.sample(sampleImage,q,level(0.f)).rgb,blend)
        const float3 c=TERRAIN_TAP(uv),n=TERRAIN_TAP(uv-oy),s=TERRAIN_TAP(uv+oy),e=TERRAIN_TAP(uv+ox),west=TERRAIN_TAP(uv-ox);
        #undef TERRAIN_TAP
        const float luma=dot(c,w),avg=dot((n+s+e+west)*.25f,w);
        return {c,clamp((luma-avg)/(luma+.028f)*.61f,-.16f,.24f),float2(dot(e-west,w),dot(s-n,w))};
    }
    TerrainImageTaps terrainAtlasTaps(float2 uv,float size,texture2d<float> image) {
        constexpr sampler sampleAtlas(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear,max_anisotropy(16));
        const float3 w=float3(.2126f,.7152f,.0722f);
        const float2 dx=dfdx(uv)*.84f,dy=dfdy(uv)*.84f;
        const float2 r=clamp(max(abs(dx),abs(dy))*1.15f,1.2f/size,6.f/size);
        const float2 ox=float2(r.x,0.f),oy=float2(0.f,r.y);
        #define BASE_TAP(q) image.sample(sampleAtlas,q,gradient2d(dx,dy)).rgb
        const float3 c=BASE_TAP(uv),n=BASE_TAP(uv-oy),s=BASE_TAP(uv+oy),e=BASE_TAP(uv+ox),west=BASE_TAP(uv-ox);
        #undef BASE_TAP
        const float luma=dot(c,w),avg=dot((n+s+e+west)*.25f,w);
        return {c,clamp((luma-avg)/(luma+.028f)*.61f,-.16f,.24f),float2(dot(e-west,w),dot(s-n,w))};
    }
    """
    private static let outer="""
    float3 terrainOuterTint(texture2d<float> image,float2 xz) {
        constexpr sampler regional(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
        const float3 mip8=image.sample(regional,float2(.5f),level(8.f)).rgb;
        const float a=tbFbm(xz*.00008f+float2(4.2,-3.1)),b=tbNoise(xz*.00024f+float2(-7.5,5.8));
        return mix(mip8,tbColor(0x5d6258),.28f)*mix(.84f,1.16f,a*.7f+b*.3f);
    }
    """ 
}
