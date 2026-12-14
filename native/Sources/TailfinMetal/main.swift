import Foundation
import TailfinCore

if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--check-terrain" {
    do {
        let grid = try OfflineTerrain.load(directory:URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true))
        print("Validated \(grid.count) × \(grid.count) mesh; center \(grid.height(at:.zero) ?? .nan) m.")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

#if os(macOS)
import AppKit
import MetalKit
import simd

private enum Scene {
    // A first-party offline test landscape, not Tailfin Earth imagery.
    static func height(_ x: Double, _ z: Double) -> Double {
        1900 + 710 * sin(x / 1750) * cos(z / 2400)
            + 310 * cos((x + z) / 880) + 145 * sin((x - z) / 410)
    }
    static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Pose { float4 eye; float4 forward; float4 right; float4 up; float4 lens; float4 grid; float4 sun; };
    struct Surface { float4 position [[position]]; float3 world; };
    float elevation(float2 p) {
        return 1900 + 710*sin(p.x/1750)*cos(p.y/2400)
            +310*cos((p.x+p.y)/880)+145*sin((p.x-p.y)/410);
    }
    vertex Surface terrain(uint v [[vertex_id]], constant Pose &p [[buffer(0)]],
                           device const float *samples [[buffer(1)]]) {
        const uint tiles=p.grid.w > 0 ? uint(p.grid.w) - 1 : 160;
        constexpr uint2 corner[6] = {uint2(0,0),uint2(1,0),uint2(1,1),
                                      uint2(0,0),uint2(1,1),uint2(0,1)};
        uint cell=v/6;
        float2 xz=(float2(cell%tiles,cell/tiles)+float2(corner[v%6])-80)*320
                  + floor(p.eye.xz/320)*320;
        uint2 ij=uint2(cell%tiles,cell/tiles)+corner[v%6];
        float h=elevation(xz);
        if (p.grid.w > 0) {
            xz = p.grid.xy + float2(ij)*p.grid.z;
            h = samples[ij.y*uint(p.grid.w)+ij.x];
        }
        float3 world=float3(xz.x,h,xz.y);
        float3 d=world-p.eye.xyz;
        float z=dot(d,p.forward.xyz);
        float4 position=float4(dot(d,p.right.xyz)*p.lens.x, dot(d,p.up.xyz)*p.lens.y,
                              (z-10.0f)*1.0002f,z);
        return {position,world};
    }
    fragment half4 landscape(Surface s [[stage_in]], constant Pose &p [[buffer(0)]]) {
        float3 n=normalize(cross(dfdx(s.world),dfdy(s.world)));
        n*= n.y < 0 ? -1 : 1;
        float light=.38f+.62f*max(0.0f,dot(n,p.sun.xyz)*p.sun.w);
        float3 grass=mix(float3(.16,.29,.15),float3(.53,.48,.40),
                         smoothstep(1600.0f,2800.0f,s.world.y));
        float f=1-exp(-length(s.world-p.eye.xyz)*p.lens.z);
        return half4(half3(mix(grass*light,p.lens.www*float3(.45,.62,.79),f)),1);
    }
    """
}

@MainActor
private final class FlightView: MTKView, MTKViewDelegate {
    private struct Uniforms {
        var eye, forward, right, up, lens, grid, sun: SIMD4<Float>
    }
    private var pipeline: MTLRenderPipelineState?
    private var depth: MTLDepthStencilState?
    private var queue: MTLCommandQueue?
    private var samples: MTLBuffer?
    private let mesh: GroundMesh?
    private var keys = Set<UInt16>()
    private var last: TimeInterval?
    private var elapsed = 0.0
    private var weather = Weather.skyClear
    private var daylight = Daylight.midday
    private var camera = CameraInput()
    private let hud = NSTextField(labelWithString: "")
    private var flight: FixedWing
    override var acceptsFirstResponder: Bool { true }

    init(gpu: MTLDevice, mesh: GroundMesh? = nil) throws {
        self.mesh = mesh
        flight = FixedWing(tuning:Fleet.lightCruise,position: SIMD3(0,5000,0),yaw:0,altitude:5000)
        super.init(frame: .zero, device: gpu)
        colorPixelFormat = .bgra8Unorm
        depthStencilPixelFormat = .depth32Float
        queue = gpu.makeCommandQueue()
        let heights = mesh?.heights ?? [0]
        samples = heights.withUnsafeBytes {
            gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)
        }
        guard samples != nil else { throw NSError(domain:"TailfinMetal",code:2) }
        let lib = try gpu.makeLibrary(source: Scene.shader, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = lib.makeFunction(name:"terrain")
        descriptor.fragmentFunction = lib.makeFunction(name:"landscape")
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        descriptor.depthAttachmentPixelFormat = depthStencilPixelFormat
        pipeline = try gpu.makeRenderPipelineState(descriptor: descriptor)
        let ds = MTLDepthStencilDescriptor()
        ds.depthCompareFunction = .less
        ds.isDepthWriteEnabled = true
        depth = gpu.makeDepthStencilState(descriptor: ds)
        hud.font = .monospacedSystemFont(ofSize: 13, weight:.medium)
        hud.textColor = .white
        hud.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hud)
        NSLayoutConstraint.activate([hud.leadingAnchor.constraint(equalTo:leadingAnchor,constant:16),
                                     hud.topAnchor.constraint(equalTo:topAnchor,constant:16)])
        preferredFramesPerSecond = 60
        delegate = self
    }

    required init(coder: NSCoder) { fatalError("Use init(gpu:)") }
    override func keyDown(with event: NSEvent) {
        keys.insert(event.keyCode)
        guard !event.isARepeat else { return }
        switch event.keyCode {
        case 18: camera.select(.chase)
        case 19: camera.select(.cockpit,cockpitPitchDegrees:-4.5)
        case 35: flight.setAutopilot(!flight.autopilot)
        case 5: flight.setFlaps(flight.flapsTarget >= 1 ? 0 : flight.flapsTarget + 0.5)
        case 17:
            let a = Daylight.allCases
            daylight = a[(a.firstIndex(of:daylight)! + 1) % a.count]
        case 46:
            let a = Weather.allCases
            weather = a[(a.firstIndex(of:weather)! + 1) % a.count]
        default: break
        }
    }
    override func mouseDragged(with event: NSEvent) {
        camera.drag(horizontal:event.deltaX,vertical:event.deltaY)
    }
    override func scrollWheel(with event: NSEvent) { camera.scroll(event.scrollingDeltaY) }
    override func keyUp(with event: NSEvent) { keys.remove(event.keyCode) }
    override func resignFirstResponder() -> Bool { keys.removeAll(); return super.resignFirstResponder() }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let samples, let drawable = currentDrawable, let pass = currentRenderPassDescriptor,
              let pipeline, let queue, let command = queue.makeCommandBuffer() else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(0.05, max(0, now - (last ?? now)))
        last = now
        elapsed += dt
        func axis(_ positive: UInt16,_ negative: UInt16) -> Double {
            (keys.contains(positive) ? 1 : 0) - (keys.contains(negative) ? 1 : 0)
        }
        flight.step(.init(dt:dt,elapsed:elapsed,weather:weather,roll:axis(2,0),
                          rudder:axis(14,12),throttle:axis(13,1),level:keys.contains(37)),
                    ground:{ [mesh] x,z in mesh?.height(at:SIMD2(x,z)) ?? (mesh == nil ? Scene.height(x,z) : 0) },
                    surroundingPeak:{ [mesh] x,z,yaw in
            (0...8).map { i in
                let d = Double(i) * 1400
                let p=SIMD2(x-sin(yaw)*d,z-cos(yaw)*d)
                return mesh?.height(at:p) ?? (mesh == nil ? Scene.height(p.x,p.y) : 0)
            }.max() ?? 0
        })
        let cockpit = camera.mode == .cockpit
        let y=Float(flight.yaw + (cockpit ? camera.cockpitYaw : camera.orbitYaw))
        let pitch=Float(flight.pitch + (cockpit ? camera.cockpitPitch : -0.14-camera.orbitPitch))
        let b=Float(flight.bank*(cockpit ? 1 : 0.26))
        let forward=SIMD3<Float>(-sin(y)*cos(pitch),sin(pitch),-cos(y)*cos(pitch))
        let r=SIMD3<Float>(cos(y),0,-sin(y))
        let u=simd_cross(r,forward)
        let right=r*cos(b)-u*sin(b)
        let up=u*cos(b)+r*sin(b)
        let body=SIMD3<Float>(Float(flight.position.x),Float(flight.position.y),Float(flight.position.z))
        let eye=cockpit ? body+up*1.2 : body-forward*Float(14.2*camera.zoom)-right*5.6+up*3.05
        let aspect=Float(drawableSize.width/max(1,drawableSize.height))
        let projection: Float = 1/tan((cockpit ? 60 : 46)*Float.pi/360)
        let style = weather.style
        let haze = Float(style.aerialExtinction)
        let tint = Float(max(0.18,0.5+0.5*daylight.direction.y) * (1-style.stormDarkening*0.4))
        let sun = SIMD4(Float(daylight.direction.x),Float(daylight.direction.y),Float(daylight.direction.z),
                        Float(style.sunVisibility*style.sunIntensityScale*max(0,daylight.direction.y)))
        let grid = mesh.map { SIMD4(Float($0.origin.x),Float($0.origin.y),Float($0.spacing),Float($0.count)) } ?? .zero
        var uniform=Uniforms(eye:SIMD4(eye,0),forward:SIMD4(forward,0),right:SIMD4(right,0),
            up:SIMD4(up,0),lens:SIMD4(projection/max(0.1,aspect),projection,haze,tint),grid:grid,sun:sun)
        pass.colorAttachments[0].clearColor = MTLClearColor(red:0.45*Double(tint),green:0.62*Double(tint),blue:0.79*Double(tint),alpha:1)
        guard let encoder=command.makeRenderCommandEncoder(descriptor:pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depth)
        encoder.setVertexBytes(&uniform,length:MemoryLayout<Uniforms>.stride,index:0)
        encoder.setVertexBuffer(samples,offset:0,index:1)
        encoder.setFragmentBytes(&uniform,length:MemoryLayout<Uniforms>.stride,index:0)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:(mesh.map { ($0.count-1)*($0.count-1) } ?? (160*160))*6)
        encoder.endEncoding()
        command.present(drawable)
        command.commit()
        let outside = mesh.map { $0.height(at:SIMD2(flight.position.x,flight.position.z)) == nil } ?? false
        let coverage = outside ? "\nOutside local terrain coverage" : ""
        hud.stringValue="\(Int(flight.position.y)) m  ·  \(Int(flight.engine.speedMps*1.94384449)) kt  ·  AP \(flight.autopilot ? "ON" : "OFF")  ·  \(weather.rawValue)\nA/D bank · W/S throttle · Q/E rudder · G flaps · P autopilot · M weather · T day/night · 1/2 cameras · drag look\(coverage)"
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            guard let gpu = MTLCreateSystemDefaultDevice() else { throw NSError(domain:"TailfinMetal",code:1) }
            let args = Array(CommandLine.arguments.dropFirst())
            let terrain: GroundMesh?
            if args.isEmpty { terrain = nil }
            else if args.count == 2 && args[0] == "--terrain" {
                terrain = try OfflineTerrain.load(directory:URL(fileURLWithPath:args[1],isDirectory:true))
            } else { throw NSError(domain:"TailfinMetal: use --terrain DIRECTORY",code:3) }
            let view = try FlightView(gpu:gpu,mesh:terrain)
            let win = NSWindow(contentRect:NSRect(x:0,y:0,width:1000,height:650),
                               styleMask:[.titled,.closable,.resizable,.miniaturizable],
                               backing:.buffered,defer:false)
            win.title = terrain == nil ? "Tailfin Metal · Procedural development scene" : "Tailfin Metal · Local elevation tiles"
            win.contentView = view
            win.center()
            win.makeKeyAndOrderFront(nil)
            win.makeFirstResponder(view)
            window = win
            NSApp.activate()
        } catch {
            NSAlert(error:error).runModal()
            NSApp.terminate(nil)
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()
#else
FileHandle.standardError.write(Data("TailfinMetal requires macOS and Metal. Use TailfinReplay for the portable core.\n".utf8))
#endif
