// Source day/night ground emission on a sealed Alpine scene. No live light provider.
enum AlpineNightMetal {
    static let disabled="#define ALPINE_NIGHT_ARGS"
    static let source="""
    #define TAILFIN_ALPINE_NIGHT_EMISSION 1
    #define ALPINE_NIGHT_ARGS ,constant float4 &alpineNightView [[buffer(9)]],texture2d<float> alpineNightAlpha [[texture(14)]]
    float3 alpineGroundLamps(float2 site,float3 rgb,float2 gradient,float slope,float sunY,float footprint,
                            float4 mapped,float4 network,float radiance) {
        const float dusk=1.f-smoothstep(-.125f,.025f,sunY);
        const float settlement=max(radiance,smoothstep(.007f,.033f,network.g)*.51f);
        const float strength=settlement*dusk*smoothstep(.69f,.95f,slope);
        const float luma=dot(rgb,float3(.2126f,.7152f,.0722f));
        const float hi=max(rgb.x,max(rgb.y,rgb.z)),lo=min(rgb.x,min(rgb.y,rgb.z));
        const float chroma=(hi-lo)/max(hi,.005f);
        const float masonry=smoothstep(.046f,.25f,luma)*(1.f-smoothstep(.24f,.58f,chroma));
        const float boundaries=smoothstep(.018f,.12f,abs(gradient.x)+abs(gradient.y));
        const float developed=masonry*.61f+boundaries*.38f+.012f;
        const float3 warm=float3(1.f,.76f,.52f);
        const float district=nightNoise(site*.00185f);
        const float3 street=mix(float3(1.f,.405f,.092f),warm,smoothstep(.18f,.82f,district));
        const float3 windows=mix(warm,float3(.51f,.75f,1.f),smoothstep(.54f,.82f,nightNoise(site*.009f)));
        const float3 a=street*(nightLamps(site,footprint,40.f,3.2f)*2.45f+.036f);
        const float3 b=windows*(nightLamps(float2(site.x+.57f*site.y,site.y-.57f*site.x),footprint,25.f,1.35f)*2.2f+.024f)*masonry;
        // alpineMapSample already weights lamps; bridge remains the raw blue lane.
        const float road=mapped.g,bridge=mapped.b*mapped.a;
        const float3 lanes=mix(street,float3(1.f,.59f,.27f),bridge*.78f)*road*(road+.38f)*mix(.55f,1.12f,district);
        const float3 local=(b*.78f+a*.14f)*developed+lanes;
        return mix((a+b)*developed,local,mapped.a)*strength;
    }
    """
}
