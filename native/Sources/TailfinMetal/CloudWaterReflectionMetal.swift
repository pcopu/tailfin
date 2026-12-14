// Three curved bands of the same baked field/light textures used by Tailfin HDR.
enum CloudWaterReflectionMetal {
    static let source="""
    struct WaterCloudUniforms {
        float4 camera,layer,wind,nearPlacement,farPlacement,tint,lightColor,lightDir;
    };
    float3 waterCloudCoord(float3 p,float4 place,constant WaterCloudUniforms &u) {
        return float3((p.xz-place.xy)/place.z+.5f,(p.y-place.w)/(u.layer.y-place.w+280.f));
    }
    float4 waterCloudSample(float3 p,float blend,constant WaterCloudUniforms &u,
                            texture3d<float> nearTex,texture3d<float> farTex) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        float4 sampled=0;
        if(blend<1.f) sampled=nearTex.sample(linear,waterCloudCoord(p,u.nearPlacement,u),level(0.f));
        if(blend>0.f) sampled=mix(sampled,farTex.sample(linear,waterCloudCoord(p,u.farPlacement,u),level(0.f)),blend);
        return sampled;
    }
    float3 waterCloudReflection(float3 origin,float3 rd,float3 clear,constant WaterCloudUniforms &u,
        texture3d<float> nearField,texture3d<float> farField,texture3d<float> nearLight,texture3d<float> farLight) {
        if(u.camera.w<=.5f || rd.y<=.01f) return clear;
        constexpr float k=.5f/6371000.f;
        const float2 delta=origin.xz-u.camera.xz;
        const float3 start=origin+float3(u.wind.x,dot(delta,delta)*k,u.wind.y);
        const float b=rd.y+dot(delta,rd.xz)*(2.f*k),a4=dot(rd.xz,rd.xz)*(4.f*k);
        const float3 sun=u.lightColor.xyz*(pow(max(0.f,dot(rd,u.lightDir.xyz)),6.f)*1.7f+.37f);
        float trans=1.f;
        float3 cloud=0;
        for(int i=0;i<3;i++) {
            const float target=mix(u.layer.x,u.layer.y,float(i)*.227f+.105f);
            const float dh=max(0.f,target-start.y);
            const float dist=dh*2.f/max(.02f,b+sqrt(b*b+a4*dh));
            const float3 p=float3(start.x+rd.x*dist,target,start.z+rd.z*dist);
            const float2 d=p.xz-u.camera.xz-u.wind.xy;
            const float blend=smoothstep(11500.f*11500.f,18600.f*18600.f,dot(d,d));
            const float field=waterCloudSample(p,blend,u,nearField,farField).a;
            const float2 edge=abs(waterCloudCoord(p,u.farPlacement,u).xy-.5f);
            const float fade=(1.f-smoothstep(.33f,.49f,max(edge.x,edge.y)))*(1.f-smoothstep(9000.f,88000.f,dist));
            const float extinction=field*u.layer.z*u.layer.w*fade*smoothstep(0.f,80.f,dh);
            const float alpha=1.f-exp(-97.f*extinction);
            const float4 light=waterCloudSample(p,blend,u,nearLight,farLight);
            const float3 scatter=u.tint.xyz*(light.b*.64f+.36f)+sun*dot(light.rga,float3(.5f,.34f,.16f));
            cloud+=scatter*trans*alpha;
            trans*=1.f-alpha;
        }
        return clear*trans+cloud;
    }
    """
}
