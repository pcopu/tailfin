// The original three close cloud shells from Tailfin cloud-composite-shader.ts (MIT).
// Separate source so ordinary/frozen pipelines do not even compile this option.
enum CloudCockpitWispsMetal {
    static let source="""
    float tailfinWispPeriphery(float3 ray,float3 aircraftForward) {
        return mix(1.22f,.52f,pow(abs(dot(ray,aircraftForward)),2.2f));
    }
    float3 tailfinWispLayer(float3 base,float depth,float cameraCloud,float shell,float periphery,
                            float weight,float4 detail,float3 bottomAmbient,float3 topAmbient) {
        const float gate=smoothstep(shell-1.2f,shell+1.8f,depth);
        const float active=smoothstep(.16f,.60f,cameraCloud);
        const float value=smoothstep(.50f,.86f,detail.r*.58f+detail.a*.42f);
        const float alpha=clamp(value*gate*active*periphery*weight,0.f,.24f);
        const float3 color=mix(bottomAmbient*.64f,topAmbient*1.32f,smoothstep(.28f,.76f,detail.g));
        return mix(base,color,alpha);
    }
    kernel void tailfinCompositeCockpitWisps(texture2d<float,access::read> scene [[texture(0)]],
                                     texture2d<float,access::read> sceneDistance [[texture(1)]],
                                     texture2d<float,access::sample> resolved [[texture(2)]],
                                     texture2d<float,access::write> target [[texture(3)]],
                                     texture3d<float,access::sample> detail [[texture(4)]],
                                     constant TailfinRawUniforms &u [[buffer(0)]],
                                     constant float4 &aircraft [[buffer(1)]],
                                     uint2 i [[thread_position_in_grid]]) {
        if(any(i>=uint2(target.get_width(),target.get_height()))) return;
        constexpr sampler centered(coord::normalized,address::clamp_to_edge,filter::linear);
        constexpr sampler repeat3D(coord::normalized,address::repeat,filter::linear);
        const float2 uv=(float2(i)+.5f)/float2(target.get_width(),target.get_height());
        const float depth=sceneDistance.read(i).r;
        const float4 cloud=resolved.sample(centered,uv,level(0.f));
        const float amount=smoothstep(2.5f,5.8f,depth);
        const float trans=mix(1.f,clamp(cloud.a,0.f,1.f),amount);
        float3 rgb=scene.read(i).rgb*trans+max(float3(0),cloud.rgb)*amount;
        if(u.nearSpecial.x>.16f && u.nearSpecial.y<6.f && depth>3.2f) {
            const float3 view=normalize(tailfinRawView(uv,.5f,u.inverseProjection));
            const float3 ray=normalize((u.cameraWorld*float4(view,0.f)).xyz);
            const float lateral=tailfinWispPeriphery(ray,aircraft.xyz);
            const float3 drift=float3(u.weather.z,0.f,u.weather.w);
            constexpr float3 shells[3]={float3(2.f,.22f,.14f),float3(8.2f,.115f,.17f),float3(18.5f,.062f,.14f)};
            for(uint k=0;k<3;++k) {
                const float3 v=shells[k];
                const float reach=u.nearSpecial.y+v.x;
                const float3 p=u.camera.xyz+ray*reach+drift;
                const float4 tap=detail.sample(repeat3D,p*v.y,level(0.f));
                rgb=tailfinWispLayer(rgb,depth,u.nearSpecial.x,reach,lateral,v.z,tap,u.baseAmbient.rgb,u.topAmbient.rgb);
            }
        }
        const float airframe=smoothstep(1.1f,2.2f,depth)*(1.f-smoothstep(255.f,371.f,depth));
        target.write(float4(rgb,airframe),i);
    }
    """
}
