// Far endpoint grid and original synthetic shelf, before existing mid/detail
// blends and clipmap Earth curvature. The synthetic shelf does not affect physics.
enum TerrainOuterSkirtMetal {
    static let source="""
    #define TAILFIN_OUTER_SKIRT 1
    float skirtDem(float2 q, device const float *dem) {
        q=clamp(q,0.f,1023.f);
        const uint2 i=uint2(min(floor(q),float2(1022)));
        const float2 f=q-float2(i);
        const uint k=i.x+i.y*1024u;
        return mix(mix(dem[k],dem[k+1],f.x),mix(dem[k+1024],dem[k+1025],f.x),f.y);
    }
    float skirtHeight(float2 p,float2 origin,device const float *dem) {
        const float2 uv=(p-origin)/220000.f,center=2.f*abs(uv-.5f);
        const float edge=mix(max(center.x,center.y),length(center),.65f);
        const float inside=1.f-smoothstep(.76f,.96f,edge);
        const float low=min(min(skirtDem(float2(255.5,255.5),dem),skirtDem(float2(767.5,255.5),dem)),
            min(skirtDem(float2(255.5,767.5),dem),skirtDem(float2(767.5,767.5),dem)));
        const float inland=smoothstep(-12.f,4.f,low);
        const float noise=tbFbm(p*.000042f+float2(1.9,-2.7));
        const float shelf=mix(14.f,18.f+noise*135.f,1.f-smoothstep(.94f,1.65f,edge));
        return mix(mix(-46.f,shelf,inland),skirtDem(clamp(uv,.0005f,.9995f)*1023.f,dem),inside);
    }
    """
}
