import Foundation
import TailfinCore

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
    struct Pose { float4 eye; float4 forward; float4 right; float4 up; float4 lens; };
    struct Surface { float4 position [[position]]; float3 world; };
    float elevation(float2 p) {
        return 1900 + 710*sin(p.x/1750)*cos(p.y/2400)
            +310*cos((p.x+p.y)/880)+145*sin((p.x-p.y)/410);
    }
    vertex Surface terrain(uint v [[vertex_id]], constant Pose &p [[buffer(0)]]) {
        const uint tiles=160;
        constexpr uint2 corner[6] = {uint2(0,0),uint2(1,0),uint2(1,1),
                                      uint2(0,0),uint2(1,1),uint2(0,1)};
        uint cell=v/6;
        float2 xz=(float2(cell%tiles,cell/tiles)+float2(corner[v%6])-80)*320
                  + floor(p.eye.xz/320)*320;
        float3 world=float3(xz.x,elevation(xz),xz.y);
        float3 d=world-p.eye.xyz;
        float z=dot(d,p.forward.xyz);
        float4 position=float4(dot(d,p.right.xyz)*p.lens.x, dot(d,p.up.xyz)*p.lens.y,
                              (z-10.0f)*1.0002f,z);
        return {position,world};
    }
    fragment half4 landscape(Surface s [[stage_in]], constant Pose &p [[buffer(0)]]) {
        float3 n=normalize(cross(dfdx(s.world),dfdy(s.world)));
        n*= n.y < 0 ? -1 : 1;
        float light=.38f+.62f*max(0.0f,dot(n,normalize(float3(.4,.8,-.3))));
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
        var eye, forward, right, up, lens: SIMD4<Float>
    }
    private var pipeline: MTLRenderPipelineState?
    private var depth: MTLDepthStencilState?
    private var queue: MTLCommandQueue?
    private var keys = Set<UInt16>()
    private var last: TimeInterval?
    private var elapsed = 0.0
    private var weather = Weather.skyClear
    private let hud = NSTextField(labelWithString: "")
    private var flight: FixedWing
    override var acceptsFirstResponder: Bool { true }

    init(gpu: MTLDevice) throws {
        let propulsion = PropulsionProfile(clean: .init(min:110,cruise:180,max:260),
            fullFlaps: .init(min:90,cruise:135,max:175),
            rpm: .init(initial:1600,minimum:700,maximum:2800,base:800,throttleGain:1400,climbGain:300,speedGain:1.7),
            idle:0.24,throttleRange:0.75,speedResponse:1.9)
        let tuning = FixedWingTuning(propulsion:propulsion,lateral:.init(rate:45,acceleration:96,bank:36,pedal:7,
            autopilot:21,ramp:0.8,gain:3.4,lag:0.3),pitch:.path(trim:0),turbulence:1)
        flight = FixedWing(tuning:tuning,position: SIMD3(0,5000,0),yaw:0,altitude:5000)
        super.init(frame: .zero, device: gpu)
        colorPixelFormat = .bgra8Unorm
        depthStencilPixelFormat = .depth32Float
        queue = gpu.makeCommandQueue()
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
        case 35: flight.setAutopilot(!flight.autopilot)
        case 5: flight.setFlaps(flight.flapsTarget >= 1 ? 0 : flight.flapsTarget + 0.5)
        case 46:
            let a = Weather.allCases
            weather = a[(a.firstIndex(of:weather)! + 1) % a.count]
        default: break
        }
    }
    override func keyUp(with event: NSEvent) { keys.remove(event.keyCode) }
    override func resignFirstResponder() -> Bool { keys.removeAll(); return super.resignFirstResponder() }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let drawable = currentDrawable, let pass = currentRenderPassDescriptor,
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
                    ground:Scene.height, surroundingPeak:{x,z,yaw in
            (0...8).map { i in
                let d = Double(i) * 1400
                return Scene.height(x-sin(yaw)*d,z-cos(yaw)*d)
            }.max() ?? 0
        })
        let y=Float(flight.yaw), pitch=Float(flight.pitch)-0.14, b=Float(flight.bank)
        let forward=SIMD3<Float>(-sin(y)*cos(pitch),sin(pitch),-cos(y)*cos(pitch))
        let r=SIMD3<Float>(cos(y),0,-sin(y))
        let u=simd_cross(r,forward)
        let right=r*cos(b)-u*sin(b)
        let up=u*cos(b)+r*sin(b)
        let eye=SIMD3<Float>(Float(flight.position.x),Float(flight.position.y),Float(flight.position.z))
        let aspect=Float(drawableSize.width/max(1,drawableSize.height))
        let haze: Float=0.000025+Float(weather.turbulenceScale)*0.00004
        let tint: Float=weather == .imcStorm ? 0.66 : 1
        var uniform=Uniforms(eye:SIMD4(eye,0),forward:SIMD4(forward,0),right:SIMD4(right,0),
            up:SIMD4(up,0),lens:SIMD4(1.3/max(0.1,aspect),1.3,haze,tint))
        pass.colorAttachments[0].clearColor = MTLClearColor(red:0.45*Double(tint),green:0.62*Double(tint),blue:0.79*Double(tint),alpha:1)
        guard let encoder=command.makeRenderCommandEncoder(descriptor:pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depth)
        encoder.setVertexBytes(&uniform,length:MemoryLayout<Uniforms>.stride,index:0)
        encoder.setFragmentBytes(&uniform,length:MemoryLayout<Uniforms>.stride,index:0)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:160*160*6)
        encoder.endEncoding()
        command.present(drawable)
        command.commit()
        hud.stringValue="\(Int(flight.position.y)) m  ·  \(Int(flight.engine.speedMps*1.94384449)) kt  ·  AP \(flight.autopilot ? "ON" : "OFF")  ·  \(weather.rawValue)\nA/D bank · W/S throttle · Q/E rudder · G flaps · P autopilot · M weather"
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            guard let gpu = MTLCreateSystemDefaultDevice() else { throw NSError(domain:"TailfinMetal",code:1) }
            let view = try FlightView(gpu:gpu)
            let win = NSWindow(contentRect:NSRect(x:0,y:0,width:1000,height:650),
                               styleMask:[.titled,.closable,.resizable,.miniaturizable],
                               backing:.buffered,defer:false)
            win.title = "Tailfin Metal · Offline flight development scene"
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
