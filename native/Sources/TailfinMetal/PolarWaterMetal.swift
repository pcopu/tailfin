// Source Arctic lead receiver on the existing bounded native polar coverage.
// The source has no surveying or tropical masks in this analytic pilot.
enum PolarWaterMetal {
    static let slot = 20
    static let clouds="""
    #define TAILFIN_POLAR_WATER_CLOUDS 1
    #define POLAR_WATER_CLOUD_ARGS , constant WaterCloudUniforms &polarWaterCloud [[buffer(3)]], texture3d<float> polarNearField [[texture(7)]], texture3d<float> polarFarField [[texture(8)]], texture3d<float> polarNearLight [[texture(9)]], texture3d<float> polarFarLight [[texture(10)]]
    """
    static let noClouds="#define POLAR_WATER_CLOUD_ARGS\n"
    static let source = """
    #define POLAR_WATER_INPUTS , device const float* polarFarDEM [[buffer(20)]], device const float* polarMidDEM [[buffer(21)]], device const float* polarNearDEM [[buffer(22)]]
    float polarLandCoverage(float2 xz,float4 bounds,device const float* values) {
        const uint n=uint(bounds.w);
        const float2 uv=clamp((xz-bounds.xy)*bounds.z,.0008f,.9992f);
        const float2 pixel=clamp(uv*float(n)-.5f,0.f,float(n-1));
        const uint2 q=uint2(min(floor(pixel),float2(n-2)));
        const float2 f=pixel-float2(q);
        const uint k=q.x+q.y*n;
        return mix(mix(float(values[k]>0.f),float(values[k+1]>0.f),f.x),
                   mix(float(values[k+n]>0.f),float(values[k+n+1]>0.f),f.x),f.y);
    }
    float polarPhotoEvidence(float2 xz,float4 farBounds) {
        const float2 c=abs((xz-farBounds.xy)*farBounds.z-.5f)*2.f;
        return 1.f-smoothstep(.76f,.96f,mix(max(c.x,c.y),length(c),.65f));
    }
    float2 polarWet(float h,float slope,float land,float3 raw,float coverage,float mid) {
        const float evidence=smoothstep(.002f,.042f,min(raw.b,raw.g)-raw.r*1.09f);
        const float navy=smoothstep(.16f,.41f,(raw.b-max(raw.r,raw.g))/(raw.b+.004f))
            *smoothstep(.004f,.012f,raw.b)*(1.f-smoothstep(.04f,.12f,raw.r));
        const float signal=max(evidence,navy)*coverage;
        const float edge=land+(1.f-signal-.5f)*.38f;
        const float sea=max(1.f-smoothstep(.16f,.84f,edge),(1.f-smoothstep(2.f,12.f,h))*signal);
        const float luma=dot(raw,float3(.2126f,.7152f,.0722f));
        const float inland=(1.f-sea)*smoothstep(.993f,.9998f,slope)*evidence*smoothstep(1.f,9.f,h)
            *(1.f-smoothstep(.12f,.26f,luma));
        const float deck=smoothstep(.034f,.107f,raw.r)*(1.f-smoothstep(.012f,.055f,raw.g-raw.r))
            *(1.f-smoothstep(.02f,.09f,raw.b-raw.r));
        const float structures=deck*(1.f-evidence)*mid;
        return float2(clamp(sea*(1.f-structures)+inland,0.f,1.f),inland);
    }
    """
}
