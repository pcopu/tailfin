enum TerrainPackedDEMMetal {
    static let source="""
    #define TAILFIN_PACKED_DEM 1
    #define PACKED_VT ,texture2d<float> farDEM [[texture(21)]],texture2d<float> midDEM [[texture(22)]],texture2d<float> detailDEM [[texture(23)]]
    #define PACKED_FT PACKED_VT
    """ + "\n" + sampling
    // Separate geometry-only arm. Keep the existing coarse surface at and
    // beyond the observed edge; no extrapolated replacement surface.
    static let alpineVertexOnly="""
    #define TAILFIN_ALPINE_DENSE_VERTEX 1
    #define PACKED_VT ,texture2d<float> farDEM [[texture(21)]],texture2d<float> midDEM [[texture(22)]],texture2d<float> detailDEM [[texture(23)]]
    #define PACKED_FT
    float alpineDenseTap(texture2d<float> tex,float2 uv,float pad) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float n=float(tex.get_width());
        return tex.sample(linear,(clamp(uv,pad,1.f-pad)*(n-1.f)+.5f)/n,level(0)).r;
    }
    float alpineDenseWeight(float2 uv,float radial,float inner,float outer) {
        const float2 q=2.f*abs(uv-.5f);
        return 1.f-smoothstep(inner,outer,mix(max(q.x,q.y),length(q),radial));
    }
    float alpineDenseHeight(float coarse,float2 p,float4 base,float4 mid,float4 detail,
                           texture2d<float> farDEM,texture2d<float> midDEM,texture2d<float> detailDEM) {
        const float2 a=(p-base.xy)*base.z,b=(p-mid.xy)*mid.z,c=(p-detail.xy)*detail.z;
        const float w=alpineDenseWeight(a,.65f,.76f,.96f);
        if(w<=0.f) return coarse;
        float dense=alpineDenseTap(farDEM,a,.0005f);
        const float m=alpineDenseWeight(b,.5f,.72f,.98f),d=alpineDenseWeight(c,.5f,.72f,.98f);
        if(m>0.f) dense=mix(dense,alpineDenseTap(midDEM,b,.0008f),m);
        if(d>0.f) dense=mix(dense,alpineDenseTap(detailDEM,c,.0008f),d);
        return mix(coarse,dense,w);
    }
    """
    static let sampling="""
    float4 packedDEMSample(texture2d<float> tex,float2 uv,float2 pad) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float n=float(tex.get_width());
        return tex.sample(linear,(clamp(uv,pad.x,pad.y)*(n-1.f)+.5f)/n,level(0));
    }
    float packedDEMWeight(float2 uv,float radial,float2 feather) {
        const float2 box=abs(uv-.5f)*2.f;
        return 1.f-smoothstep(feather.x,feather.y,mix(max(box.x,box.y),length(box),radial));
    }
    // The receiver and all occluders use red in the identical admitted mid texture.
    // Probe UVs intentionally clamp at its edge like the original source texture.
    float packedMidTerrainSun(float2 xz,float3 sun,float4 mid,texture2d<float> height) {
        if(mid.z<=0.f || mid.w<2.f || height.get_width()!=1024u || height.get_height()!=1024u) return 1.f;
        const float2 raw=(xz-mid.xy)*mid.z;
        const float weight=packedDEMWeight(raw,.5f,float2(.72f,.98f));
        if(weight<=0.f) return 1.f;
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float2 uv=(raw*1023.f+.5f)/1024.f;
        const float eye=max(height.sample(linear,uv,level(0)).r,0.f)+5.f;
        constexpr float offsets[8]={125.f,260.f,510.f,950.f,1600.f,2600.f,4100.f,6400.f};
        float horizon=-1.f;
        for(uint i=0;i<8;++i) {
            const float d=offsets[i];
            const float elevation=height.sample(linear,uv+(sun.xz*mid.z)*d,level(0)).r;
            horizon=max(horizon,(elevation-eye)/d);
        }
        return mix(1.f,smoothstep(-.055f,.055f,sun.y-horizon),weight*.8f);
    }
    float4 packedTerrain(float2 xz,float4 base,float4 mid,float4 fine,
                         texture2d<float> farDEM,texture2d<float> midDEM,texture2d<float> detailDEM) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float2 a=(xz-base.xy)*base.z,b=(xz-mid.xy)*mid.z,c=(xz-fine.xy)*fine.z;
        const float2 q=2.f*abs(a-.5f);
        const float edge=mix(max(q.x,q.y),length(q),.65f);
        const float inland=smoothstep(-12.f,4.f,min(min(farDEM.sample(linear,float2(.25,.25),level(0)).x,
            farDEM.sample(linear,float2(.75,.25),level(0)).x),min(farDEM.sample(linear,float2(.25,.75),level(0)).x,
            farDEM.sample(linear,float2(.75,.75),level(0)).x)));
        const float shelf=mix(14.f,18.f+tbFbm(xz*.000042f+float2(1.9,-2.7))*135.f,1.f-smoothstep(.94f,1.65f,edge));
        const float outside=mix(-46.f,shelf,inland);
        const float4 far=mix(float4(outside,0,0,smoothstep(-1.f,1.f,outside)),packedDEMSample(farDEM,a,float2(.0005,.9995)),
                        1.f-smoothstep(.76f,.96f,edge));
        const float4 midSample=packedDEMSample(midDEM,b,float2(.0008,.9992)),detailSample=packedDEMSample(detailDEM,c,float2(.0008,.9992));
        return mix(mix(far,midSample,packedDEMWeight(b,.5f,float2(.72,.98))),detailSample,packedDEMWeight(c,.5f,float2(.72,.98)));
    }
    """
    static let fixedNormalSlots=[21,22,23]
    // Same fragment sampling; deliberately no PACKED_DEM vertex define.
    static let fixedNormalSource=sampling+"\n"+"""
    #define TAILFIN_FIXED_MACRO_NORMALS 1
    #define FIXED_NORMAL_ARGS ,texture2d<float> fixedNormalFar [[texture(21)]],texture2d<float> fixedNormalMid [[texture(22)]],texture2d<float> fixedNormalDetail [[texture(23)]]
    """
    static let fixedNormalDisabled="#define FIXED_NORMAL_ARGS"
    static let disabled="""
    #define PACKED_VT
    #define PACKED_FT
    """
}
