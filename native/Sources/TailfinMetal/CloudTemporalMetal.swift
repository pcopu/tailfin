// Staged Metal translation of Felix Yang's MIT Tailfin cloud-resolve-shader.ts.
// Texture bindings and packed uniform semantics are independent of the demo.
enum CloudTemporalMetal {
    static let source = """
struct TailfinResolveInputs {
    float4 rawAndResolvedSize; // raw width/height, resolve width/height
    float4 subpixelHistory; // raw jitter x/y, history-valid flag, motion factor
    float4 position;
    float4 windAndEffects; // wind x/z, lightning, strobe
    float4 atmosphere; // local in-cloud value
    float4x4 inverseProjection;
    float4x4 cameraWorld;
    float4x4 previousViewProjection;
};
float3 tailfinYCoCg(float3 c) {
    return float3(dot(c,float3(0.25f,0.5f,0.25f)),dot(c,float3(0.5f,0,-0.5f)),
                  dot(c,float3(-0.25f,0.5f,-0.25f)));
}
float3 tailfinRGB(float3 c) {
    return float3(c.x+c.y-c.z,c.x+c.z,c.x-c.y-c.z);
}
float tailfinLuma(float3 c) { return dot(c,float3(0.2126f,0.7152f,0.0722f)); }
float4 tailfinCubic(float2 uv,float2 resolution,texture2d<float,access::sample> image) {
    constexpr sampler s(coord::normalized,address::clamp_to_edge,filter::linear);
    const float2 pixel=uv*resolution,corner=floor(pixel-0.5f)+0.5f,f=pixel-corner;
    const float2 w0=f*(-0.5f)*(1-f)*(1-f),w3=f*f*(-0.5f)*(1-f);
    const float2 w12=1-(w0+w3),w2=f*(f*(f*(-1.5f)+2)+0.5f),center=corner+w2/w12;
    const float wc=w12.x*w12.y;
    const float4 a=image.sample(s,float2(corner.x-1,center.y)/resolution,level(0.0f))*(w0.x*w12.y);
    const float4 b=image.sample(s,float2(corner.x+2,center.y)/resolution,level(0.0f))*(w3.x*w12.y);
    const float4 c=image.sample(s,float2(center.x,corner.y-1)/resolution,level(0.0f))*(w0.y*w12.x);
    const float4 d=image.sample(s,float2(center.x,corner.y+2)/resolution,level(0.0f))*(w3.y*w12.x);
    return max(float4(0),(image.sample(s,center/resolution,level(0.0f))*wc+(a+b+c+d))/(w12.x+w12.y-wc));
}
float3 tailfinClipBox(float3 c,float3 low,float3 high) {
    const float3 center=(high+low)*0.5f,extent=(high-low)*0.5f+1e-6f,offset=c-center;
    const float3 ratio=abs(offset/extent);
    const float size=max(ratio.x,max(ratio.y,ratio.z));
    return size>1 ? center+offset/size : c;
}
float3 tailfinViewPosition(float2 uv,float depth,float4x4 inverseProjection) {
    // WebGPU/Metal clip-z input is already in [0,1], window y is top-down.
    const float4 projected=inverseProjection*float4(uv.x*2-1,1-uv.y*2,depth,1);
    return projected.xyz/projected.w;
}
kernel void tailfinResolveClouds(texture2d<float,access::sample> rawCloud [[texture(0)]],
                                texture2d<float,access::sample> rawMeta [[texture(1)]],
                                texture2d<float,access::sample> prior [[texture(2)]],
                                texture2d<float,access::sample> sceneDistance [[texture(3)]],
                                texture2d<float,access::write> target [[texture(4)]],
                                constant TailfinResolveInputs &u [[buffer(0)]],
                                uint2 pixel [[thread_position_in_grid]]) {
    if(any(pixel >= uint2(target.get_width(),target.get_height()))) return;
    constexpr sampler rawSampler(coord::normalized,address::clamp_to_edge,filter::linear);
    const float2 rawSize=u.rawAndResolvedSize.xy,resolveSize=u.rawAndResolvedSize.zw;
    const float2 uv=(float2(pixel)+0.5f)/resolveSize;
    const float2 rawPixel=uv*rawSize-u.subpixelHistory.xy, center=floor(rawPixel)+0.5f;
    // The preceding pass must provide linear hit distance, 115 km for sky.
    constexpr sampler nearestDepth(coord::normalized,address::clamp_to_edge,filter::nearest);
    const float logDepth=log2(sceneDistance.sample(nearestDepth,uv,level(0.0f)).r+1.0f);
    const float fg=smoothstep(4.6f,6.0f,logDepth);
    const float historyValid=u.subpixelHistory.z,motion=u.subpixelHistory.w;
    const float sharp=mix(1.39f,2.88f,historyValid*(1-motion*0.6f));
    float3 m1=float3(0),m2=float3(0);
    float minT=1,maxT=0,minLog=logDepth,maxLog=logDepth;
    float4 accum=float4(0);
    float weight=0,hit=0,hitWeight=0,validWeight=0;
    for(int dy=-1;dy<=1;++dy) for(int dx=-1;dx<=1;++dx) {
        const float2 at=center+float2(dx,dy), tapUV=at/rawSize;
        const float4 cloud=rawCloud.sample(rawSampler,tapUV,level(0.0f));
        const float4 meta=rawMeta.sample(rawSampler,tapUV,level(0.0f));
        const float delta=abs(logDepth-meta.y), similarity=exp(delta*(-4.6f));
        const float valid=1-smoothstep(0.3f,1.3f,delta);
        const float2 offset=at-rawPixel;
        const float r=dot(offset,offset), w=similarity*exp(-sharp*r);
        accum+=cloud*w;weight+=w;
        const float h=similarity/(r+0.54f);
        hit+=meta.x*h;hitWeight+=h;
        const float3 color=tailfinYCoCg(cloud.rgb/(tailfinLuma(cloud.rgb)*0.35f+1));
        m1+=color*valid;m2+=color*color*valid;validWeight+=valid;
        if(valid>0.05f) { minT=min(minT,cloud.a);maxT=max(maxT,cloud.a); }
        minLog=min(minLog,meta.y);maxLog=max(maxLog,meta.y);
    }
    float4 current=weight>0.00008f ? accum/max(weight,0.00008f) : float4(0,0,0,1);
    if(validWeight>0.85f && historyValid>0.5f && fg>0) {
        const float3 view=normalize(tailfinViewPosition(uv,0.5f,u.inverseProjection));
        const float3 ray=normalize((u.cameraWorld*float4(view,0)).xyz);
        const float metres=hit/max(hitWeight,0.0001f)*1000;
        const float3 parcel=u.position.xyz+ray*metres+float3(u.windAndEffects.x,0,u.windAndEffects.y);
        const float4 clip=u.previousViewProjection*float4(parcel,1);
        const float2 ndc=clip.xy/max(abs(clip.w),0.0001f);
        const float2 old=float2(ndc.x*0.5f+0.5f,0.5f-ndc.y*0.5f);
        if(clip.w>0.0001f && all(old>0.002f) && all(old<0.998f)) {
            const float n=max(validWeight,0.001f);
            const float3 mean=m1/n,sd=sqrt(max(float3(0),m2/n-mean*mean)+1e-7f);
            const float edge=smoothstep(0.32f,1.0f,maxLog-minLog)*(1-smoothstep(5.8f,9.2f,minLog));
            const float flash=clamp(max(u.windAndEffects.z,u.windAndEffects.w*u.atmosphere.x),0.0f,1.0f);
            const float gamma=mix(1.88f,0.75f,max(edge,flash*0.55f));
            const float4 prev=tailfinCubic(old,resolveSize,prior);
            const float3 p=tailfinYCoCg(prev.rgb/(tailfinLuma(prev.rgb)*0.35f+1));
            const float3 clipped=tailfinRGB(tailfinClipBox(p,mean-sd*gamma,mean+sd*gamma));
            const float3 color=max(float3(0),clipped/max(0.05f,1-tailfinLuma(clipped)*0.35f));
            const float slack=0.015f*(1-edge);
            const float t=clamp(prev.a,max(0.0f,minT-slack),min(1.0f,maxT+slack));
            const float2 delta=center-rawPixel;
            const float confidence=smoothstep(0.02f,0.42f,dot(delta,delta));
            const float base=mix(confidence*0.075f+0.858f,0.72f,max(motion,u.atmosphere.x*0.18f));
            const float blend=base*mix(1.0f,0.26f,edge)*fg*(1-flash*0.41f);
            current=mix(current,float4(color,t),float4(blend));
        }
    }
    target.write(current,pixel);
}
"""
}
