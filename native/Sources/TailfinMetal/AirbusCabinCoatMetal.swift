#if os(macOS)
// Three.js r187 scalar clearcoat point-light and finish equations.
// See THREE-NOTICE.txt; use the actual model's numeric KHR factors.
enum AirbusCabinCoatMetal {
    static let source="""
    float airbusCoatF(float x) {return mix(.04f,1.f,exp2((-5.55473f*x-6.98316f)*x));}
    float airbusCoatRoughness(float authored,float3 dx,float3 dy) {
        const float3 slope=max(abs(dx),abs(dy));
        return min(1.f,max(.045f,authored)+max(slope.x,max(slope.y,slope.z)));
    }
    float airbusCoatDirect(float3 n,float3 v,float3 delta,float range,float r) {
        const float distanceSquared=dot(delta,delta);
        if(distanceSquared<=1e-12f || distanceSquared>=range*range) return 0.f;
        const float3 l=delta*rsqrt(distanceSquared);
        const float nl=clamp(dot(n,l),0.f,1.f),nv=clamp(dot(n,v),0.f,1.f);
        if(nl==0.f) return 0.f;
        const float3 hv=v+l;
        if(dot(hv,hv)<=1e-12f) return 0.f;
        const float3 h=normalize(hv);
        const float nh=clamp(dot(n,h),0.f,1.f),vh=clamp(dot(v,h),0.f,1.f);
        // Use squared sine from the cross product to avoid cancellation in
        // the source GGX denominator at near-perfect mirror alignment.
        const float3 angle=cross(n,h);
        const float a=r*r,a2=a*a,denom=nh>0.f ? dot(angle,angle)+nh*nh*a2:1.f;
        const float visibility=.5f/max(1e-6f,nl*sqrt(a2+(1.f-a2)*nv*nv)+nv*sqrt(a2+(1.f-a2)*nl*nl));
        const float dist=distanceSquared/(range*range),edge=max(0.f,1.f-dist*dist);
        return nl*airbusCoatF(vh)*visibility*a2/(3.14159265359f*denom*denom)*edge*edge/max(.01f,distanceSquared);
    }
    float3 airbusCoatFinish(float3 under,float3 reflected,float strength,float nv) {
        return under*(1.f-strength*airbusCoatF(nv))+reflected*strength;
    }
    #ifdef TAILFIN_AIRCRAFT_IBL
    float3 airbusCoatSky(float3 n,float3 v,float rough,float intensity,texturecube<float> sky,texture2d<float> lut) {
        constexpr sampler mip(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float nv=clamp(dot(n,v),0.f,1.f),r2=rough*rough;
        const float3 q=mix(reflect(-v,n),n,r2*r2);
        const float3 ray=dot(q,q)>1e-12f ? normalize(q):n;
        const float2 fab=lut.sample(linear,float2(rough,nv),level(0.f)).rg;
        return sky.sample(mip,ray,level(5.f*rough*(2.f-rough))).rgb*intensity*(.04f*fab.x+fab.y);
    }
    #endif
    """
}
#endif
