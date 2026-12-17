#if os(macOS)
import Metal

enum VectorBuildingsMetal {
    typealias Pipelines=(standard:MTLRenderPipelineState,hdr:MTLRenderPipelineState,facade:MTLRenderPipelineState?)
    static func pipelines(_ device:MTLDevice,cityShadows:Bool=false,cloudShadows:Bool=false,photoFacades:Bool=false,sourceAerial:Bool=false,sourceCoveredLight:Bool=false,sourceCoveredRoof:Bool=false,sourceCoveredStreet:Bool=false,sourceCoveredCustom:Bool=false,strictSurveyNear:Bool=false)throws->Pipelines {
        guard (!sourceCoveredStreet || (sourceCoveredLight && sourceCoveredRoof && !photoFacades)),(!sourceCoveredCustom || sourceCoveredStreet) else {throw CloudRenderGraph.Issue.layout}
        let lib=try device.makeLibrary(source:code(cityShadows,cloudShadows:cloudShadows,strictSurveyNear:strictSurveyNear),options:nil)
        func make(_ format:MTLPixelFormat,_ lib:MTLLibrary)throws->MTLRenderPipelineState {
            let desc=MTLRenderPipelineDescriptor()
            desc.vertexFunction=lib.makeFunction(name:"vectorBuilding")
            desc.fragmentFunction=lib.makeFunction(name:"vectorBuildingColor")
            desc.depthAttachmentPixelFormat = .depth32Float
            desc.colorAttachments[0].pixelFormat=format
            return try device.makeRenderPipelineState(descriptor:desc)
        }
        let hdrLibrary=(sourceAerial || sourceCoveredLight || sourceCoveredRoof || sourceCoveredStreet) ? try device.makeLibrary(
            source:code(cityShadows,cloudShadows:cloudShadows,sourceAerial:sourceAerial,sourceCoveredLight:sourceCoveredLight,sourceCoveredRoof:sourceCoveredRoof,sourceCoveredStreet:sourceCoveredStreet,sourceCoveredCustom:sourceCoveredCustom,strictSurveyNear:strictSurveyNear),options:nil):lib
        let facade=photoFacades ? try make(.rgba16Float,
            device.makeLibrary(source:code(cityShadows,cloudShadows:cloudShadows,photoFacades:true,sourceAerial:sourceAerial,strictSurveyNear:strictSurveyNear),options:nil)):nil
        return (try make(.bgra8Unorm,lib),try make(.rgba16Float,hdrLibrary),facade)
    }
    static func code(_ shadows:Bool,cloudShadows:Bool=false,photoFacades:Bool=false,sourceAerial:Bool=false,sourceCoveredLight:Bool=false,sourceCoveredRoof:Bool=false,sourceCoveredStreet:Bool=false,sourceCoveredCustom:Bool=false,strictSurveyNear:Bool=false)->String {
        let facadeCode=photoFacades ? "\n#define TAILFIN_CITY_FACADES 1\n"+CityFacadeReflectionMetal.source+"\n":""
        let aerialCode=sourceAerial ? "\n#define TAILFIN_CITY_AERIAL 1\n"+TerrainAerialMetal.math+"\n":""
        let coveredLight=sourceCoveredLight ? "\n#define TAILFIN_COVERED_CITY_LIGHT 1\n":""
        let coveredRoof=sourceCoveredRoof ? "\n#define TAILFIN_COVERED_CITY_ROOF 1\n":""
        let coveredCustom=sourceCoveredCustom ? "\n#define TAILFIN_COVERED_CITY_CUSTOM 1\n":""
        let coveredStreet=sourceCoveredStreet ? "\n#define TAILFIN_COVERED_CITY_STREET 1\n"+CityFacadeReflectionMetal.source+"\n":""
        let surveyCode=(strictSurveyNear ? "#define TAILFIN_STRICT_SURVEY_NEAR 1\n":"")+StrictSurveyProjection.shader+"\n"
        let shadowCode=shadows ? "\n#define TAILFIN_CITY_SHADOWS 1\n"+CityShadowMetal.receiver:""
        return """
    #include <metal_stdlib>
    using namespace metal;
    """+shadowCode+"\n"+(cloudShadows ? CloudSurfaceShadowMetal.source:CloudSurfaceShadowMetal.disabled)+"\n"+facadeCode+aerialCode+coveredLight+coveredRoof+coveredStreet+coveredCustom+VectorFacadeMetal.code+"\n"+surveyCode+"""
    struct Camera {float4 eye, fwd, right, up, lens, grid, sun;};
    struct Building {float4 point, normal, material, site;};
    struct Pixel {float4 clip [[position]];float3 normal; float distance;float4 material [[flat]];float3 local;float2 site [[flat]];float3 world;
        #ifdef TAILFIN_CITY_AERIAL
        float3 aerialPoint;
        #endif
    };
    vertex Pixel vectorBuilding(uint i [[vertex_id]],constant Camera &camera [[buffer(0)]],
                 const device Building *vertices [[buffer(1)]],constant float4 &geometryFlags [[buffer(2)]]) {
        Building v=vertices[i];
        float3 d=v.point.xyz-camera.eye.xyz;
        const float dip=(geometryFlags.x>.5f || geometryFlags.y>.5f) ? dot(d.xz,d.xz)/(2.f*6371000.f):0.f;
        if(geometryFlags.x>.5f || geometryFlags.y>.5f) d.y-=dip;
        const float3 receiverWorld=geometryFlags.y>.5f ? float3(v.point.x,v.point.y-dip,v.point.z):v.point.xyz;
        const float materialY=geometryFlags.z>.5f ? v.point.w:v.point.y-v.material.y;
        return {float4(dot(d,camera.right.xyz)*camera.lens.x,dot(d,camera.up.xyz)*camera.lens.y,TAILFIN_VIEW_NEAR(camera.eye,.08f),dot(d,camera.fwd.xyz)),v.normal.xyz,length(d),v.material,
                float3(v.point.x-v.site.x,materialY,v.point.z-v.site.y),v.site.zw,receiverWorld
        #ifdef TAILFIN_CITY_AERIAL
                ,float3(v.point.x,v.point.y-dip,v.point.z)
        #endif
        };
    }
    fragment half4 vectorBuildingColor(Pixel p [[stage_in]],constant Camera &camera [[buffer(0)]]
    #ifdef TAILFIN_CITY_SHADOWS
      ,constant CityShadowParams &shadow [[buffer(10)]],texture2d<float> atlas [[texture(15)]]
    #endif
      CLOUD_SURFACE_SHADOW_ARGS
    #ifdef TAILFIN_CITY_FACADES
      ,constant CityFacadeLighting &facadeLight [[buffer(12)]],texture2d<float> photo [[texture(23)]]
    #endif
    #ifdef TAILFIN_COVERED_CITY_LIGHT
      ,constant CoveredCityLight &coveredCityLight [[buffer(13)]]
    #endif
    #ifdef TAILFIN_COVERED_CITY_ROOF
      ,constant CoveredCityRoof &coveredRoof [[buffer(5)]],
       texture2d<float> coveredRoofMid [[texture(19)]],texture2d<float> coveredRoofDetail [[texture(20)]]
    #endif
    #ifdef TAILFIN_CITY_AERIAL
      ,constant TerrainAerial &cityAerial [[buffer(17)]]
    #endif
    ) {
        float shade=1.f;
        #ifdef TAILFIN_CITY_SHADOWS
        shade=cityShadowAmount(p.world,shadow,atlas);
        #endif
        shade*=clamp(CLOUD_DIRECT_SUN(p.world),.2f,1.f);
        float sun=max(0.f,dot(normalize(p.normal),camera.sun.xyz))*shade;
        float3 rgb=mix(float3(.14f,.17f,.20f),float3(.61f,.55f,.47f),.20f+.62f*sun+.14f*max(0.f,p.normal.y));
        if (p.material.z==1) {
            uint paint=uint(p.material.x);
            float3 tagged=float3((paint>>16)&255,(paint>>8)&255,paint&255)/255.f;
            rgb=pow(tagged,float3(2.2f))*(.42f+.58f*sun+.14f*max(0.f,p.normal.y));
            if(p.material.y < -1.5f) rgb+=pow(tagged,float3(2.2f))*3.2f*(1.f-smoothstep(-.126f,.03f,camera.sun.y));
        }
        if (p.material.z>=2.f) rgb=city_facade(p.local,normalize(p.normal),p.material,p.site,camera.sun.xyz,shade
        #ifdef TAILFIN_CITY_FACADES
            ,p.world,camera.eye.xyz,facadeLight,photo
        #endif
        #ifdef TAILFIN_COVERED_CITY_LIGHT
            ,coveredCityLight
        #endif
        #ifdef TAILFIN_COVERED_CITY_ROOF
            ,p.world,camera.eye.xyz,coveredRoof,coveredRoofMid,coveredRoofDetail
        #endif
        );
        // Like the original city node, transfer the fully lit radiance once,
        // after all panes, lamps, shadows and flash. Never apply both fogs.
        #ifdef TAILFIN_CITY_AERIAL
        return half4(half3(terrainAerial(rgb,p.aerialPoint,cityAerial,0.f)),1);
        #else
        float fade=min(.86f,1.f-exp(-max(.00001f,camera.lens.z)*p.distance));
        return half4(half3(mix(rgb,float3(.55f,.65f,.72f),fade)),1);
        #endif
    }
    """
    }
}
#endif
