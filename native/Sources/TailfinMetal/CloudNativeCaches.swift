#if os(macOS)
import Metal
import TailfinCore

/// Stages near/far cache updates ahead of raymarch in the *same* Metal command
/// buffer. This owner does not allocate cache textures unless explicitly made.
@MainActor final class CloudNativeCaches {
    struct View {
        let nearField,nearLight,farField,farLight:MTLTexture
        let nearPlacement,farPlacement:SIMD4<Float>
        let ticket:UInt64?
        /// The chosen source key on this staged or reused physical pair.
        /// Nil retains the solar-only cache contract.
        let volumeKey:CloudVolumeKey?
    }
    private struct CompletedPlacement:Sendable {
        let near,far:SIMD4<Float>
        let key:CloudVolumeKey?
    }
    private var committed:CompletedPlacement?
    private let near,far:CloudCacheBakeMetal
    private var history=CloudCacheSchedule(),awaiting:UInt64?

    var isEncoding:Bool {awaiting != nil}

    init(gpu:MTLDevice) throws {
        near=try CloudCacheBakeMetal(device:gpu,side:CloudCascade.Layout.near.side,layers:CloudCascade.Layout.near.layers)
        far=try CloudCacheBakeMetal(device:gpu,side:CloudCascade.Layout.far.side,layers:CloudCascade.Layout.far.layers)
    }

    // Read before staging encode. The same textures may be overwritten
    // later in this command, so the caller must enqueue the read first.
    func priorSurface() -> View? {
        guard awaiting==nil,let committed else {return nil}
        return View(nearField:near.field,nearLight:near.light,farField:far.field,farLight:far.light,
                    nearPlacement:committed.near,farPlacement:committed.far,ticket:nil,volumeKey:committed.key)
    }

    func encode(command:MTLCommandBuffer,focus:SIMD2<Double>,shape:CloudCacheSchedule.Shape,
                sun:SIMD3<Double>,sigma:Double,noise:MTLTexture,weather:MTLTexture,
                volumeKey:CloudVolumeKey?=nil)throws -> View? {
        guard awaiting==nil else {return nil}
        guard volumeKey.map({$0.direction==sun}) ?? true else {throw CloudRenderGraph.Issue.layout}
        let work=history.begin(focus:focus,shape:shape,light:sun,sigma:sigma)
        let nearLayout=work?.near.cascade ?? CloudCascade(layout:.near,focus:focus,cloudBase:shape.base,cloudTop:shape.top)
        let farLayout=work?.far.cascade ?? CloudCascade(layout:.far,focus:focus,cloudBase:shape.base,cloudTop:shape.top)
        let n=Self.position(nearLayout),f=Self.position(farLayout)
        if let work {
            let field=CloudCacheBakeMetal.Input(layers:SIMD4(Float(shape.base),Float(shape.top),Float(shape.storm),Float(shape.overcast)),
                   style:SIMD4(Float(shape.hero.x),Float(shape.hero.y),Float(shape.clearance),Float(shape.imc)),
                   coverage:SIMD4(Float(shape.coverage),0,0,0))
            func uniform(_ c:CloudCascade,_ p:SIMD4<Float>)->CloudCacheBakeMetal.Cascade {
                .init(placement:p,dimensions:SIMD4(Float(c.layout.side),Float(c.layout.layers),Float(c.height),Float(sigma)),
                      light:SIMD4(Float(sun.x),Float(sun.y),Float(sun.z),0))
            }
            do {
                try near.encode(fieldInput:field,cascade:uniform(nearLayout,n),noise:noise,weather:weather,command:command,
                                bakeField:work.near.field,bakeLight:work.near.light)
                try far.encode(fieldInput:field,cascade:uniform(farLayout,f),noise:noise,weather:weather,command:command,
                                bakeField:work.far.field,bakeLight:work.far.light)
            } catch {
                _=history.finish(serial:work.serial,succeeded:false)
                throw error
            }
            awaiting=work.serial
            let written=CompletedPlacement(near:n,far:f,key:volumeKey)
            command.addCompletedHandler { [weak self] command in
                let success=command.status == .completed
                Task { @MainActor [weak self] in
                    guard let self,self.awaiting==work.serial else {return}
                    self.awaiting=nil
                    let admitted=self.history.finish(serial:work.serial,succeeded:success)
                    self.committed=admitted ? written:nil
                }
            }
        }
        return View(nearField:near.field,nearLight:near.light,farField:far.field,farLight:far.light,
                    nearPlacement:n,farPlacement:f,ticket:work?.serial,volumeKey:volumeKey)
    }

    /// The caller must discard a command that failed before commit.
    func abandon(ticket:UInt64) {
        guard awaiting==ticket else {return}
        awaiting=nil
        _=history.finish(serial:ticket,succeeded:false)
    }

    private static func position(_ c:CloudCascade)->SIMD4<Float> {
        SIMD4(Float(c.center.x),Float(c.center.y),Float(c.layout.span),Float(c.base))
    }
}
#endif
