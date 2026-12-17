// Stock terrain-imagery sampling within the admitted Alpine photo footprint.
// A photo-only control: no procedural exterior, normals or material changes.
enum AlpinePhotoShader {
    static let disabled="#define ALPINE_PHOTO_ARGS"
    static let slots=[32,33,34]
    static let source="""
    #define TAILFIN_ALPINE_PHOTO 1
    #define ALPINE_PHOTO_ARGS ,texture2d<float> alpineFarPhoto [[texture(32)]],texture2d<float> alpineMidPhoto [[texture(33)]],texture2d<float> alpineNearPhoto [[texture(34)]]
    float alpinePhotoWeight(float2 uv,float radial,float inner,float outer) {
        const float2 q=2.f*abs(uv-.5f);
        return 1.f-smoothstep(inner,outer,mix(max(q.x,q.y),length(q),radial));
    }
    struct AlpinePhotoInputs {float3 sharpened,reference;float2 gradient;float farMask,midMask;};
    AlpinePhotoInputs alpineRawPhoto(float2 site,float distance,float4 base,float4 mid,float4 near,
                                    texture2d<float> farImage,texture2d<float> midImage,texture2d<float> nearImage) {
        const float2 a=(site-base.xy)*base.z,b=(site-mid.xy)*mid.z,c=(site-near.xy)*near.z;
        // All derivative-dependent taps run on the same footprint before selection.
        const TerrainImageTaps f=terrainAtlasTaps(clamp(a,.0005f,.9995f),2048.f,farImage);
        const TerrainImageTaps m=terrainAtlasTaps(clamp(b,.0008f,.9992f),4096.f,midImage);
        const TerrainImageTaps d=terrainAtlasTaps(clamp(c,.0008f,.9992f),4096.f,nearImage);
        const float farMask=alpinePhotoWeight(a,.65f,.76f,.96f);
        const float midMask=alpinePhotoWeight(b,.5f,.72f,.98f)*mid.w;
        const float nearMask=alpinePhotoWeight(c,.5f,.72f,.98f)*near.w;
        const float3 farSharp=f.center*(1.f+f.detail*(1.f-smoothstep(42000.f,115000.f,distance))*.6f);
        const float3 midSharp=m.center*(1.f+m.detail*(1.f-smoothstep(24000.f,78000.f,distance))*.9f);
        const float3 nearSharp=d.center*(1.f+d.detail*(1.f-smoothstep(16000.f,48000.f,distance)));
        const float3 sharpened=mix(mix(farSharp,midSharp,midMask),nearSharp,nearMask);
        float2 gradient=float2(0.f);
        #ifdef TAILFIN_ALPINE_MATERIAL
        const float strength=clamp(max(nearMask,max(midMask,.45f*farMask)),0.f,1.f);
        gradient=clamp(mix(mix(f.grad*.65f*farMask,m.grad*.82f,midMask),d.grad,nearMask)*strength,-.26f,.26f);
        #endif
        return {sharpened,f.center,gradient,farMask,midMask};
    }
    float3 alpineLandPhoto(float3 coarse,float2 site,float distance,float4 base,float4 mid,float4 near,
                           texture2d<float> farImage,texture2d<float> midImage,texture2d<float> nearImage) {
        const AlpinePhotoInputs photo=alpineRawPhoto(site,distance,base,mid,near,farImage,midImage,nearImage);
        const float3 raw=clamp(photo.sharpened*float3(1.07f,1.035f,1.02f),0.f,1.f);
        const float3 stock=mix(raw,float3(dot(raw,float3(.2126f,.7152f,.0722f))),.26f);
        return mix(coarse,stock,photo.farMask);
    }
    """
}
