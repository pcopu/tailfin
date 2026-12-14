#if os(macOS)
import Metal
import TailfinCore

/// Read-only taps of scene and resolved clouds. Writes its own image only.
@MainActor final class WindshieldMetal {
    struct Frame {var wetness,impact,time,strength,speed,localCloud,strobe:Float;var right,up,forward:SIMD4<Float>}
    private struct Uniforms {
        var eyeRight,eyeUp,eyeForward,lens,bodyRight,bodyUp,bodyForward,water,conditions,sun,sunColor,base,top:SIMD4<Float>
    }
    private let gpu:MTLDevice,pipeline:MTLComputePipelineState,dryCloud:MTLTexture
    private var target:MTLTexture?
    init(gpu:MTLDevice)throws {
        self.gpu=gpu
        let options=MTLCompileOptions();options.fastMathEnabled=false
        let lib=try gpu.makeLibrary(source:Self.source,options:options)
        guard let kernel=lib.makeFunction(name:"tailfinWindshield") else {throw CloudRenderGraph.Issue.pipeline}
        pipeline=try gpu.makeComputePipelineState(function:kernel)
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:1,height:1,mipmapped:false)
        d.storageMode = .shared;d.usage = .shaderRead
        guard let clear=gpu.makeTexture(descriptor:d) else {throw CloudRenderGraph.Issue.texture}
        let bytes:[UInt8]=[0,0,0,255]
        bytes.withUnsafeBytes {clear.replace(region:MTLRegionMake2D(0,0,1,1),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:4)}
        dryCloud=clear
    }

    func encode(_ command:MTLCommandBuffer,image:MTLTexture,scene:MTLTexture,distance:MTLTexture,resolved:MTLTexture?,
                detail:MTLTexture,camera:NativeCloudCamera,frame:Frame,elapsed:Double,sky:FlightAtmosphere,
                sunlight:SIMD3<Double>,budget:Int)throws->MTLTexture {
        let w=image.width,h=image.height
        guard w>0,h>0,w<=budget/h,scene.width==w,scene.height==h,distance.width==w,distance.height==h
        else {throw CloudRenderGraph.Issue.layout}
        let out:MTLTexture
        if let target,target.width==w,target.height==h {out=target}
        else {
            let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba16Float,width:w,height:h,mipmapped:false)
            d.storageMode = .private;d.usage=[.shaderWrite,.shaderRead]
            guard let made=gpu.makeTexture(descriptor:d) else {throw CloudRenderGraph.Issue.texture}
            target=made;out=made
        }
        guard out !== image,out !== scene,out !== distance,out !== resolved,out !== detail,
              let e=command.makeComputeCommandEncoder() else {throw CloudRenderGraph.Issue.encoder}
        func vector(_ x:SIMD3<Double>)->SIMD4<Float> {SIMD4(SIMD3<Float>(x),0)}
        var u=Uniforms(eyeRight:vector(camera.right),eyeUp:vector(camera.up),eyeForward:vector(camera.forward),
            lens:SIMD4(Float(camera.lens.x),Float(camera.lens.y),frame.strobe,0),
            bodyRight:frame.right,bodyUp:frame.up,bodyForward:frame.forward,
            water:SIMD4(frame.wetness,frame.impact,frame.time,frame.strength),
            conditions:SIMD4(frame.speed,frame.localCloud,Float(sky.sunVisibility),Float(elapsed)),
            sun:vector(sunlight),sunColor:vector(sky.palette.sun),base:vector(sky.palette.cloudBase),top:vector(sky.palette.cloudTop))
        e.setComputePipelineState(pipeline)
        e.setBytes(&u,length:MemoryLayout<Uniforms>.stride,index:0)
        for (i,t) in [image,scene,distance,resolved ?? dryCloud,detail,out].enumerated(){e.setTexture(t,index:i)}
        let x=min(pipeline.threadExecutionWidth,w)
        e.dispatchThreads(.init(width:w,height:h,depth:1),threadsPerThreadgroup:.init(width:x,height:max(1,min(8,h,pipeline.maxTotalThreadsPerThreadgroup/x)),depth:1))
        e.endEncoding()
        return out
    }

    private static let source="""
    #include <metal_stdlib>
    using namespace metal;
    struct Glass {float4 eyeRight,eyeUp,eyeForward,lens,bodyRight,bodyUp,bodyForward,water,conditions,sun,sunColor,base,top;};
    float3 glassLocal(float3 p,constant Glass &u) {
        return normalize(float3(dot(p,u.bodyRight.xyz),dot(p,u.bodyUp.xyz),-dot(p,u.bodyForward.xyz)));
    }
    float glassHash(float seed) {
        const uint state=uint(seed)*747796405u+2891336453u;
        const uint word=((state >> ((state >> 28u)+4u))^state)*277803737u;
        return float((word>>22u)^word)*(1.f/4294967296.f);
    }
    float3 windscreen(float3 base,float2 uv,float dist,float3 dirL,constant Glass &u,
        texture2d<float> scene,texture2d<float> resolved,texture3d<float> detail) {
        const float2 g=float2(atan2(dirL.x,-dirL.z),atan2(dirL.y,max(length(dirL.xz),.0001f)));
        const float mask=smoothstep(1.6f,2.4f,dist)*(1.f-smoothstep(1.f,1.13f,abs(g.x)))
          *smoothstep(-.3f,-.24f,g.y)*(1.f-smoothstep(.62f,.72f,g.y));
        if(mask<=.004f) return base;
        const float2 flow=normalize(float2(g.x*.64f,1.f)),perp=float2(flow.y,-flow.x);
        const float travel=mix(.016f,.043f,u.conditions.x);
        float cov=0,hgt=0,dr=1,trail=0,splash=0;
        float3 bead=float3(0,0,1);
        const float2 grid=floor(g/.026f);
        const float cutoff=mix(.81f,.18f,clamp(u.water.w,0.f,1.f));
        for(int oy=-2;oy<=0;oy++) for(int ox=-1;ox<=1;ox++) {
            const float2 cell=grid+float2(ox,oy),key=cell+512.f;
            const float seed0=key.x*127.1f+key.y*311.7f;
            const float h1=glassHash(seed0),h2=glassHash(key.x*269.5f+key.y*183.3f);
            const float h3=glassHash(key.x*419.2f+key.y*371.9f),h4=glassHash(key.x*93.7f+key.y*527.1f);
            const float clock=u.water.z*(.73f+h1)+h2,phase=fract(clock),seed=seed0+floor(clock)*17.31f;
            const float jx=glassHash(seed+1.7f),jy=glassHash(seed+5.3f),hr=glassHash(seed+9.1f);
            const float active=smoothstep(cutoff,cutoff+.08f,glassHash(seed+13.7f));
            const float2 center=(cell+float2(mix(.05f,.95f,jx),mix(.2f,.9f,jy)))*.026f;
            const float impact=clamp(phase/.04f,0.f,1.f),rb=mix(.00086f,.0041f,hr*hr);
            const float grow=rb*(smoothstep(0.f,1.f,impact)*.75f+.25f);
            const float wobbleAmp=smoothstep(.04f,.12f,phase)*.00048f;
            const float2 wobble=float2(sin(u.conditions.w*21.f+h3*31.4f),cos(u.conditions.w*17.f+h4*29.1f))*wobbleAmp;
            const float slide=clamp((phase-.09f)/.91f,0.f,1.f);
            const float2 cellFlow=normalize(float2(center.x*.64f,1.f)),cellPerp=float2(cellFlow.y,-cellFlow.x);
            const float move=travel*(slide*slide);
            const float2 c=center+wobble*(1.f-slide*.65f)+cellFlow*move;
            const float fade=1.f-smoothstep(.85f,1.f,phase),r=grow*mix(.45f,1.f,fade);
            const float2 delta=g-c;
            const float along=dot(delta,cellFlow),across=dot(delta,cellPerp);
            const float tail=smoothstep(0.f,.002f,-along),stretch=1.f+slide*(tail*3.9f+1.34f);
            const float d=length(float2(across,along/stretch));
            const float ratio=clamp(d/max(r,.0001f),0.f,1.f);
            const float coverage=(1.f-smoothstep(.48f,1.f,ratio))*active*fade*u.water.x;
            if(coverage>cov) {
                hgt=sqrt(max(0.f,1.f-ratio*ratio));cov=coverage;dr=ratio;
                bead=normalize(float3((cellPerp*across+cellFlow*(along/stretch))/max(r,.0001f),hgt+.001f));
            }
            const float ring=abs(length(g-center)-rb*mix(.65f,1.9f,impact));
            splash=max(splash,(1.f-smoothstep(.0002f,.00075f,ring))*(1.f-smoothstep(.03f,.045f,phase))
                *active*smoothstep(.05f,.2f,u.water.y));
            const float2 wake=g-center;
            const float projected=dot(wake,cellFlow),sideDist=abs(dot(wake,cellPerp));
            const float crossWidth=rb*.65f*mix(.37f,.88f,clamp(projected/max(move,.0005f),0.f,1.f))+.00024f;
            const float inside=smoothstep(0.f,.0018f,projected)*smoothstep(0.f,.0018f,move-projected)*smoothstep(.0006f,.002f,move);
            trail=max(trail,(1.f-smoothstep(crossWidth*.3f,crossWidth,sideDist))*inside*active*fade*u.water.x);
        }
        constexpr sampler grain(coord::normalized,address::repeat,filter::linear);
        constexpr sampler screen(coord::normalized,address::clamp_to_edge,filter::linear);
        const float stream=g.x*exp(g.y*(-.64f));
        const float4 feed=detail.sample(grain,float3(stream*.94f,g.y*.41f-u.water.z*.094f,.34f),level(0.f));
        const float4 bend=detail.sample(grain,float3(stream*1.7f,g.y*.45f,.34f),level(0.f));
        const float4 riv=detail.sample(grain,float3((stream+(bend.r-.5f)*.0065f)*8.6f,(g.y-u.water.z*.63f)*.33f,.34f),level(0.f));
        const float rivMask=smoothstep(.58f,.81f,riv.r)*u.water.x*smoothstep(.36f,.69f,feed.r*.8f+feed.b*.2f)*.78f;
        const float2 mc=g/.0072f,mkey=floor(mc)+1024.f;
        const float mh1=glassHash(mkey.x*157.3f+mkey.y*419.1f),mh2=glassHash(mkey.x*311.9f+mkey.y*97.7f);
        const float mh3=glassHash(mkey.x*521.3f+mkey.y*233.5f);
        const float2 md=(fract(mc)-float2(mix(.22f,.78f,mh1),mix(.22f,.78f,mh2)))*.0072f;
        const float mr=.0009f*mix(.78f,1.22f,mh1);
        const float mdRatio=clamp(length(float2(dot(md,flow)*.6f,dot(md,perp)))/mr,0.f,1.f);
        const float mCov=(1.f-smoothstep(.76f,1.f,mdRatio))*smoothstep(.6f,.75f,mh3+(feed.r-.5f)*.53f)*u.water.x;
        if(mCov*.52f>cov) {
            hgt=sqrt(max(0.f,1.f-mdRatio*mdRatio));cov=mCov*.52f;dr=mdRatio;
            bead=normalize(float3(md/mr,hgt+.001f));
        }
        const float film=clamp(max(trail,rivMask),0.f,1.f);
        if(max(max(cov,film),splash)<=.004f) return base;
        const float2 offset=cov>.02f ? float2(-bead.x,bead.y)*.018f*hgt
            : float2(perp.x,-perp.y)*.008f*film*(riv.g*2.f-1.f);
        const float2 refrUV=clamp(uv+offset,float2(.002f),float2(.998f));
        const float4 cloud=resolved.sample(screen,refrUV,level(0.f));
        const float3 refr=scene.sample(screen,refrUV,level(0.f)).rgb*clamp(cloud.a,0.f,1.f)+max(float3(0),cloud.rgb);
        const float3 wet=mix(u.base.rgb*.3f,base,.67f);
        const float3 trails=mix(base,refr,.74f)*(1.f-film*.43f)+wet*(riv.g*.81f)*film;
        float3 result=mix(base,trails,clamp(film*mask,0.f,1.f));
        result=mix(result,refr*1.04f+wet*.22f,clamp(splash*mask*.36f,0.f,.6f));
        if(cov>.004f) {
            const float3 r=normalize(float3(-dirL.z,0,dirL.x)),up=normalize(cross(r,dirL)),out=-dirL;
            const float3 sun=glassLocal(u.sun.xyz,u),s=float3(dot(sun,r),dot(sun,up),dot(sun,out));
            const float3 front=normalize(float3(s.x,s.y,abs(s.z)+.25f));
            const float3 reflected=reflect(float3(0,0,-1),bead);
            const float direct=pow(max(dot(reflected,s),0.f),180.f);
            const float caustic=pow(max(dot(reflected,front),0.f),150.f)*.75f;
            const float spec=max(direct,caustic)*1.5f*u.conditions.z*(1.f-u.conditions.y*.9f)*smoothstep(-.05f,.04f,u.sun.y);
            const float3 zen=glassLocal(float3(0,1,0),u);
            const float3 zenT=float3(dot(zen,r),dot(zen,up),abs(dot(zen,out))+.35f);
            const float glint=pow(max(dot(reflected,normalize(zenT)),0.f),16.f)*.68f;
            const float lower=smoothstep(.05f,.78f,-bead.y)*smoothstep(.22f,.9f,dr)*.65f;
            const float fresnel=pow(1.f-clamp(bead.z,0.f,1.f),3.f);
            const float rim=1.f-smoothstep(.58f,1.f,dr)*mix(.35f,.64f,clamp(bead.y*.5f+.5f,0.f,1.f));
            const float3 drop=mix(base,refr,.74f)*.74f*rim+u.sunColor.rgb*spec+wet*(fresnel*.48f+lower)
              +mix(wet,u.top.rgb,.24f)*glint+float3(.85f,.93f,1.f)*(u.lens.z*u.conditions.y*.068f*(fresnel+.018f));
            result=mix(result,drop,clamp(cov*mask,0.f,1.f));
        }
        return result;
    }
    kernel void tailfinWindshield(constant Glass &u [[buffer(0)]],texture2d<float,access::read> image [[texture(0)]],
        texture2d<float> scene [[texture(1)]],texture2d<float,access::read> distance [[texture(2)]],
        texture2d<float> resolved [[texture(3)]],texture3d<float> detail [[texture(4)]],
        texture2d<float,access::write> out [[texture(5)]],uint2 px [[thread_position_in_grid]]) {
        const uint2 dim=uint2(out.get_width(),out.get_height());
        if(any(px>=dim)) return;
        const float4 base=image.read(px);
        if(u.water.w<=.01f || u.water.x<=.005f) {out.write(base,px);return;}
        const float2 uv=(float2(px)+.5f)/float2(dim);
        const float2 ndc=uv*float2(2,-2)+float2(-1,1);
        const float3 world=normalize(u.eyeForward.xyz+u.eyeRight.xyz*ndc.x/u.lens.x+u.eyeUp.xyz*ndc.y/u.lens.y);
        out.write(float4(windscreen(base.rgb,uv,distance.read(px).r,glassLocal(world,u),u,scene,resolved,detail),base.a),px);
    }
    """
}
#endif
