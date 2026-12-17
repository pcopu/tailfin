// Source day/night ground emission on a sealed Alpine scene. No live light provider.
enum AlpineNightMetal {
    static func admitsGroundAtlas(requested:Bool,source:Bool,mosaic:Bool,mapShelf:Bool,shore:Bool,
                                 isolated:Bool,waterInference:Bool=false)->Bool {
        guard !shore || (mosaic && (mapShelf || (requested && waterInference))) else {return false}
        guard mosaic || requested else {return true}
        return source && isolated && mosaic && (mapShelf || requested)
    }
    static func activeGroundAtlas(requested:Bool,solar:Double,land:Bool,shore:Bool,mapReady:Bool)->Bool {
        AlpineNightLights.active(solar,landVisible:land || shore,mapValid:mapReady) ||
            (requested && AlpineNightLights.active(solar,landVisible:land,mapValid:true))
    }
    static func supportsGroundAtlas(pair:Bool,apron:Bool,land:Bool,far:Float,mid:Float,
                                    farUV:SIMD2<Float>,midUV:SIMD2<Float>)->Bool {
        pair && !apron && land && far==1 && mid==1 &&
            (0.0005...0.9995).contains(farUV.x) && (0.0005...0.9995).contains(farUV.y) &&
            (0.0008...0.9992).contains(midUV.x) && (0.0008...0.9992).contains(midUV.y)
    }

    static func shoreReceiver(requested:Bool,mosaic:Bool,wet:Bool,mid:Double,sun:Double)->Bool {
        requested && mosaic && wet && mid.isFinite && mid>0.001 && sun.isFinite && (-1..<0.025).contains(sun)
    }
    static let shore="""
    #define TAILFIN_ALPINE_NIGHT_SHORE 1
    #ifdef TAILFIN_ALPINE_MAPPED_WATER
    #define ALPINE_SHORE_VECTOR_DECL ,constant AlpineMapPlacement &map,texture2d_array<float> masks
    #define ALPINE_SHORE_VECTOR_ARGS ,alpineMap,alpineMasks
    #else
    #define ALPINE_SHORE_VECTOR_DECL
    #define ALPINE_SHORE_VECTOR_ARGS
    #endif
    // Source shore-light reflection only inside all held photo/alpha support.
    float3 alpineNightWater(float2 site,float3 view,float sunY,float2 uvMid,float midScale,float midWeight,
                           constant float4 &night,texture2d<float> alpha,texture2d<float> mid ALPINE_SHORE_VECTOR_DECL) {
        if(sunY>=.025f || midWeight<=.001f || night.w<.5f) return float3(0);
        constexpr sampler nearTap(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
        constexpr float heights[]={20.f,58.f,158.f,345.f},weights[]={.43f,.32f,.18f,.07f};
        const float slope=max(view.y,.075f);
        float coast=0.f;
        for(uint i=0;i<4;++i) {
            const float2 delta=view.xz*(-heights[i])/slope;
            const float2 at=uvMid+delta*midScale,uv=(site+delta)*night.z+night.xy;
            if(any(at<0.f) || any(at>1.f) || any(uv<0.f) || any(uv>1.f)) continue;
            const float3 shore=mid.sample(nearTap,at,level(.5f)).rgb;
            const float dry=smoothstep(.032f,.14f,shore.r)*(1.f-smoothstep(.02f,.11f,shore.g-shore.r));
            const float lamp=alpha.sample(nearTap,uv,level(0.f)).r;
            #ifdef TAILFIN_ALPINE_MAPPED_WATER
            float unused;
            const float4 mapped=alpineMapSampleLevel(site+delta,map,masks,1.6f,unused);
            #else
            const float4 mapped=float4(0.f);
            #endif
            coast+=max(dry*(1.f-mapped.a*mapped.r),mapped.g*2.8f)*lamp*weights[i];
        }
        const float ripple=nightNoise(site*float2(.32f,.09f));
        const float viewLight=clamp(1.f-slope,0.f,1.f)*.29f+.018f;
        return float3(1.f,.58f,.28f)*min(1.f,coast)*midWeight*viewLight*(ripple*ripple+.04f)*
            (1.f-smoothstep(-.11f,.025f,sunY));
    }
    """

    static let disabled="#define ALPINE_NIGHT_ARGS"
    static let source="""
    #define TAILFIN_ALPINE_NIGHT_EMISSION 1
    #define ALPINE_NIGHT_ARGS ,constant float4 &alpineNightView [[buffer(9)]],texture2d<float> alpineNightAlpha [[texture(14)]]
    #ifdef TAILFIN_ALPINE_UNMAPPED_NIGHT
    bool alpineNightAtlasSupport(float far,float mid,float land,float2 u,float2 v) {
        return land>.5f && far==1.f && mid==1.f &&
            all(u>=.0005f) && all(u<=.9995f) && all(v>=.0008f) && all(v<=.9992f);
    }
    #endif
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
