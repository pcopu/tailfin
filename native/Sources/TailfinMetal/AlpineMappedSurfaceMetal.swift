// Original relative 3x3 surface-map sampler, separated from the held capture path.
enum AlpineMappedSurfaceMetal {
    static func oceanControl(local:Bool,alpineShelf:Bool,inferred:Bool=false)->Bool {local || alpineShelf || inferred}
    static func wetPass(mapReady:Bool,land:Bool,water:Bool)->Bool {mapReady && !land && water}
    static func admitsInference(requested:Bool,source:Bool,hdr:Bool,clouds:Bool)->Bool {
        !requested || (source && hdr && clouds)
    }
    static func supportsInference(pair:Bool,apron:Bool,land:Bool,far:Float,mid:Float,
                                  farUV:SIMD2<Float>,midUV:SIMD2<Float>)->Bool {
        pair && !apron && land && far==1 && mid==1 &&
            (0.0005...0.9995).contains(farUV.x) && (0.0005...0.9995).contains(farUV.y) &&
            (0.0008...0.9992).contains(midUV.x) && (0.0008...0.9992).contains(midUV.y)
    }
    static func admitsInferredCloudReceiver(inferred:Bool,land:Bool,water:Bool,paired:Bool,cohesive:Bool,settled:Bool)->Bool {
        inferred && land && water && paired && cohesive && settled
    }
    static let clouds="#define TAILFIN_ALPINE_WATER_CLOUDS 1\n"
    static func reflection(enabled:Bool,mapped:Bool,wetVisible:Bool,cloudy:Bool,sun:Double,lunar:Bool=false)->Bool {
        // Only the explicitly shared source-key path may extend cloudy
        // reflections past sunset. Preserve the solar-only preview.
        enabled && mapped && wetVisible && cloudy && sun.isFinite && sun<=90 &&
            (sun>=0 || (lunar && sun > -90))
    }

    static let disabled="#define ALPINE_WATER_ARGS"
    static let inference="""
    #define TAILFIN_ALPINE_INFERRED_WATER 1
    bool alpineInferredSupport(float far,float mid,float land,float2 u,float2 v) {
        // Inference is from complete measured elevation and photographic
        // support, never the skirt or missing seasonal imagery. Wet-only
        // views continue to require the surveyed surface-map classification.
        return land>.5f && far==1.f && mid==1.f &&
            all(u>=.0005f) && all(u<=.9995f) && all(v>=.0008f) && all(v<=.9992f);
    }
    """
    static let source="""
    #define TAILFIN_ALPINE_MAPPED_WATER 1
    struct AlpineMapPlacement {float4 transform;int4 ring,first,second,third;};
    #define ALPINE_WATER_ARGS ,constant AlpineMapPlacement &alpineMap [[buffer(14)]],texture2d_array<float> alpineMasks [[texture(24)]]
    float4 alpineMapAt(float2 st,float2 dx,float2 dy,constant AlpineMapPlacement &map,texture2d_array<float> masks,
                       float lod,thread float &bank) {
        bank=0.f;
        constexpr sampler tile(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
        const float2 cell=floor(st);
        // Out-of-neighborhood coordinates must never alias an occupied texture layer.
        if(map.transform.w<.5f || any(abs(cell)>1.f)) return float4(0.f);
        const int2 slot=int2(cell)+map.ring.xy;
        const int i=slot.x%3+(slot.y%3)*3;
        const int slice=i<4 ? map.first[i] : i<8 ? map.second[i-4] : map.third[0];
        if(slice<0) return float4(0.f); // Unloaded exact key, equivalent to the original cleared layer.
        const float4 value=lod>=0.f ? masks.sample(tile,fract(st),uint(slice),level(lod))
            : masks.sample(tile,fract(st),uint(slice),gradient2d(dx,dy));
        const float2 edge=abs(st-.5f);
        const float trust=(1.f-smoothstep(.96f,1.47f,max(edge.x,edge.y)))*smoothstep(0.f,16.f/255.f,value.a);
        bank=max(0.f,255.f*value.a-16.f);
        return float4(value.r,value.g*trust,value.b,trust);
    }
    float4 alpineMapSample(float2 site,constant AlpineMapPlacement &map,texture2d_array<float> masks,float lod,thread float &bank) {
        const float2 st=site*map.transform.z+map.transform.xy;
        return alpineMapAt(st,dfdx(st),dfdy(st),map,masks,lod,bank);
    }
    float4 alpineMapSampleLevel(float2 site,constant AlpineMapPlacement &map,texture2d_array<float> masks,float lod,thread float &bank) {
        const float2 st=site*map.transform.z+map.transform.xy;
        return alpineMapAt(st,float2(0.f),float2(0.f),map,masks,max(0.f,lod),bank);
    }
    """
}
