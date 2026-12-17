// Pinned source dry Alpine terrain material inputs. Map/ocean classification is separate.
enum AlpineLandMaterialMetal {
    static func admits(hdr:Bool,originalClouds:Bool,sourceScene:Bool,photo:Bool,
                       macroNormals:Bool,cloudShadows:Bool,excluded:Bool)->Bool {
        hdr && originalClouds && sourceScene && photo && macroNormals && cloudShadows && !excluded
    }
    static let disabled="#define ALPINE_MATERIAL_ARGS"
    static let source="""
    #define ALPINE_MATERIAL_ARGS ,constant TerrainBiomeUniform &alpineLandSky [[buffer(13)]],texture2d<float> alpineFarDEM [[texture(21)]],texture2d<float> alpineMidDEM [[texture(22)]],texture2d<float> alpineNearDEM [[texture(23)]]
    float3 alpineOriginalMacroNormal(float4 packed) {
        const float3 n=float3(packed.y,sqrt(max(1.f-packed.y*packed.y-packed.z*packed.z,.02f)),packed.z);
        return normalize(n);
    }
    float4 alpineOriginalLandDEM(float2 site,float4 base,float4 mid,float4 near,texture2d<float> farDEM,texture2d<float> midDEM,texture2d<float> nearDEM) {
        const float2 u0=(site-base.xy)*base.z,u1=(site-mid.xy)*mid.z,u2=(site-near.xy)*near.z;
        const float4 f=packedDEMSample(farDEM,u0,float2(.0005f,.9995f));
        const float4 m=packedDEMSample(midDEM,u1,float2(.0008f,.9992f));
        const float4 d=packedDEMSample(nearDEM,u2,float2(.0008f,.9992f));
        return mix(mix(f,m,packedDEMWeight(u1,.5f,float2(.72f,.98f))*mid.w),
            d,packedDEMWeight(u2,.5f,float2(.72f,.98f))*near.w);
    }
    """
}
