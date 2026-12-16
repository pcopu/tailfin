#if os(macOS)
import AppKit
import MetalKit
import TailfinCore

/// A short-lived inspector. No flight camera, scene history, simulation clock,
/// mutable paint state or aircraft buffer is borrowed from the active flight.
@MainActor final class HangarPreviewMetal:MTKView,MTKViewDelegate {
    private struct Frame {
        var r0,r1,r2,r3:SIMD4<Float>
        var x,y,z,origin:SIMD4<Float>
        var n0,n1,n2:SIMD4<Float>
        var key,edge,rim:SIMD4<Float>
    }

    private let plan:HangarDrawPlan,span:Double
    private let queue:MTLCommandQueue,vertices:MTLBuffer
    private let materials:[AirframePaintMetal.Draw]
    private let solid,alpha:MTLRenderPipelineState
    private let writeDepth,readDepth:MTLDepthStencilState
    private let lighting:HangarInspection.Lighting
    private var inspection=HangarInspection()
    private var failed=false
    private var dragPoint:NSPoint?
    var onFailure:(()->Void)?

    private init(model:AirframeMesh,profile:FlightAirframe,paint:(AircraftFinish,LocalSponsorArt)?,cirrus:LocalCirrusBase.InspectionAtlas?,span:Double,gpu:MTLDevice)throws {
        let plan=try HangarDrawPlan(model:model,profile:profile)
        let stream=HangarDrawPlan.vertices(for:model)
        guard (model.cirrusInspection != nil)==(cirrus != nil),cirrus==nil || paint != nil,
              HangarDrawPlan.acceptsAirframeBufferLayout,
              let lighting=HangarInspection.lighting(bounds:plan.exterior.bounds,span:span),
              let queue=gpu.makeCommandQueue(),
              let vertices=stream.withUnsafeBytes({
                  gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)
              }) else {throw AirframeMesh.Issue.geometry}
        self.plan=plan;self.span=span;self.queue=queue;self.vertices=vertices;self.lighting=lighting

        var maps=try AirframePaintMetal.draws(gpu:gpu,model:model,count:model.vertices.count)
        if let (finish,art)=paint {
            if let cirrus {
                maps=try AirframePaintMetal.cirrusInspection(gpu:gpu,model:model,finish:finish,base:cirrus,art:art,current:maps)
            } else {
                maps=try AirframePaintMetal.unbaked(gpu:gpu,model:model,finish:finish,art:art,current:maps)
            }
        }
        guard maps.count==model.surfaces.count+(model.cirrusInspection?.decals.count ?? 0),
              plan.opaque.allSatisfy({!$0.usesLocalTexture || maps[$0.surface].options.x > 0})
        else {throw AirframeMesh.Issue.format}
        materials=maps
        let lib=try gpu.makeLibrary(source:Self.shader,options:nil)
        guard let vertex=lib.makeFunction(name:"inspectVertex"),
              let fragment=lib.makeFunction(name:"inspectMaterial") else {throw AirframeMesh.Issue.format}
        func pipeline(blend:Bool)throws -> MTLRenderPipelineState {
            let d=MTLRenderPipelineDescriptor()
            d.label=blend ? "Hangar · blend":"Hangar · opaque"
            d.vertexFunction=vertex;d.fragmentFunction=fragment
            d.depthAttachmentPixelFormat = .depth32Float
            let c=d.colorAttachments[0]!
            c.pixelFormat = .bgra8Unorm_srgb; c.isBlendingEnabled=blend
            c.sourceRGBBlendFactor = .sourceAlpha; c.destinationRGBBlendFactor = .oneMinusSourceAlpha
            c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try gpu.makeRenderPipelineState(descriptor:d)
        }
        solid=try pipeline(blend:false);alpha=try pipeline(blend:true)
        let d=MTLDepthStencilDescriptor()
        d.depthCompareFunction = .lessEqual;d.isDepthWriteEnabled=true
        guard let write=gpu.makeDepthStencilState(descriptor:d) else {throw AirframeMesh.Issue.format}
        d.isDepthWriteEnabled=false
        guard let read=gpu.makeDepthStencilState(descriptor:d) else {throw AirframeMesh.Issue.format}
        writeDepth=write;readDepth=read

