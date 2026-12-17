#if os(macOS)
import Metal
import TailfinCore

/// Native scene/depth/cache/temporal/display composition, staged as a whole
/// without enabling the unverified producer in FlightView.
@MainActor final class CloudScenePipeline {
    private let targets:CloudSceneTargets,caches:CloudNativeCaches
    private let depth:SceneDistanceEncoder,clouds:CloudRenderGraph
    private let discharge:LightningMetal?
    private let windshield:WindshieldMetal?
    private let bloom:FlightBloomEncoder?
    private let base,weather,rank,detail:MTLTexture
    // Optional proof bytes come directly from the uploads this graph uses.
    // Normal and controlled renderers keep their existing lifetime/allocations.
    private struct StrictCameraSource {
        let field:CloudField
        let moisture:CloudMoisture
        let ids:StrictRenderExposureProof.Textures
    }
    private let strictCameraSource:StrictCameraSource?
    private var strictCameraSerial:UInt64=0
    private var history=CloudHistory()
    private var sourceHistory=LiveCloudHistoryConditions()
    private var previousWind:SIMD2<Double>?
    enum Issue:Error {case texture}

    struct Work {
        let presentedLight:Double
        let displayExposure:Double?
        let bloomMipSizes:[SIMD2<Int>]?
        let volumeKey:CloudVolumeKey?
        let strictExposure:StrictRenderExposureProof.Graph?
        /// Observe only from the completed command that rendered this work.
        let cloudTemporal:CloudRenderGraph.TemporalState?
        var renderedClouds:Bool {rawSerial != nil}
        fileprivate let rawSerial:UInt64?
        fileprivate let cacheSerial:UInt64?
        var strictStormGlow:StrictCloudStormGlow.Binding?=nil
    }

    typealias StrictCloudPreview=(StrictRenderExposureProof.Graph,StrictRenderCameraExposure.Density)->StrictRenderExposureObserver.CloudPreview?

    var canEncode:Bool { !clouds.isEncoding && !caches.isEncoding }
    // Borrow the exact immutable weather/cirrus inputs owned by this graph.
    // This does not alter graph work, order, history or compositing.
    var backdropTextures:(weather:MTLTexture,detail:MTLTexture) {(weather,detail)}

