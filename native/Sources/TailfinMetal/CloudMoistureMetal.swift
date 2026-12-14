// Metal translation of the MIT Tailfin cloud moisture/detail operator.
enum CloudMoistureMetal {
    static let source = """
float3 rotateTailfinDetail(float3 p) {
    return float3(dot(p,float3(0.8f,0,-0.6f)),dot(p,float3(0.36f,0.8f,0.48f)),
                  dot(p,float3(0.48f,-0.6f,0.64f)));
}
float tailfinMoisture(float3 p,float lod,float4 field,float overcast,float storm,float density,
                     texture3d<float,access::sample> detail) {
    constexpr sampler repeatLinear(coord::normalized,address::repeat,filter::linear);
    const float layer=smoothstep(0.18f,0.85f,overcast);
    const float anvil=storm*0.12f*smoothstep(0.73f,0.94f,field.b);
    const float3 flow=p*float3(1-layer*0.12f,1+layer*0.52f+anvil,1);
    const float4 large=detail.sample(repeatLinear,flow*(1.0f/2970.0f),level(0.0f));
    const float3 plume=rotateTailfinDetail(flow)*(1.0f/946.0f)+(large.gba-0.5f)*0.13f;
    const float4 medium=detail.sample(repeatLinear,plume,level(0.0f));
    float humidity=field.r-0.5f+(large.r-0.5f)*0.455f+(medium.r-0.5f)*0.237f;
    if(lod<76 && humidity> -0.16f && humidity<0.42f) {
        const float4 fine=detail.sample(repeatLinear,flow.zxy*(1.0f/269.0f)+(medium.gba-0.5f)*0.168f,level(0.0f));
        humidity+=(fine.r-0.5f)*0.138f*(1-smoothstep(16.0f,76.0f,lod));
        if(lod<23) {
            const float4 tiny=detail.sample(repeatLinear,rotateTailfinDetail(flow.yzx)*(1.0f/78.0f)+(fine.gba-0.5f)*0.202f,level(0.0f));
            humidity+=(tiny.r-0.5f)*0.076f*(1-smoothstep(5.0f,23.0f,lod));
        }
    }
    const float fade=smoothstep(0.0f,0.045f,field.b)*(1-smoothstep(0.93f,1.0f,field.b));
    return smoothstep(-0.004f,0.164f,humidity)*fade*density;
}
"""
}