        super.init(frame:NSRect(x:0,y:0,width:680,height:410),device:gpu)
        colorPixelFormat = .bgra8Unorm_srgb
        depthStencilPixelFormat = .depth32Float
        clearColor = MTLClearColorMake(0.033,0.062,0.11,1)
        sampleCount=1
        isPaused=true; enableSetNeedsDisplay=true
        delegate=self
        needsDisplay=true
        setAccessibilityLabel("Local aircraft preview")
    }

    required init(coder:NSCoder) {fatalError("Use a verified local Hangar aircraft")}

    static func make(_ board:LocalHangar.Board,span:Double)throws->HangarPreviewMetal {
        try make(model:board.aircraft,profile:board.choice.aircraft,span:span,paint:board.paint.map {($0.finish,$0.art)})
    }

    static func make(model:AirframeMesh,profile:FlightAirframe,span:Double,paint:(AircraftFinish,LocalSponsorArt)?,
                     cirrus:LocalCirrusBase.InspectionAtlas?=nil)throws->HangarPreviewMetal {
        guard let gpu=MTLCreateSystemDefaultDevice() else {throw AirframeMesh.Issue.format}
        return try HangarPreviewMetal(model:model,profile:profile,paint:paint,cirrus:cirrus,span:span,gpu:gpu)
    }

    static func present(title:String,label:String,close:String,make:()throws->HangarPreviewMetal) {
        let box=NSAlert()
        box.messageText=title
        box.addButton(withTitle:close).keyEquivalent="\u{1b}"
        do {
            let preview=try make()
            let hint=NSTextField(wrappingLabelWithString:"Drag or use the arrow keys to orbit. Scroll or press + / − to zoom. Home resets the view.")
            preview.onFailure={hint.stringValue="Metal could not finish this local preview. Your selection has not changed."}
            let stack=NSStackView(views:[preview,preview.controls(),hint])
            stack.orientation = .vertical;stack.alignment = .leading;stack.spacing=7
            preview.widthAnchor.constraint(equalToConstant:680).isActive=true
            preview.heightAnchor.constraint(equalToConstant:410).isActive=true
            hint.widthAnchor.constraint(equalTo:preview.widthAnchor).isActive=true
            stack.frame.size=stack.fittingSize
            box.informativeText=label
            box.accessoryView=stack
            box.window.initialFirstResponder=preview
            _=box.runModal()
        } catch {
            box.informativeText=error.localizedDescription+" Your selection has not changed."
            _=box.runModal()
        }
    }

    private func unavailable() {
        guard !failed else {return}
        failed=true
        isHidden=true
        onFailure?()
    }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize) {}
    func draw(in view:MTKView) {
        guard !failed,
              let viewport=HangarInspection.Viewport(width:Double(drawableSize.width),height:Double(drawableSize.height)),
              let camera=inspection.camera(bounds:plan.exterior.bounds,span:span,viewport:viewport),
              let rows=camera.clipRows,
              let pass=currentRenderPassDescriptor,let drawable=currentDrawable else {return}
        guard let command=queue.makeCommandBuffer(),
              let encoder=command.makeRenderCommandEncoder(descriptor:pass) else {unavailable();return}
        let matrix=plan.exterior.sourceToStudio,normal=plan.normalRows
        func pack(_ p:SIMD3<Double>)->SIMD4<Float> {SIMD4(SIMD3<Float>(p),0)}
        var frame=Frame(r0:SIMD4<Float>(rows[0]),r1:SIMD4<Float>(rows[1]),
            r2:SIMD4<Float>(rows[2]),r3:SIMD4<Float>(rows[3]),
            x:pack(matrix.x),y:pack(matrix.y),z:pack(matrix.z),origin:pack(matrix.origin),
            n0:pack(normal[0]),n1:pack(normal[1]),n2:pack(normal[2]),
            key:pack(lighting.key),edge:pack(lighting.edge),rim:pack(lighting.rim))
        encoder.label="Hangar · verified local exterior"
        encoder.setCullMode(.none)
        encoder.setVertexBuffer(vertices,offset:0,index:0)
        encoder.setVertexBytes(&frame,length:MemoryLayout<Frame>.stride,index:1)
        encoder.setFragmentBytes(&frame,length:MemoryLayout<Frame>.stride,index:1)
        func render(_ list:[HangarDrawPlan.Draw],_ pipeline:MTLRenderPipelineState,_ depth:MTLDepthStencilState) {
            encoder.setRenderPipelineState(pipeline)
            encoder.setDepthStencilState(depth)
            for item in list {
                let m=materials[item.surface]
                var params=SIMD4(m.options.x,item.cutoff,item.opacity,item.blends ? 1:0)
                encoder.setDepthBias(item.material == .decal ? -1:0,slopeScale:0,clamp:0)
                encoder.setFragmentBytes(&params,length:MemoryLayout<SIMD4<Float>>.stride,index:2)
                encoder.setFragmentTexture(m.texture,index:0)
                encoder.setFragmentSamplerState(m.sampler,index:0)
                encoder.drawPrimitives(type:.triangle,vertexStart:item.start,vertexCount:item.count)
            }
        }
        render(plan.opaque,solid,writeDepth)
        render(plan.transparent(camera:camera),alpha,readDepth)
        encoder.endEncoding()
        command.addCompletedHandler { [weak self] result in
            if result.status == .error {
                DispatchQueue.main.async { [weak self] in self?.unavailable() }
            }
        }
        command.present(drawable);command.commit()
    }

    func controls()->NSStackView {
        let names=["Overview","Profile","Above","Tail"]
        let buttons=names.enumerated().map { i,name -> NSButton in
            let button=NSButton(title:name,target:self,action:#selector(selectPose(_:)))
            button.tag=i
            return button
        }
        let row=NSStackView(views:buttons)
        row.orientation = .horizontal;row.spacing=6
        return row
    }
    @objc private func selectPose(_ sender:NSButton) {
        let poses=HangarInspection.Preset.allCases
        guard poses.indices.contains(sender.tag) else {return}
        inspection.pose(poses[sender.tag]);needsDisplay=true
    }

    override var acceptsFirstResponder:Bool {true}
    override func mouseDown(with event:NSEvent) {
        window?.makeFirstResponder(self)
        dragPoint=event.locationInWindow
    }
    override func mouseDragged(with event:NSEvent) {
        let point=event.locationInWindow
        defer {dragPoint=point}
        guard let previous=dragPoint else {return}
        // AppKit window points use a bottom origin, the browser canvas a top origin.
        inspection.orbit(dx:Double(point.x-previous.x),dy:Double(previous.y-point.y));needsDisplay=true
    }
    override func mouseUp(with event:NSEvent) {dragPoint=nil}
    override func magnify(with event:NSEvent) {
        inspection.magnify(exp(Double(event.magnification)));needsDisplay=true
    }
    override func scrollWheel(with event:NSEvent) {
        let flags=event.modifierFlags
        if inspection.wheel(deltaY:-Double(event.scrollingDeltaY),control:flags.contains(.control),command:flags.contains(.command)) {needsDisplay=true}
        else {super.scrollWheel(with:event)}
    }
    override func keyDown(with event:NSEvent) {
        let flags=event.modifierFlags
        let known:[UInt16:String]=[123:"ArrowLeft",124:"ArrowRight",126:"ArrowUp",125:"ArrowDown",115:"Home"]
        if let key=known[event.keyCode] ?? event.charactersIgnoringModifiers,
           inspection.key(key,command:flags.contains(.command),control:flags.contains(.control),option:flags.contains(.option)) {needsDisplay=true}
        else {super.keyDown(with:event)}
    }

    // The existing embedded GLB base-color texture/sampler path is used here.
    // The studio deliberately avoids the rendering dependencies of the full
    // flight scene. It does not claim Three's environment BRDF or shadow map.
    static let shader="""
    #include <metal_stdlib>
    using namespace metal;
    struct AircraftVertex {float3 position,normal;float4 color;float2 uv;float localY;float4 cockpitLocal,cockpitNormal,cockpitTangent;};
    struct Frame {float4 r0,r1,r2,r3,x,y,z,origin,n0,n1,n2,key,edge,rim;};
    struct Raster {float4 p [[position]];float3 n;float4 base;float2 uv;};
    vertex Raster inspectVertex(uint id [[vertex_id]],const device AircraftVertex *v [[buffer(0)]],constant Frame& f [[buffer(1)]]) {
      const AircraftVertex a=v[id];
      const float3 p=f.x.xyz*a.position.x+f.y.xyz*a.position.y+f.z.xyz*a.position.z+f.origin.xyz;
      const float4 q=float4(p,1.f);
      const float3 n=float3(dot(a.normal,f.n0.xyz),dot(a.normal,f.n1.xyz),dot(a.normal,f.n2.xyz));
      return {float4(dot(f.r0,q),dot(f.r1,q),dot(f.r2,q),dot(f.r3,q)),n,a.color,a.uv};
    }
    fragment float4 inspectMaterial(Raster r [[stage_in]],constant Frame& f [[buffer(1)]],
                                    constant float4& flags [[buffer(2)]],
                                    texture2d<float> base [[texture(0)]],sampler smp [[sampler(0)]], bool front [[front_facing]]) {
      const float4 texel=flags.x>0.5f ? base.sample(smp,r.uv) : float4(1.f);
      const float4 material=r.base*texel;
      if(flags.y>=0.f && material.a<flags.y) discard_fragment();
      const float3 n=normalize(r.n)*(front ? 1.f : -1.f);
      const float3 ambient=mix(float3(.31f,.39f,.52f),float3(.64f,.70f,.79f),clamp(n.y*.5f+.5f,0.f,1.f));
      const float3 illumination=ambient+float3(1.f,.91f,.74f)*(.52f*max(0.f,dot(n,normalize(f.key.xyz))))
                                      +float3(.60f,.79f,1.f)*(.26f*max(0.f,dot(n,normalize(f.edge.xyz))))
                                      +float3(1.f,.72f,.45f)*(.13f*max(0.f,dot(n,normalize(f.rim.xyz))));
      return float4(clamp(material.rgb*illumination,0.f,1.f),flags.w>0.5f ? clamp(material.a*flags.z,0.f,1.f) : 1.f);
    }
    """
}
#endif