    init(gpu:MTLDevice,drawableFormat:MTLPixelFormat,lightning:Bool=false,glass:Bool=false,
         outputTransform:FlightDisplayTransform = .nativeLinear,sourceBloom:Bool=false,cockpitWisps:Bool=false,
         retainStrictCameraSource:Bool=false)throws {
        guard !sourceBloom || outputTransform == .originalBrowser else {throw Issue.texture}
        targets=try CloudSceneTargets(gpu:gpu,drawableFormat:drawableFormat,transform:outputTransform)
        bloom=sourceBloom ? try FlightBloomEncoder(gpu:gpu) : nil
        caches=try CloudNativeCaches(gpu:gpu)
        depth=try SceneDistanceEncoder(gpu:gpu)
        clouds=try CloudRenderGraph(gpu:gpu,cockpitWisps:cockpitWisps,strictRawDepth:retainStrictCameraSource,
                                    strictCockpitWisps:retainStrictCameraSource)
        windshield=glass ? try WindshieldMetal(gpu:gpu) : nil
        discharge=lightning ? try LightningMetal(gpu:gpu) : nil
        func two(_ size:Int,_ data:[UInt8])throws->MTLTexture {
            let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:size,height:size,mipmapped:false)
            d.storageMode = .shared;d.usage = .shaderRead
            guard let t=gpu.makeTexture(descriptor:d) else {throw Issue.texture}
            data.withUnsafeBytes {
                t.replace(region:MTLRegionMake2D(0,0,size,size),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:size*4)
            }
            return t
        }
        func volume(_ size:Int,_ data:[UInt8])throws->MTLTexture {
            let d=MTLTextureDescriptor()
            d.textureType = .type3D;d.pixelFormat = .rgba8Unorm;d.storageMode = .shared;d.usage = .shaderRead
            d.width=size;d.height=size;d.depth=size
            guard let t=gpu.makeTexture(descriptor:d) else {throw Issue.texture}
            data.withUnsafeBytes {
                t.replace(region:MTLRegionMake3D(0,0,0,size,size,size),mipmapLevel:0,slice:0,
                    withBytes:$0.baseAddress!,bytesPerRow:size*4,bytesPerImage:size*size*4)
            }
            return t
        }
        if retainStrictCameraSource {
            let baseBytes=CloudTextures.baseRGBA()
            let base=try volume(CloudTextures.baseSize,baseBytes)
            self.base=base
            let weatherBytes=CloudTextures.weatherRGBA()
            let weather=try two(CloudTextures.weatherSize,weatherBytes)
            self.weather=weather
            let detailBytes=CloudTextures.detailRGBA()
            let detail=try volume(CloudTextures.detailSize,detailBytes)
            self.detail=detail
            let rank=try two(CloudSampling.side,CloudSampling.rankRGBA())
            self.rank=rank
            func admits(_ t:MTLTexture,side:Int,volume:Bool)->Bool {
                t.device === gpu && t.width==side && t.height==side && t.depth==(volume ? side:1) &&
                    t.textureType==(volume ? .type3D:.type2D) && t.pixelFormat == .rgba8Unorm &&
                    t.mipmapLevelCount==1 && t.arrayLength==1 && t.sampleCount==1 && t.usage == .shaderRead
            }
            if admits(base,side:CloudTextures.baseSize,volume:true),
               admits(weather,side:CloudTextures.weatherSize,volume:false),
               admits(detail,side:CloudTextures.detailSize,volume:true),
               admits(rank,side:CloudSampling.side,volume:false) {
                strictCameraSource = .init(field:CloudField(base:baseBytes,weather:weatherBytes),
                    moisture:CloudMoisture(detail:detailBytes),
                    ids:.init(base:ObjectIdentifier(base),weather:ObjectIdentifier(weather),
                              detail:ObjectIdentifier(detail),rank:ObjectIdentifier(rank)))
            } else {strictCameraSource=nil}
        } else {
            self.base=try volume(CloudTextures.baseSize,CloudTextures.baseRGBA())
            self.weather=try two(CloudTextures.weatherSize,CloudTextures.weatherRGBA())
            self.detail=try volume(CloudTextures.detailSize,CloudTextures.detailRGBA())
            self.rank=try two(CloudSampling.side,CloudSampling.rankRGBA())
            strictCameraSource=nil
        }
    }

    /// Only this graph's original immutable upload bytes may feed its
    /// isolated camera witness. No body/moisture state is consulted.
    func strictCameraDensity(for graph:StrictRenderExposureProof.Graph)->StrictRenderCameraExposure.Density? {
        guard let source=strictCameraSource,graph.encoder==ObjectIdentifier(self),
              graph.textures==source.ids else {return nil}
        return { camera,phase,settings in
            let column=phase.certifiedTop.map {settings.weather.style.withCloudTop($0)}
            let style=column ?? settings.weather.style
            let env=FlightAtmosphere(weather:settings.weather,cloudsVisible:settings.visible,
                weatherEffects:false,cockpit:settings.cockpit,rawCoverage:settings.coverage,
                altitude:camera.eye.y,sunElevation:settings.sun,styleOverride:column)
            return source.field.flightDensity(at:camera.eye+SIMD3(phase.wind.x,0,phase.wind.y),
                enabled:env.enabled,style:style,coverage:env.coverage,
                hero:phase.hero,heroStrength:env.heroClearance,moisture:source.moisture)
        }
    }

    func resetHistory() {
        history.reset();clouds.resetHistory();previousWind=nil
    }

    /// At this accepted frame boundary the weather offset also moved by
    /// the chart translation. Re-express the previous camera and prior
    /// wind offset together so the next resolve sees only real advection.
    func rebaseTranslatedHistory(_ shift:TerrainOriginRebase,resetPending:Bool)->Bool {
        rebaseTranslatedHistory(translation:shift.origin,scale:shift.scale,resetPending:resetPending)
    }

    func rebaseTranslatedHistory(translation:SIMD2<Double>,scale:Double,resetPending:Bool)->Bool {
        guard canEncode,let wind=LiveCloudHistoryConditions.translatedWind(previousWind,shift:translation,
                 scale:scale,resetPending:resetPending) else {return false}
        history.rebase(x:translation.x,z:translation.y)
        previousWind=wind
        return true
    }

    /// The caller supplies a native scene pass that uses rgba16Float and
    /// depth32Float, writes reverse depth, and does NOT composite clouds itself.
    /// No partial command may be committed if encoding throws.
    func encode(command:MTLCommandBuffer,drawable:MTLTexture,camera:NativeCloudCamera,
                conditions:CloudRenderGraph.Conditions,hero:SIMD2<Double>,quality:FlightQuality,flash:LightningMetal.Frame?=nil,waterReflection:Bool=false,cloudSurfaceShadow:Bool=false,glass:WindshieldMetal.Frame?=nil,elapsed:Double=0,
                displayLocalCloud:Double?=nil,observeTemporal:Bool=false,
                pairedVolumeWater:Bool=false,pairedVolumeSurface:Bool=false,strictDryCloud:Bool=false,
                sourceConditions:LiveCloudHistoryConditions.Key?=nil,strictCloudPreview:StrictCloudPreview?=nil,
                strictCockpitWispsVelocity:SIMD3<Double>?=nil,strictWetNight:StrictWetNightCloudKey.Request?=nil,
                strictRawSceneDepth:Bool=false,
                strictSurveyProjection:StrictSurveyProjection.Selection = .init(source:false),
                strictStormGlow:StrictCloudStormGlow.Binding?=nil,strictStormReduced:Bool?=nil,beforeBake:((SkyLighting,Bool,SIMD3<Double>,CloudNativeCaches.View?)throws->Void)?=nil,
                renderScene:(MTLRenderPassDescriptor,SkyLighting,CloudNativeCaches.View?)throws->Void)throws -> Work? {
        guard canEncode else {return nil}
        guard let size=quality.sceneSize(drawableWidth:drawable.width,drawableHeight:drawable.height)
        else {return nil}
        let buffer=try targets.match(width:size.x,height:size.y,pixelBudget:quality.budget.pixels)
        let c=conditions,s=c.style
        let solar=c.solarOverride ?? c.daylight.anglesDegrees
        let sun=Daylight.direction(for:solar)
        guard !pairedVolumeWater || (c.sourceVolumeKey && waterReflection),
              !pairedVolumeSurface || (c.sourceVolumeKey && cloudSurfaceShadow) else {
            throw CloudRenderGraph.Issue.layout
        }
        guard !c.sourceVolumeKey || ((!waterReflection || pairedVolumeWater) &&
              (!cloudSurfaceShadow || pairedVolumeSurface) &&
              solar.x.isFinite && (-90...90).contains(solar.x)) else {throw CloudRenderGraph.Issue.layout}
        let env=FlightAtmosphere(weather:c.weather,cloudsVisible:c.visible,weatherEffects:c.weatherEffects,
                                 cockpit:c.cockpit,rawCoverage:c.coverage,altitude:camera.eye.y,sunElevation:solar.x,styleOverride:c.styleOverride)
        func cacheShape()->CloudCacheSchedule.Shape {
            CloudCacheSchedule.Shape(base:s.cloudBase,top:s.cloudTop,coverage:env.coverage,overcast:s.overcastMix,
                                     storm:s.stormDarkening,clearance:env.heroClearance,imc:env.imc,hero:hero)
        }
        let wetSourceKey:CloudVolumeKey?
        if let strictWetNight,strictCameraSource != nil,targets.transform == .nativeLinear,bloom==nil,
           !c.sourceVolumeKey,!c.cockpit,c.lightning==0,c.cockpitWispsForward==nil,strictCockpitWispsVelocity==nil,
           flash==nil,glass==nil,strictStormGlow==nil,beforeBake==nil,!strictDryCloud,
           !waterReflection,!cloudSurfaceShadow,!pairedVolumeWater,!pairedVolumeSurface,
           strictWetNight.admits(command:ObjectIdentifier(command),drawable:ObjectIdentifier(drawable),camera:camera,
                solar:solar,wind:c.wind,hero:hero,elapsed:elapsed,weather:c.weather,overrideStyle:c.styleOverride != nil,
                effects:c.weatherEffects,env:env),
           caches.canStageStrictWetNight(focus:SIMD2(camera.eye.x,camera.eye.z)+c.wind,shape:cacheShape(),
                 key:strictWetNight.key,sigma:env.density*env.sigma) {
            wetSourceKey=strictWetNight.key
        } else {wetSourceKey=nil}
        let sourceKey=c.sourceVolumeKey ? CloudVolumeKey.originalNight(elevation:solar.x):wetSourceKey
        let volumeDirection=sourceKey?.direction ?? sun
        if let sourceConditions {
            guard sourceConditions.cloudActive==env.enabled,sourceConditions.solar==solar,
                  let change=sourceHistory.accept(sourceConditions) else {throw CloudRenderGraph.Issue.layout}
            if change.resets {resetHistory()}
        }
        func strictExposureGraph(consume:Bool=true)->StrictRenderExposureProof.Graph? {
            guard let source=strictCameraSource,let view=StrictRenderCameraExposure.Camera(camera),
                  drawable.device === base.device,strictCameraSerial<UInt64.max else {return nil}
            let columnTop:Double?
            if c.weather == .goldenCumulus,c.styleOverride != nil || c.coverage>0.72 {
                guard targets.transform == .nativeLinear,bloom==nil,
                      let top=StrictRenderCloudColumn.encodedGoldenTop(c.style) else {return nil}
                columnTop=top
            } else {
                guard c.styleOverride==nil else {return nil}
                columnTop=nil
            }
            let graph=StrictRenderExposureProof.Graph(encoder:ObjectIdentifier(self),
                command:ObjectIdentifier(command),drawable:ObjectIdentifier(drawable),
                serial:strictCameraSerial+1,textures:source.ids,camera:view,
                settings:.init(weather:c.weather,visible:c.visible,cockpit:c.cockpit,coverage:c.coverage,sun:solar.x),
                solarAzimuth:solar.y,effects:c.weatherEffects,wind:c.wind,hero:hero,elapsed:elapsed,columnTop:columnTop)
            guard graph.admitted else {return nil}
            // For a preview the exact serial is proposed but never moved.
            // The unchanged completion witness gets its serial after encoding.
            if consume {strictCameraSerial=graph.serial}
            return graph
        }
        let displayExposure=displayLocalCloud.flatMap {
            targets.transform.exposure(sunElevation:solar.x,cameraInCloud:$0,skyCover:env.skyCover,cockpit:c.cockpit)
        }
        if targets.transform == .originalBrowser && displayExposure == nil {throw CloudRenderGraph.Issue.layout}
        let flashActive=discharge != nil && (flash?.intensity ?? 0)>0.0005
        let wet=glass.flatMap {$0.strength>0.01 && $0.wetness>0.005 && windshield != nil ? $0 : nil}
        let wantsSurfaceShadow=cloudSurfaceShadow && volumeDirection.y>0
        let strictDryBasis:StrictDryCloudShadow.Basis?
        if strictDryCloud,env.enabled,!cloudSurfaceShadow,!waterReflection,sourceKey==nil {
            strictDryBasis = .init(eye:camera.eye,wind:c.wind,sun:sun,base:s.cloudBase,top:s.cloudTop,elapsed:elapsed)
        } else {strictDryBasis=nil}
        let sceneNeedsCurrentCaches=waterReflection || wantsSurfaceShadow || strictDryBasis != nil
        var order=LiveHDRPolicy.PassCursor(cloudy:env.enabled,lightning:flashActive,waterReflection:waterReflection,
            cloudSurfaceShadow:wantsSurfaceShadow || strictDryBasis != nil,windshield:wet != nil,bloom:bloom != nil)
        func note(_ stage:LiveHDRPolicy.Stage)throws {
            guard order.append(stage) else {throw CloudRenderGraph.Issue.layout}
        }
        func present(_ image:MTLTexture)throws->[SIMD2<Int>]? {
            let glow:FlightBloomEncoder.Encoded?
            if let bloom {
                try note(.bloom)
                glow=try bloom.encode(command:command,image:image,drawable:drawable)
            } else {glow=nil}
            try note(.display)
            guard order.complete else {throw CloudRenderGraph.Issue.layout}
            try targets.encodeDisplay(command:command,image:image,drawable:drawable,sourceExposure:displayExposure,bloom:glow?.image)
            return glow?.mipSizes
        }
        let light=env.palette
        if let beforeBake {
            let active=env.enabled && volumeDirection.y>0
            try beforeBake(light,active,volumeDirection,active ? caches.priorSurface():nil)
        }
        let sky=MTLClearColor(red:light.horizon.x,green:light.horizon.y,blue:light.horizon.z,alpha:1)
        var storedRawDepth:CloudRenderGraph.StoredRawDepth?
        func encodeScene(_ lighting:CloudNativeCaches.View?)throws {
            let pass=buffer.pass(clear:sky)
            try renderScene(pass,light,lighting)
            if strictRawSceneDepth,strictCameraSource != nil,env.enabled,
               targets.transform == .nativeLinear,bloom==nil,
               StrictSurveyProjection.admitsStoredDepth(near:camera.near,selection:strictSurveyProjection),
               camera.lens.x.isFinite,camera.lens.y.isFinite,camera.lens.x>0,camera.lens.y>0,
               pass.colorAttachments[0].texture === buffer.scene,
               let sceneDepth=pass.depthAttachment,sceneDepth.texture === buffer.depth,
               sceneDepth.loadAction == .clear,sceneDepth.storeAction == .store,sceneDepth.clearDepth==0,
               sceneDepth.level==0,sceneDepth.slice==0 {
                storedRawDepth = .init(owner:ObjectIdentifier(command),attachment:buffer.depth)
            }
        }
        if !env.enabled || !sceneNeedsCurrentCaches {
            try note(.scene)
            try encodeScene(nil)
        }
        if !env.enabled {
            // Do not bake disabled clouds. Reset queues so prior history is
            // invalid on re-enable; present the source scene unchanged.
            resetHistory()
            var image=buffer.scene
            if flashActive || wet != nil {
                try note(.depth)
                try depth.encode(command:command,depth:buffer.depth,distance:buffer.distance,lens:SIMD2<Float>(camera.lens),near:Float(camera.near))
            }
            if flashActive,let discharge,let flash {
                try note(.lightning)
                image=try discharge.encode(command,image:image,distance:buffer.distance,view:camera,frame:flash)
            }
            if let wet,let windshield {
                try note(.windshield)
                image=try windshield.encode(command,image:image,scene:buffer.scene,distance:buffer.distance,resolved:nil,
                    detail:detail,camera:camera,frame:wet,elapsed:elapsed,sky:env,sunlight:Daylight.direction(for:solar),budget:quality.budget.pixels)
            }
            let bloomMips=try present(image)
            return Work(presentedLight:flashActive ? flash?.intensity ?? 0 : 0,displayExposure:displayExposure,bloomMipSizes:bloomMips,volumeKey:nil,strictExposure:strictExposureGraph(),cloudTemporal:nil,rawSerial:nil,cacheSerial:nil)
        }
        let shape=cacheShape()
        let focus=SIMD2(camera.eye.x,camera.eye.z)+c.wind
        try note(.bake)
        guard let baked=try caches.encode(command:command,focus:focus,shape:shape, sun:volumeDirection,
                                          sigma:env.density*env.sigma,noise:base,weather:weather,volumeKey:sourceKey,
                                          strictDryBasis:strictDryBasis)
        else {return nil}
        var graphTicket:UInt64?
        do {
            if sceneNeedsCurrentCaches {
                try note(.scene)
                try encodeScene(baked)
            }
            try note(.depth)
            try depth.encode(command:command,depth:buffer.depth,distance:buffer.distance,lens:SIMD2<Float>(camera.lens),near:Float(camera.near))
            let wind=c.wind-(previousWind ?? c.wind)
            history.advect(x:wind.x,z:wind.y)
            let snapshot=history.begin(position:camera.eye,rotation:camera.rotation,viewProjection:camera.viewProjection)
            previousWind=c.wind
            var rawResolve=c
            var strictWispsForward:SIMD3<Float>?=nil
            if let strictCloudPreview,targets.transform == .nativeLinear,bloom==nil,
               let graph=strictExposureGraph(consume:false),let density=strictCameraDensity(for:graph),
               let witnessed=strictCloudPreview(graph,density) {
                rawResolve.inCloud=witnessed.rawResolveAmount(for:graph,baseline:c.inCloud)
                if let velocity=strictCockpitWispsVelocity,let storedRawDepth,
                   c.cockpit,c.cockpitWispsForward==nil,c.lightning==0,
                   strictStormGlow==nil,flash==nil,glass==nil,wet==nil,
                   storedRawDepth.attachment === buffer.depth {
                    strictWispsForward=StrictCockpitCloudWisps.forward(graph:graph,
                        command:ObjectIdentifier(command),drawable:ObjectIdentifier(drawable),
                        depthOwner:storedRawDepth.owner,detail:ObjectIdentifier(detail),camera:StrictRenderCameraExposure.Camera(camera),
                        cameraAmount:witnessed.rawResolveAmount(for:graph,baseline:-1),rawAmount:rawResolve.inCloud,
                        velocity:velocity,wind:c.wind,elapsed:elapsed)
                }
            }
            let boundStorm:StrictCloudStormGlow.Binding?
            if let strictStormGlow,let strictStormReduced,strictCameraSource != nil,
               CloudRenderGraph.strictCloudScatterLayout,
               targets.transform == .nativeLinear,bloom==nil,flash==nil,wet==nil,
               !c.sourceVolumeKey,!waterReflection,!cloudSurfaceShadow,c.lightning==0,
               strictStormGlow.matches(command:ObjectIdentifier(command),drawable:ObjectIdentifier(drawable),
                   camera:StrictRenderCameraExposure.Camera(camera),scene:.init(weather:c.weather,coverage:c.coverage,
                       clouds:c.visible,effects:c.weatherEffects,reduced:strictStormReduced),
                   elapsed:elapsed,wind:c.wind,hero:hero,presetStyle:c.styleOverride==nil,base:s.cloudBase,top:s.cloudTop) {
                // Do not feed the transient painter, cache, scene or display.
                if strictStormGlow.light.intensity>0 {
                    rawResolve.flashPosition=strictStormGlow.light.position
                    rawResolve.flashAxis=strictStormGlow.light.axis
                }
                boundStorm=strictStormGlow
            } else {boundStorm=nil}
            let (raw,resolve,_)=CloudRenderGraph.uniforms(camera:camera,conditions:rawResolve,
                caches:baked,volumeKey:baked.volumeKey,strictCloudScatter:boundStorm?.light.intensity)
            if let wetSourceKey,baked.volumeKey != wetSourceKey || !StrictWetNightCloudKey.blackAmber(SIMD3(raw.solarColor.x,raw.solarColor.y,raw.solarColor.z)) {
                throw CloudRenderGraph.Issue.layout // abandon partial HDR work, never present an unproved frame
            }
            let input=CloudRenderGraph.Inputs(scene:buffer.scene,distance:buffer.distance,ranks:rank,nearField:baked.nearField,
                farField:baked.farField,nearLight:baked.nearLight,farLight:baked.farLight,detail:detail,weather:weather,noise:base,
                storedRawDepth:storedRawDepth)
            guard let encoded=try clouds.encode(command,inputs:input,target:buffer.composed,quality:quality,
                    history:snapshot,enabled:true,rawUniform:raw,resolveUniform:resolve,observeTemporal:observeTemporal,
                    cockpitWispsForward:c.cockpitWispsForward,strictCockpitWispsForward:strictWispsForward,notify:note) else {
                if let ticket=baked.ticket {caches.abandon(ticket:ticket)}
                resetHistory()
                return nil
            }
            graphTicket=encoded.serial
            var image=buffer.composed
            if flashActive,let discharge,let flash {
                try note(.lightning)
                image=try discharge.encode(command,image:image,distance:buffer.distance,view:camera,frame:flash)
            }
            if let wet,let windshield {
                guard let resolved=clouds.resolvedTexture(serial:encoded.serial) else {throw CloudRenderGraph.Issue.layout}
                try note(.windshield)
                image=try windshield.encode(command,image:image,scene:buffer.scene,distance:buffer.distance,resolved:resolved,
                    detail:detail,camera:camera,frame:wet,elapsed:elapsed,sky:env,sunlight:Daylight.direction(for:solar),budget:quality.budget.pixels)
            }
            let bloomMips=try present(image)
            return Work(presentedLight:flashActive ? flash?.intensity ?? 0 : 0,displayExposure:displayExposure,bloomMipSizes:bloomMips,volumeKey:baked.volumeKey,strictExposure:strictExposureGraph(),cloudTemporal:encoded.temporal,rawSerial:graphTicket,cacheSerial:baked.ticket,strictStormGlow:boundStorm)
        } catch {
            if let ticket=baked.ticket {caches.abandon(ticket:ticket)}
            if let graphTicket {clouds.abandon(serial:graphTicket)}
            resetHistory()
            throw error
        }
    }

    func abandon(_ work:Work) {
        if let ticket=work.cacheSerial {caches.abandon(ticket:ticket)}
        if let ticket=work.rawSerial {clouds.abandon(serial:ticket)}
        resetHistory()
    }
}
#endif
