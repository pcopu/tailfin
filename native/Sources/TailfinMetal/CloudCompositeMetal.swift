// Native resolved-cloud composition. This stage is not dispatched by the demo.
enum CloudCompositeMetal {
    static let source = """
kernel void tailfinCompositeClouds(texture2d<float,access::read> scene [[texture(0)]],
                                   texture2d<float,access::read> sceneDistance [[texture(1)]],
                                   texture2d<float,access::sample> resolvedCloud [[texture(2)]],
                                   texture2d<float,access::write> target [[texture(3)]],
                                   constant float &enabled [[buffer(0)]],
                                   uint2 i [[thread_position_in_grid]]) {
    if(any(i>=uint2(target.get_width(),target.get_height()))) return;
    constexpr sampler s(coord::normalized,address::clamp_to_edge,filter::linear);
    const float2 uv=(float2(i)+0.5f)/float2(target.get_width(),target.get_height());
    const float depth=sceneDistance.read(i).r;
    const float4 cloud=resolvedCloud.sample(s,uv,level(0.0f));
    const float amount=enabled>0.5f ? smoothstep(2.5f,5.8f,depth) : 0;
    const float trans=mix(1.0f,clamp(cloud.a,0.0f,1.0f),amount);
    const float3 rgb=scene.read(i).rgb*trans+max(float3(0),cloud.rgb)*amount;
    const float airframe=smoothstep(1.1f,2.2f,depth)*(1-smoothstep(255.0f,371.0f,depth));
    target.write(float4(rgb,airframe),i);
}
"""
}
