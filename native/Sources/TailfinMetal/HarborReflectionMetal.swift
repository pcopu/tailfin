#if os(macOS)
import Foundation
import Metal
import simd
import TailfinCore

@MainActor final class HarborReflectionMetal {
    enum Issue:LocalizedError {
        case priorCloud
        var errorDescription:String? {"The due covered harbor mirror has no completed earlier cloud-light cache. Supply a take with an admitted prior bake before this wet cloudy view."}
    }
    struct Irradiance {
        var sun,sky,horizon,flash,thermal:SIMD4<Float>
        init(palette:SkyLighting,sunScale:Double,flash:Double) {
            sun=SIMD4(SIMD3<Float>(palette.sun*sunScale),0)
            sky=SIMD4(SIMD3<Float>(palette.mid),0)
            horizon=SIMD4(SIMD3<Float>(palette.horizon),0)
            self.flash=SIMD4(0,0,0,Float(flash));thermal = .zero
        }
    }
    struct Photos {
        var bounds:TerrainCascadeMetal.Placement
        let mid,detail:MTLTexture
    }
    struct SunAtlas {
        var params:CityShadowMetal.Params
        let atlas:MTLTexture
    }
    struct Cloud {
        var params:CloudSurfaceShadowMetal.Uniforms
        let near,far:MTLTexture
        let hasPrior:Bool
    }
    struct View {
        var matrix:simd_float4x4
        var state:SIMD4<Float>
    }
    struct Indexed {
        let cut:Int
        let vertices:MTLBuffer?
        let count:Int
        let restY:Bool
    }
    private enum Geometry:Equatable {case live(UInt64,Range<Int>?), indexed(Int,Bool)}
    private let target,depth:MTLTexture
    private let vertices:MTLBuffer?
    private var previousGeometry:Geometry?
    private let count:Int,sourceIrradiance,sourcePhotography,sourceSolar,sourceAerial,sourceCloud:Bool
    private let pipeline:MTLRenderPipelineState
    private let depthState:MTLDepthStencilState
    private var timing=LocalHarbor.Timing(),last=matrix_identity_float4x4
    private var serial:UInt64=0
    private(set) var available=false
    var texture:MTLTexture {target}

