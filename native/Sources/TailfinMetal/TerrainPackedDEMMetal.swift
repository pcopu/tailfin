enum TerrainPackedDEMMetal {
    static let source="""
    #define TAILFIN_PACKED_DEM 1
    #define PACKED_VT ,texture2d<float> farDEM [[texture(21)]],texture2d<float> midDEM [[texture(22)]],texture2d<float> detailDEM [[texture(23)]]
    #define PACKED_FT PACKED_VT
    float4 packedDEMSample(texture2d<float> tex,float2 uv,float2 pad) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float n=float(tex.get_width());
        return tex.sample(linear,(clamp(uv,pad.x,pad.y)*(n-1.f)+.5f)/n,level(0));
    }
    float packedDEMWeight(float2 uv,float radial,float2 feather) {
        const float2 box=abs(uv-.5f)*2.f;
        return 1.f-smoothstep(feather.x,feather.y,mix(max(box.x,box.y),length(box),radial));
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
    static let disabled="""
    #define PACKED_VT
    #define PACKED_FT
    """
}
