// Metal translation of the two Tailfin cloud-volume.ts cache bake stages.
// This source is staged independently from the opt-in direct-density preview.
enum CloudCacheMetal {
    static let source = """
struct TailfinCascade {
    float4 placement; // center x/z, horizontal span, base altitude
    float4 dimensions; // side, layers, height, combined extinction
    float4 light; // sun direction xyz
};

float3 tailfinVoxelCenter(uint3 i, TailfinCascade c) {
    return (float3(i)+0.5f)/float3(c.dimensions.x,c.dimensions.x,c.dimensions.y);
}
float3 tailfinVoxelPosition(float3 p, TailfinCascade c) {
    return float3((p.x-0.5f)*c.placement.z+c.placement.x,
                  p.z*c.dimensions.z+c.placement.w,
                  (p.y-0.5f)*c.placement.z+c.placement.y);
}

kernel void tailfinBakeCloudField(texture3d<float,access::sample> noise [[texture(0)]],
                                 texture2d<float,access::sample> weather [[texture(1)]],
                                 texture3d<float,access::write> field [[texture(2)]],
                                 constant CloudFieldUniforms &u [[buffer(0)]],
                                 constant TailfinCascade &c [[buffer(1)]],
                                 uint3 i [[thread_position_in_grid]]) {
    if(any(i >= uint3(field.get_width(),field.get_height(),field.get_depth()))) return;
    field.write(originalCloudField(tailfinVoxelPosition(tailfinVoxelCenter(i,c),c),u,noise,weather),i);
}

kernel void tailfinBakeCloudLight(texture3d<float,access::sample> field [[texture(0)]],
                                 texture3d<float,access::write> output [[texture(1)]],
                                 constant TailfinCascade &c [[buffer(0)]],
                                 uint3 i [[thread_position_in_grid]]) {
    if(any(i >= uint3(output.get_width(),output.get_height(),output.get_depth()))) return;
    constexpr sampler linearClamp(coord::normalized,address::clamp_to_edge,filter::linear);
    const float3 start=tailfinVoxelCenter(i,c);
    const float3 dir=float3(c.light.xz/c.placement.z,c.light.y/c.dimensions.z);
    constexpr float curvature=0.5f/6371000.0f;
    float sun=0, sky=0, distance=180, step=84;
    for(uint sampleIndex=0;sampleIndex<18;++sampleIndex) {
        const float t=distance+step*0.5f;
        const float3 uv=start+dir*t;
        const float edge=max(abs(uv.x-0.5f),abs(uv.y-0.5f));
        const float inside=1.0f-smoothstep(0.47f,0.5f,edge);
        const float up=t*t*curvature/c.dimensions.z;
        const float hit=field.sample(linearClamp,uv+float3(0,0,up),level(0.0f)).a;
        sun+=hit*step*inside;
        if(sampleIndex<11) {
            sky+=field.sample(linearClamp,start+float3(0,0,t/c.dimensions.z),level(0.0f)).a*step;
        }
        distance+=step;
        step*=1.262f;
    }
    const float tau=sun*c.dimensions.w, upTau=sky*c.dimensions.w;
    output.write(exp(float4(tau*(-0.66f),tau*(-0.103f),upTau*(-0.076f),tau*(-0.022f))),i);
}
"""
}
