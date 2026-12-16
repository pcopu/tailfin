#if os(macOS)
// Three.js r187 standard dielectric/conductor response for the source glTF
// scalar materials. See THREE-NOTICE.txt. Diffuse is the default Lambert path.
enum AirbusExteriorMetal {
    static let source="""
    float airbusExtFresnelWeight(float c) {return exp2((-5.55473f*c-6.98316f)*c);}
    float3 airbusExtGGX(float3 n,float3 v,float3 l,float rough,float3 f0) {
        const float nl=clamp(dot(n,l),0.f,1.f),nv=clamp(dot(n,v),0.f,1.f);
        const float3 hv=v+l;
        if(nl==0.f || dot(hv,hv)<=1e-12f) return float3(0.f);
        const float3 h=normalize(hv);
        const float nh=clamp(dot(n,h),0.f,1.f),vh=clamp(dot(v,h),0.f,1.f);
        const float a=rough*rough,a2=a*a;
        const float3 spread=cross(n,h);
        // Rewrite 1-(1-a²)*(n·h)² to retain sharp finite highlights in float.
        const float denom=nh>0.f ? dot(spread,spread)+nh*nh*a2:1.f;
        const float visibility=.5f/max(1e-6f,nl*sqrt(a2+(1.f-a2)*nv*nv)+nv*sqrt(a2+(1.f-a2)*nl*nl));
        return mix(f0,float3(1.f),airbusExtFresnelWeight(vh))*(nl*visibility*a2/(3.14159265359f*denom*denom));
    }
    float3 airbusExtDirect(float3 n,float3 v,float3 l,float3 key,float3 base,float rough,float metal,float ess) {
        const float nl=clamp(dot(n,l),0.f,1.f);
        const float3 hv=v+l;
        if(nl==0.f || dot(hv,hv)<=1e-12f) return float3(0.f);
        const float vh=clamp(dot(v,normalize(hv)),0.f,1.f);
        const float f=mix(.04f,1.f,airbusExtFresnelWeight(vh));
        const float3 f0=mix(float3(.04f),base,metal);
        const float3 multi=1.f+f0*(1.f/max(ess,1e-6f)-1.f);
        return key*(airbusExtGGX(n,v,l,rough,f0)*multi+
            base*((1.f-metal)*(1.f-f)*nl/3.14159265359f));
    }
    float3 airbusExtHemi(float3 n,float3 sky,float3 ground,float3 base,float metal,float ao,float2 fab) {
        const float lost=1.f-fab.x-fab.y,single=.04f*fab.x+fab.y,avg=.04f+.96f*.047619f;
        const float multi=single*avg*lost/(1.f-lost*avg);
        return mix(ground,sky,clamp(n.y*.5f+.5f,0.f,1.f))*base*((1.f-metal)*ao*(1.f-single-multi)/3.14159265359f);
    }
    """
}
#endif