    init(gpu:MTLDevice,scene:LocalHarbor?,sourceIrradiance:Bool=false,sourcePhotography:Bool=false,sourceSolar:Bool=false,sourceAerial:Bool=false,sourceCloud:Bool=false,sourceCustom:Bool=false)throws {
        guard (!sourceIrradiance || scene==nil),(!sourcePhotography || sourceIrradiance),(!(sourceSolar || sourceAerial) || sourcePhotography),(!sourceCloud || sourceSolar),(!sourceCustom || sourcePhotography)
        else {throw CloudRenderGraph.Issue.layout}
        self.sourceIrradiance=sourceIrradiance;self.sourcePhotography=sourcePhotography;self.sourceSolar=sourceSolar;self.sourceAerial=sourceAerial;self.sourceCloud=sourceCloud
        func texture(_ format:MTLPixelFormat, sampled:Bool)throws ->MTLTexture {
            let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:896,height:504,mipmapped:false)
            d.storageMode = .private;d.usage=sampled ? [.renderTarget,.shaderRead] : [.renderTarget]
            guard let t=gpu.makeTexture(descriptor:d) else {throw CloudRenderGraph.Issue.texture}
            return t
        }
        target=try texture(.rgba16Float,sampled:true);depth=try texture(.depth32Float,sampled:false)
        count=scene?.vertices.count ?? 0
        if let scene {
            let buffer=scene.vertices.withUnsafeBytes {
                gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)
            }
            guard let buffer else {throw CloudRenderGraph.Issue.texture}
            vertices=buffer
        } else {vertices=nil}
        let lightSource=sourceIrradiance ? "\n#define TAILFIN_COVERED_CITY_LIGHT 1\n":""
        let photoSource=sourcePhotography ?
            "\n#define TAILFIN_COVERED_CITY_ROOF 1\n#define TAILFIN_COVERED_CITY_STREET 1\n"+CityFacadeReflectionMetal.source+"\n":""
        let solarSource=sourceSolar ?
            "\n#define TAILFIN_COVERED_HARBOR_SOLAR 1\n"+CityShadowMetal.receiver:""
        let aerialSource=sourceAerial ?
            "\n#define TAILFIN_COVERED_HARBOR_AERIAL 1\n"+TerrainAerialMetal.math+"\n":""
        let customSource=sourceCustom ? "\n#define TAILFIN_COVERED_CITY_CUSTOM 1\n":""
        let cloudSource=sourceCloud ? CloudSurfaceShadowMetal.source:CloudSurfaceShadowMetal.disabled
        let lib=try gpu.makeLibrary(source:Self.source+(scene==nil ? lightSource+photoSource+solarSource+aerialSource+customSource+"\n"+cloudSource+"\n"+VectorFacadeMetal.code+Self.citySource:""),options:nil)
        let p=MTLRenderPipelineDescriptor()
        p.vertexFunction=lib.makeFunction(name:scene==nil ? "cityHarborVertex":"harborVertex")
        p.fragmentFunction=lib.makeFunction(name:scene==nil ? "cityHarborFragment":"harborFragment")
        p.colorAttachments[0].pixelFormat = .rgba16Float;p.depthAttachmentPixelFormat = .depth32Float
        pipeline=try gpu.makeRenderPipelineState(descriptor:p)
        let d=MTLDepthStencilDescriptor();d.depthCompareFunction = .greaterEqual;d.isDepthWriteEnabled=true
        guard let sample=gpu.makeDepthStencilState(descriptor:d) else {throw CloudRenderGraph.Issue.pipeline};depthState=sample
    }
    private static func matrix(_ camera:NativeCloudCamera)->simd_float4x4 {
        let t=camera.viewProjection
        return simd_float4x4(columns:(SIMD4<Float>(t.c0),SIMD4<Float>(t.c1),SIMD4<Float>(t.c2),SIMD4<Float>(t.c3)))
    }
    func invalidate() {serial &+= 1;timing.invalidate();available=false}
    func encode(_ command:MTLCommandBuffer,camera:NativeCloudCamera,elapsed:Double,fov:Double,aspect:Double,
                visible:Bool,surface:SurfaceMetal?=nil,surfaceDraw:Range<Int>?=nil,indexed:Indexed?=nil,sun:SIMD3<Float> = SIMD3(0,1,0),
                irradiance:Irradiance?=nil,photos:Photos?=nil,solar:SunAtlas?=nil,aerial:SkyRadiance.Input?=nil,cloud:Cloud?=nil)throws -> View {
        let dynamic=vertices==nil
        guard sourceIrradiance==(irradiance != nil),sourcePhotography==(photos != nil),sourceSolar==(solar != nil),sourceAerial==(aerial != nil),sourceCloud==(cloud != nil),
              aerial.map({$0.camera==camera.eye}) ?? true,
              solar.map({$0.atlas.pixelFormat == .r16Float && $0.atlas.width==Int(CityShadowProjection.pixels) &&
                  $0.atlas.height==Int(CityShadowProjection.pixels) && $0.atlas.mipmapLevelCount==1}) ?? true,
              !sourceIrradiance || (dynamic && indexed != nil),
              surfaceDraw.map({range in
                  dynamic && indexed==nil && surface.map {range.lowerBound>=0 && range.lowerBound%3==0 &&
                      range.upperBound<=$0.snapshot.buildings.count && range.count%3==0}==true
              }) ?? true
        else {throw CloudRenderGraph.Issue.layout}
        if dynamic {
            let key=indexed.map {Geometry.indexed($0.cut,$0.restY)} ?? surface.map {Geometry.live($0.snapshot.generation,surfaceDraw)}
            if previousGeometry != key {invalidate();previousGeometry=key}
        }
        // An admitted empty indexed cut cannot borrow the live or previous city's geometry.
        let buffer=vertices ?? (indexed == nil ? surface?.buildingVertices:indexed?.vertices)
        let vertexStart=surfaceDraw?.lowerBound ?? 0
        let vertexCount=dynamic ? (indexed?.count ?? surfaceDraw?.count ?? surface?.snapshot.buildings.count ?? 0):count
        let active=visible && camera.eye.y<9600 && buffer != nil && vertexCount>0
        let fresh=timing.plan(elapsed:elapsed,height:camera.eye.y,fov:fov,aspect:aspect,visible:visible,geometry:vertexCount>0)
        if !active {invalidate();return View(matrix:last,state:.zero)}
        if !fresh {return View(matrix:last,state:SIMD4(available ? 1 : 0,0,0,0))}
        if let cloud {
            guard cloud.near.textureType == .type3D,cloud.far.textureType == .type3D,
                  !cloud.hasPrior || (cloud.near.width==CloudCascade.Layout.near.side &&
                      cloud.near.height==CloudCascade.Layout.near.side && cloud.near.depth==CloudCascade.Layout.near.layers &&
                      cloud.far.width==CloudCascade.Layout.far.side && cloud.far.height==CloudCascade.Layout.far.side &&
                      cloud.far.depth==CloudCascade.Layout.far.layers)
            else {throw CloudRenderGraph.Issue.layout}
            guard CloudSurfaceShadowMetal.admitsHarborRead(due:fresh,cloudy:cloud.params.solarActive.w>0.5,completedPrior:cloud.hasPrior)
            else {throw Issue.priorCloud}
        }
        let p=MTLRenderPassDescriptor()
        p.colorAttachments[0].texture=target;p.colorAttachments[0].loadAction = .clear
        p.colorAttachments[0].storeAction = .store;p.colorAttachments[0].clearColor=MTLClearColorMake(0,0,0,0)
        p.depthAttachment.texture=depth;p.depthAttachment.loadAction = .clear
        p.depthAttachment.storeAction = .dontCare;p.depthAttachment.clearDepth=0
        available=false
        guard let e=command.makeRenderCommandEncoder(descriptor:p) else {throw CloudRenderGraph.Issue.encoder}
        let mirror=LocalHarbor.mirror(camera),transform=Self.matrix(mirror)
        var uniform=transform
        e.setRenderPipelineState(pipeline);e.setDepthStencilState(depthState)
        e.setVertexBuffer(buffer,offset:0,index:0)
        e.setVertexBytes(&uniform,length:MemoryLayout<simd_float4x4>.stride,index:1)
        if dynamic {
            var eye=SIMD4(Float(camera.eye.x),Float(camera.eye.z),indexed?.restY==true ? 1:0,0),light=SIMD4(sun,0)
            e.setVertexBytes(&eye,length:MemoryLayout<SIMD4<Float>>.stride,index:2)
            e.setFragmentBytes(&light,length:MemoryLayout<SIMD4<Float>>.stride,index:0)
            if var irradiance {
                e.setFragmentBytes(&irradiance,length:MemoryLayout<Irradiance>.stride,index:13)
            }
            if var cloud {
                e.setFragmentBytes(&cloud.params,length:MemoryLayout<CloudSurfaceShadowMetal.Uniforms>.stride,index:11)
                e.setFragmentTexture(cloud.near,index:16)
                e.setFragmentTexture(cloud.far,index:17)
            }
            if let aerial {TerrainAerialMetal.bind(e,sky:aerial)}
            if var solar {
                e.setFragmentBytes(&solar.params,length:MemoryLayout<CityShadowMetal.Params>.stride,index:10)
                e.setFragmentTexture(solar.atlas,index:15)
            }
            if var photos {
                var mirroredEye=SIMD4(SIMD3<Float>(mirror.eye),0)
                e.setFragmentBytes(&mirroredEye,length:MemoryLayout<SIMD4<Float>>.stride,index:2)
                e.setFragmentBytes(&photos.bounds,length:MemoryLayout<TerrainCascadeMetal.Placement>.stride,index:5)
                e.setFragmentTexture(photos.mid,index:19)
                e.setFragmentTexture(photos.detail,index:20)
            }
        }
        e.drawPrimitives(type:.triangle,vertexStart:vertexStart,vertexCount:vertexCount)
        e.endEncoding()
        serial &+= 1;let ticket=serial
        command.addCompletedHandler { [weak self] result in
            let ok=result.status == .completed
            Task { @MainActor [weak self] in
                guard let self,self.serial==ticket else {return}
                if ok {
                    self.timing.commit(elapsed:elapsed,fov:fov,aspect:aspect)
                    self.last=transform;self.available=true
                } else {self.invalidate()}
            }
        }
        return View(matrix:transform,state:SIMD4(1,0,0,0))
    }

    private static let source="""
    #include <metal_stdlib>
    using namespace metal;
    struct Input {float4 point,color;};
    struct Pixel {float4 position [[position]];float4 color;};
    vertex Pixel harborVertex(uint i [[vertex_id]],device const Input *geometry [[buffer(0)]],
                              constant float4x4 &view [[buffer(1)]]) {
        return {view*geometry[i].point,geometry[i].color};
    }
    fragment half4 harborFragment(Pixel p [[stage_in]]) {return half4(p.color);}
    """
    private static let citySource="""

    struct CityReflectionVertex {float4 point, normal, material, site;};
    struct CityReflectionPixel {float4 position [[position]];float3 local, normal, world;float4 paint [[flat]];float2 site [[flat]];};
    vertex CityReflectionPixel cityHarborVertex(uint i [[vertex_id]],device const CityReflectionVertex *geometry [[buffer(0)]],
            constant float4x4 &view [[buffer(1)]],constant float4 &eye [[buffer(2)]]) {
        const CityReflectionVertex g=geometry[i];
        float4 point=g.point;
        // The .w slot carries material height only for the covered variant.
        if(eye.z>.5f) point.w=1.f;
        const float materialY=eye.z>.5f ? g.point.w:g.point.y-g.material.y;
        const float2 delta=point.xz-eye.xy;
        point.y-=dot(delta,delta)/(2.f*6371000.f);
        return {view*point,float3(g.point.x-g.site.x,materialY,g.point.z-g.site.y),g.normal.xyz,point.xyz,g.material,g.site.zw};
    }
    fragment half4 cityHarborFragment(CityReflectionPixel p [[stage_in]],constant float4 &sun [[buffer(0)]]
    #ifdef TAILFIN_COVERED_CITY_LIGHT
        ,constant CoveredCityLight &mirrorLight [[buffer(13)]]
    #endif
    #ifdef TAILFIN_COVERED_CITY_ROOF
        ,constant float4 &mirroredEye [[buffer(2)]],constant CoveredCityRoof &mirrorRoof [[buffer(5)]],
         texture2d<float> mirrorMid [[texture(19)]],texture2d<float> mirrorDetail [[texture(20)]]
    #endif
    #ifdef TAILFIN_COVERED_HARBOR_SOLAR
        ,constant CityShadowParams &mirrorSolar [[buffer(10)]],texture2d<float> mirrorCityAtlas [[texture(15)]]
    #endif
    #ifdef TAILFIN_COVERED_HARBOR_AERIAL
        ,constant TerrainAerial &mirrorAerial [[buffer(17)]]
    #endif
      CLOUD_SURFACE_SHADOW_ARGS
    ) {
        const float3 n=normalize(p.normal);
        float3 light=float3(.35);
        // Exact covered tower material needs the original reflected photos.
        // Keep the prior simple landmark tint if that independent arm is off.
    #ifdef TAILFIN_COVERED_CITY_CUSTOM
        const bool material=p.paint.z>=2.f;
    #else
        const bool material=p.paint.z>=2.f && p.paint.z!=5.f;
    #endif
        if(p.paint.z==1 || !material && p.paint.z==5.f) light=pow(city_paint(p.paint.x),float3(2.2f))*(.42f+.58f*max(0.f,dot(n,sun.xyz)));
    #ifdef TAILFIN_COVERED_HARBOR_SOLAR
        const float directOcclusion=cityShadowAmount(p.world,mirrorSolar,mirrorCityAtlas)*clamp(CLOUD_DIRECT_SUN(p.world),.2f,1.f);
    #else
        const float directOcclusion=1.f;
    #endif
        if(material) light=city_facade(p.local,n,p.paint,p.site,sun.xyz,directOcclusion
        #ifdef TAILFIN_COVERED_CITY_LIGHT
            ,mirrorLight
        #endif
        #ifdef TAILFIN_COVERED_CITY_ROOF
            ,p.world,mirroredEye.xyz,mirrorRoof,mirrorMid,mirrorDetail
        #endif
        );
    #ifdef TAILFIN_COVERED_HARBOR_AERIAL
        return half4(half3(terrainAerial(light,p.world,mirrorAerial,0.f)),1);
    #else
        return half4(half3(light),1);
    #endif
    }
    """
}
#endif
