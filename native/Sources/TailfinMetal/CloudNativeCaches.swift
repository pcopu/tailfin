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
        let strictDry:StrictDryCloudShadow.Receipt?
    }
    private struct CompletedPlacement:Sendable {
        let near,far:SIMD4<Float>
        let key:CloudVolumeKey?
    }
    private var committed:CompletedPlacement?
    private let near,far:CloudCacheBakeMetal
    private var history=CloudCacheSchedule(),awaiting:UInt64?
    private var strictDryHistory=StrictDryCloudShadow.History()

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
                    nearPlacement:committed.near,farPlacement:committed.far,ticket:nil,volumeKey:committed.key,strictDry:nil)
    }

    /// A speculative check only. The live scheduler is unchanged until the
    /// subsequent encode on this same owner/actor and command. A retained
    /// band must be the identified completed band at the same direction.
    func canStageStrictWetNight(focus:SIMD2<Double>,shape:CloudCacheSchedule.Shape,
                               key:CloudVolumeKey,sigma:Double)->Bool {
        guard awaiting==nil,focus.x.isFinite,focus.y.isFinite,sigma.isFinite,sigma>0 else {return false}
        let nearLayout=CloudCascade.Layout.near,farLayout=CloudCascade.Layout.far
        let textures=[near.field,far.field,near.light,far.light]
        let expected=[nearLayout,farLayout,nearLayout,farLayout]
        let flags=zip(textures,expected).map { pair in
            let texture=pair.0,layout=pair.1
            return texture.pixelFormat == .rgba8Unorm && texture.textureType == .type3D &&
                texture.device === near.field.device && texture.mipmapLevelCount==1 && texture.sampleCount==1 &&
                texture.width==layout.side && texture.height==layout.side && texture.depth==layout.layers &&
                texture.usage.contains(.shaderRead) && texture.usage.contains(.shaderWrite)
        }
        guard StrictWetNightCloudKey.ownsCacheTextures(ids:textures.map(ObjectIdentifier.init),compatible:flags) else {return false}
        let n=Self.position(CloudCascade(layout:.near,focus:focus,cloudBase:shape.base,cloudTop:shape.top))
        let f=Self.position(CloudCascade(layout:.far,focus:focus,cloudBase:shape.base,cloudTop:shape.top))
        var preview=history
        let work=preview.begin(focus:focus,shape:shape,light:key.direction,sigma:sigma)
        let sameKey=committed?.key?.direction==key.direction
        return StrictWetNightCloudKey.freshBands(nearWrite:work?.near.light==true,farWrite:work?.far.light==true,
            completedKey:sameKey,nearPlacement:committed?.near==n,farPlacement:committed?.far==f)
    }

    func encode(command:MTLCommandBuffer,focus:SIMD2<Double>,shape:CloudCacheSchedule.Shape,
                sun:SIMD3<Double>,sigma:Double,noise:MTLTexture,weather:MTLTexture,
                volumeKey:CloudVolumeKey?=nil,
                strictDryBasis:StrictDryCloudShadow.Basis?=nil)throws -> View? {
        guard awaiting==nil else {return nil}
        guard volumeKey.map({$0.direction==sun}) ?? true else {throw CloudRenderGraph.Issue.layout}
        let work=history.begin(focus:focus,shape:shape,light:sun,sigma:sigma)
        let nearLayout=work?.near.cascade ?? CloudCascade(layout:.near,focus:focus,cloudBase:shape.base,cloudTop:shape.top)
        let farLayout=work?.far.cascade ?? CloudCascade(layout:.far,focus:focus,cloudBase:shape.base,cloudTop:shape.top)
        let n=Self.position(nearLayout),f=Self.position(farLayout)
        let field=CloudCacheBakeMetal.Input(layers:SIMD4(Float(shape.base),Float(shape.top),Float(shape.storm),Float(shape.overcast)),
            style:SIMD4(Float(shape.hero.x),Float(shape.hero.y),Float(shape.clearance),Float(shape.imc)),
            coverage:SIMD4(Float(shape.coverage),0,0,0))
        func uniform(_ c:CloudCascade,_ p:SIMD4<Float>)->CloudCacheBakeMetal.Cascade {
            .init(placement:p,dimensions:SIMD4(Float(c.layout.side),Float(c.layout.layers),Float(c.height),Float(sigma)),
                  light:SIMD4(Float(sun.x),Float(sun.y),Float(sun.z),0))
        }
        let nearUniform=uniform(nearLayout,n),farUniform=uniform(farLayout,f)
        func receipt(_ c:CloudCacheBakeMetal,_ u:CloudCacheBakeMetal.Cascade)->StrictDryCloudShadow.Input {
            .init(field:.init(output:ObjectIdentifier(c.field),noise:ObjectIdentifier(noise),weather:ObjectIdentifier(weather),
                 layers:field.layers,style:field.style,coverage:field.coverage,placement:u.placement,
                 dimensions:SIMD3(u.dimensions.x,u.dimensions.y,u.dimensions.z)),
                 lightOutput:ObjectIdentifier(c.light),ray:u.light,sigma:u.dimensions.w)
        }
        let expected=strictDryBasis.map {_ in (near:receipt(near,nearUniform),far:receipt(far,farUniform))}
        var available=strictDryHistory
        if let work {
            if let expected {
                available.near.record(expected.near,fieldWrote:work.near.field,lightWrote:work.near.light)
                available.far.record(expected.far,fieldWrote:work.far.field,lightWrote:work.far.light)
            } else {available=StrictDryCloudShadow.History()}
            do {
                try near.encode(fieldInput:field,cascade:nearUniform,noise:noise,weather:weather,command:command,
                                bakeField:work.near.field,bakeLight:work.near.light)
                try far.encode(fieldInput:field,cascade:farUniform,noise:noise,weather:weather,command:command,
                                bakeField:work.far.field,bakeLight:work.far.light)
            } catch {
                _=history.finish(serial:work.serial,succeeded:false)
                strictDryHistory=StrictDryCloudShadow.History()
                throw error
            }
            awaiting=work.serial
            let written=CompletedPlacement(near:n,far:f,key:volumeKey)
            let recorded=available
            command.addCompletedHandler { [weak self] command in
                let success=command.status == .completed
                Task { @MainActor [weak self] in
                    guard let self,self.awaiting==work.serial else {return}
                    self.awaiting=nil
                    let admitted=self.history.finish(serial:work.serial,succeeded:success)
                    self.committed=admitted ? written:nil
                    self.strictDryHistory=admitted ? recorded:StrictDryCloudShadow.History()
                }
            }
        }
        let dry:StrictDryCloudShadow.Receipt?
        if let basis=strictDryBasis,let expected {
            let exact=available.admits(near:expected.near,far:expected.far)
            // No planned writes: reuse only the known completed field/light
            // pair selected by the original cache policy. A light-only or
            // partial update never certifies a requested new vertical span.
            let completedTop:CloudCacheSchedule.ReceiverTop?
            if !exact,work==nil,let committed,committed.key==nil,volumeKey==nil,
               committed.near==n,committed.far==f {
                completedTop=history.completedReceiverTop(focus:focus,shape:shape,light:sun,sigma:sigma)
            } else {completedTop=nil}
            let retained=completedTop.map {
                available.admitsCompletedTop($0,near:expected.near,far:expected.far,basis:basis)
            } ?? false
            if exact || retained {
                dry = .init(command:ObjectIdentifier(command),near:ObjectIdentifier(near.light),
                            far:ObjectIdentifier(far.light),basis:basis)
            } else {dry=nil}
        } else {dry=nil}
        return View(nearField:near.field,nearLight:near.light,farField:far.field,farLight:far.light,
                    nearPlacement:n,farPlacement:f,ticket:work?.serial,volumeKey:volumeKey,strictDry:dry)
    }

    /// The caller must discard a command that failed before commit.
    func abandon(ticket:UInt64) {
        guard awaiting==ticket else {return}
        awaiting=nil
        _=history.finish(serial:ticket,succeeded:false)
        strictDryHistory=StrictDryCloudShadow.History()
    }

    private static func position(_ c:CloudCascade)->SIMD4<Float> {
        SIMD4(Float(c.center.x),Float(c.center.y),Float(c.layout.span),Float(c.base))
    }
}
#endif
