import Foundation
import TailfinCore

/// The independent ridge/shore/sky diagnostic uses the ordinary HDR graph,
/// with a fixed direct view and no aircraft, physics, provider or rebase.
struct SceneryCapture:Sendable {
    static let width=2000,height=1300
    static let clip=[0.08,160000.0]
    static let planMode="paired-fixed-scenery-plan-only"
    static let atmospherePlanMode="paired-fixed-upward-atmosphere-plan-only"
    static let maximumTerrainHeightMetres=10000.0
    static let reference="522c6550e0181cd64bef41434d4a724f6037a105"
    static let capsuleDigest="8fe11358605b5c5dcedbbb870274c625d11d1e96af6c0194c47ac21f304f629c"
    static let minimumFree=6*1024*1024*1024+48*1024*1024
    static let warmups=8
    let shot:Shot
    let planSHA256:String
    let pair:SurfaceStream.Snapshot
    let start:PreparedFlyby
    let cloudPhase:CloudLaunchPhase?
    let skyEnvelope:SkyEnvelope?
    let output:URL
    let photo:PairedPhotoRaster?
    let outer:SceneryOuterRing?
    let outerPhoto:SceneryOuterPhoto?
    let fineTerrain:SceneryFineTerrain?
    let shoreRaster:PairedShoreRaster?
    let haze,wetSun,normals,landLighting,daylightSky,shoreSurvey,outerSeam,pairedWaterOptics:Bool
    let ridgePhotoLand:RidgePhotoLand?
    let ridgeWaterReceiver:Bool
    enum RidgePhotoLand:String,Encodable,Sendable {
        case coarseControl="coarse-control",original="original-browser"
    }
    let inletTransition:InletTransition?
    // Sealed Golden-only transfer diagnostic. Do not give a clear control
    // fake clouds or admit these partial receivers to ordinary flights.
    let goldenLight:GoldenLight?
    enum GoldenLight:String,Sendable {
        case direct,reflection,both
        var directSun:Bool { self != .reflection }
        var reflectedClouds:Bool { self != .direct }
        var evidence:GoldenLightEvidence {
            .init(arm:rawValue,directSun:directSun,reflectedClouds:reflectedClouds)
        }
    }
    struct GoldenLightEvidence:Encodable,Sendable {
        let transform="original-browser",scope="finite-golden-cloud-receiver"
        let arm:String
        let directSun,reflectedClouds:Bool
        let nearGrid=[256,256,56],farGrid=[208,208,32]
        let geometryChanged=false
    }
    var heldSurface:Bool { shot.id != "inlet-shore" && inletTransition == .receiver }
    var inletEvidence:TransitionEvidence? { heldSurface ? nil : inletTransition?.evidence }
    var heldEvidence:TransitionEvidence? {
        guard heldSurface else { return nil }
        return .init(scope:"finite-held-surface-transition",arm:"receiver",continuousLand:true,gridVote:true,sourceReceiver:true)
    }
    var ridgeWaterEvidence:RidgeWaterReceiverMetal.Evidence? {
        ridgeWaterReceiver ? .init():nil
    }
    var waterEvidence:WaterOpticsEvidence? {
        guard pairedWaterOptics else { return nil }
        return .init(scope:heldSurface ? "finite-held-adapter-optics" : "finite-inlet-adapter-optics",
                     classificationChanged:inletTransition?.mapped==true)
    }

    // Only the supplied finite WebGPU adapter has this synthetic coverage
    // policy. Its dry alpha is not a worldwide or surveyed classification.
    enum InletTransition:String,Sendable {
        case light="continuous-land", vote="grid-vote", composed, receiver
        var continuous:Bool { self != .vote }
        var mapped:Bool { self != .light }
        var evidence:TransitionEvidence {
            .init(scope:"finite-inlet-shore-transition",arm:rawValue,continuousLand:continuous,gridVote:mapped,sourceReceiver:self == .receiver)
        }
        var prefix:String {
            var result=""
            if continuous { result+="#define TAILFIN_INLET_CONTINUOUS_LAND 1\n" }
            if mapped { result+="#define TAILFIN_INLET_GRID_VOTE 1\n" }
            if self == .receiver { result+="#define TAILFIN_INLET_SOURCE_RECEIVER 1\n" }
            return result
        }
    }
    struct TransitionEvidence:Encodable,Sendable {
        let transform="original-browser"
        let scope:String
        let sampleGrid=257,geometryChanged=false
        let arm:String
        let continuousLand,gridVote,sourceReceiver:Bool
    }

    struct Camera:Decodable,Encodable,Sendable {
        let eye,forward,up,right:[Double]
        let verticalFOVDeg:Double
        fileprivate func matching(_ rigid:Self)->Bool {
            func eq(_ a:[Double],_ b:[Double])->Bool {
                a.count==3 && zip(a,b).allSatisfy {$0.0.isFinite && abs($0.0-$0.1)<1e-12}
            }
            return eq(eye,rigid.eye) && eq(forward,rigid.forward) && eq(up,rigid.up) &&
                eq(right,rigid.right) && verticalFOVDeg==rigid.verticalFOVDeg
        }
    }

    struct Shot:Decodable,Encodable,Sendable {
        let id:String
        let camera:Camera
        let preset:String
    }

    struct SkyEnvelope:Encodable,Sendable {
        let scope="fixed-upward-rays-above-terrain-envelope"
        let startHeightMetres,maximumTerrainHeightMetres,minimumCornerRayUpComponent:Double
        let requiresVisibleCloudLabels=true
        init?(_ c:Camera) {
            let height=c.eye[1],span=tan(c.verticalFOVDeg*Double.pi/360)
            let x=span*Double(SceneryCapture.width)/Double(SceneryCapture.height)
            // y's sign is affine over the unnormalized frustum. Thus the
            // lowest corner controls every ray before normalization.
            let y=c.forward[1]-abs(c.right[1])*x-abs(c.up[1])*span
            let len=sqrt(1+x*x+span*span)
            guard height>SceneryCapture.maximumTerrainHeightMetres,y.isFinite,y>0,
                  len.isFinite,len>0 else {return nil}
            startHeightMetres=height
            maximumTerrainHeightMetres=SceneryCapture.maximumTerrainHeightMetres
            minimumCornerRayUpComponent=y/len
        }
    }

    private struct Plan:Decodable {
        let mode,originalRevision,nativeHeightSHA256,nativeRGBASHA256,capsuleSHA256,sourceGridSHA256:String
        let rendered,noExtraCaptureDraw:Bool
        let drawable:[Int]
        let nearFarMetres,anchor:[Double]
        let simulationTimeSeconds:Double
        let zeroDeltaWarmupDraws:Int
        let shots:[Shot]
        let maximumTerrainHeightMetres:Double?
    }

    private static func rigid(_ id:String,_ p:SIMD3<Double>,_ look:SIMD3<Double>,_ fov:Double,_ preset:String)->Shot {
        func cross(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->SIMD3<Double> {
            SIMD3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)
        }
        func unit(_ a:SIMD3<Double>)->SIMD3<Double> {a/sqrt(a.x*a.x+a.y*a.y+a.z*a.z)}
        func xyz(_ a:SIMD3<Double>)->[Double] {[a.x,a.y,a.z]}
        let forward=unit(look-p),right=unit(cross(forward,SIMD3(0,1,0))),up=unit(cross(right,forward))
        return .init(id:id,camera:.init(eye:xyz(p),forward:xyz(forward),up:xyz(up),right:xyz(right),verticalFOVDeg:fov),preset:preset)
    }

    static func prepare(_ args:[String]) async throws -> Self {
        let error=FramedCapture.Issue("Scenery needs PLAN_JSON named-shot WORLD new-result-directory, with optional terrain, land-light, daylight-sky or supported individual capture switches.")
        guard (4...18).contains(args.count),args.count.isMultiple(of:2) else {throw error}
        var options=[String:String]()
        for i in stride(from:4,to:args.count,by:2) {
            guard options[args[i]]==nil,!args[i+1].isEmpty else {throw error}
            options[args[i]]=args[i+1]
        }
        guard Set(options.keys).isSubset(of:["--terrain-photo-raster","--terrain-outer","--terrain-outer-photo","--terrain-aerial","--wet-terrain-sun","--terrain-normals","--terrain-land-light","--source-daylight-sky","--terrain-fine-geometry","--terrain-shore-mask","--shore-survey-trust","--terrain-outer-seam","--paired-water-optics","--inlet-transition","--held-surface","--golden-cloud-light","--ridge-photo-land-material","--ridge-water-receiver"]),
              options["--terrain-aerial"].map({$0=="original-browser"}) ?? true,
              options["--wet-terrain-sun"].map({$0=="original-browser"}) ?? true,
              options["--terrain-normals"].map({$0=="original-browser"}) ?? true,
              options["--terrain-land-light"].map({$0=="original-browser"}) ?? true,
              options["--paired-water-optics"].map({$0=="original-browser"}) ?? true,
              options["--source-daylight-sky"].map({$0=="original-browser"}) ?? true,
              options["--terrain-fine-geometry"].map({$0=="local-z11"}) ?? true,
              options["--shore-survey-trust"].map({$0=="original-browser"}) ?? true,
              options["--terrain-outer-seam"].map({$0=="measured-albedo"}) ?? true else {throw error}
        guard options["--terrain-outer-photo"]==nil || (args[1]=="inlet-shore" &&
                Set(options.keys)==["--terrain-outer","--terrain-outer-photo"])
        else {throw FramedCapture.Issue("Improved exterior photography requires the exact sealed inlet-shore outer ring alone.")}
        let pairedWaterOptics=options["--paired-water-optics"] != nil
        let opticalPair:Set<String>=["--source-daylight-sky","--paired-water-optics"]
        let inletComposition=opticalPair.union(["--terrain-aerial","--terrain-land-light"])
        // Run the exact successful inlet receiver on separate shots of the
        // same local 257-square mesh. No independent tuning or subfactors.
        let held=options["--held-surface"] != nil
        let goldenLight=options["--golden-cloud-light"].flatMap(GoldenLight.init(rawValue:))
        guard options["--golden-cloud-light"]==nil || (goldenLight != nil && held && args[1]=="golden-sky")
        else {throw FramedCapture.Issue("Only the sealed Golden receiver takes direct, reflection or both.")}
        let heldKeys=inletComposition.union(["--held-surface"]).union(goldenLight==nil ? [] : ["--golden-cloud-light"])
        guard !held || (options["--held-surface"]=="receiver" &&
            ["ridge-light","golden-sky"].contains(args[1]) && Set(options.keys)==heldKeys)
        else {throw FramedCapture.Issue("Use receiver with all four original factors on the held ridge or Golden view.")}
        let transition:InletTransition?=held ? .receiver : options["--inlet-transition"].flatMap(InletTransition.init(rawValue:))
        let extended=inletComposition.union(["--inlet-transition"])
        guard options["--inlet-transition"]==nil || (transition != nil && Set(options.keys)==extended)
        else {throw FramedCapture.Issue("Use only continuous-land, grid-vote, composed or receiver with the full inlet composition.")}
        guard !pairedWaterOptics || held || (args[1]=="inlet-shore" &&
              (Set(options.keys)==opticalPair || Set(options.keys)==inletComposition || Set(options.keys)==extended))
        else {throw FramedCapture.Issue("Use the daylight inlet optics pair alone or its exact aerial and land-light composition.")}
        let outerSeam=options["--terrain-outer-seam"] != nil
        guard !outerSeam || (args[1]=="inlet-shore" && Set(options.keys)==["--terrain-outer","--terrain-outer-seam"])
        else {throw FramedCapture.Issue("Measured outer seam requires only the exact held inlet ring.") }
        let fineGeometry=options["--terrain-fine-geometry"] != nil
        let shoreSurvey=options["--shore-survey-trust"] != nil
        let onlyShore:Set<String>=["--terrain-shore-mask","--shore-survey-trust"]
        let shoreReference=onlyShore.union(["--source-daylight-sky"])
        let suppliedShore=Set(options.keys)
        guard (options["--terrain-shore-mask"]==nil && !shoreSurvey) ||
                (args[1]=="inlet-shore" && options["--terrain-shore-mask"] != nil &&
                 (suppliedShore.isSubset(of:onlyShore) || suppliedShore==shoreReference))
        else {throw FramedCapture.Issue("Measured shoreline requires the isolated inlet mask or the exact source-trust and daylight reference recipe.")}
        // Both independent factors retain their original input and receipt.
        // This bounded composition is useful only after their individual A/Bs.
        let fineFactors:Set<String>=["--terrain-fine-geometry","--terrain-photo-raster"]
        let fineSourcePair:Set<String>=["--terrain-fine-geometry","--source-daylight-sky"]
        let exactSharpReference=fineSourcePair.union(["--terrain-photo-raster"])
        let selectedFactors=Set(options.keys)
        let ridgeWaterReceiver=options["--ridge-water-receiver"] != nil
        guard !ridgeWaterReceiver || (args[1]=="ridge-light" &&
              options["--ridge-water-receiver"]=="original-browser" &&
              selectedFactors==exactSharpReference.union(["--ridge-water-receiver"]))
        else {throw FramedCapture.Issue("Use the clear Ridge water receiver only on the exact fine mesh with authored photo and original daylight.") }
        let ridgePhotoLand=options["--ridge-photo-land-material"].flatMap(RidgePhotoLand.init(rawValue:))
        let ridgeMaterialReference=exactSharpReference.union(["--ridge-photo-land-material"])
        guard options["--ridge-photo-land-material"]==nil || (args[1]=="ridge-light" &&
              ridgePhotoLand != nil && selectedFactors==ridgeMaterialReference)
        else {throw FramedCapture.Issue("Use coarse-control or original-browser with the exact refined Ridge, authored photo and original daylight alone.")}
        guard !fineGeometry || (args[1]=="ridge-light" &&
            (selectedFactors.isSubset(of:fineFactors) || selectedFactors==fineSourcePair ||
             selectedFactors==exactSharpReference || ridgePhotoLand != nil || ridgeWaterReceiver)) else {
            throw FramedCapture.Issue("Fine z11 geometry requires the ridge and only the sealed reference photo and/or daylight.")
        }
        let landLighting=ridgePhotoLand != nil || options["--terrain-land-light"] != nil
        guard !landLighting || ridgePhotoLand != nil || !["--terrain-normals","--terrain-photo-raster","--terrain-outer"].contains(where:{options[$0] != nil})
        else {throw FramedCapture.Issue("Paired land lighting uses only the exact finite 257-square albedo and internal source macro normal.")}
        let source=URL(fileURLWithPath:args[0]).standardizedFileURL
        let info=try source.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,let count=info.fileSize,(1...24_576).contains(count) else {throw error}
        let handle=try FileHandle(forReadingFrom:source)
        defer {try? handle.close()}
        let bytes=try handle.read(upToCount:count+1) ?? Data()
        guard bytes.count==count else {throw error}
        let config=try JSONDecoder().decode(Plan.self,from:bytes)
        let coordinate=SIMD2(67.98178,12.90236)
        let isUpward=args[1]=="upward-daylight"
        let expected=isUpward ? [rigid("upward-daylight",SIMD3(0,11500,0),SIMD3(-10000,18900,6300),42,"golden")]:[
            rigid("ridge-light",SIMD3(2100,1550,-1800),SIMD3(6050,400,-5700),34,"clear"),
            rigid("inlet-shore",SIMD3(5000,1550,5900),SIMD3(7650,75,2500),38,"clear"),
            rigid("golden-sky",SIMD3(2400,2800,7300),SIMD3(7300,1800,-4000),42,"golden")
        ]
        let selectedMode=isUpward ? atmospherePlanMode:planMode
        guard (!isUpward || (config.maximumTerrainHeightMetres==maximumTerrainHeightMetres &&
                      (options.isEmpty || Set(options.keys)==["--source-daylight-sky"]))),
              config.mode==selectedMode,!config.rendered,config.originalRevision==reference,config.capsuleSHA256==capsuleDigest,
              config.nativeHeightSHA256==FramedMotion.heightDigest,config.nativeRGBASHA256==FramedMotion.rgbaDigest,
              config.sourceGridSHA256==FramedMotion.gridDigest,config.anchor==[coordinate.x,coordinate.y],
              config.drawable==[width,height],config.nearFarMetres==clip,config.noExtraCaptureDraw,
              config.simulationTimeSeconds==0,config.zeroDeltaWarmupDraws==warmups,config.shots.count==expected.count,
              zip(config.shots,expected).allSatisfy({$0.0.id==$0.1.id && $0.0.preset==$0.1.preset && $0.0.camera.matching($0.1.camera)}),
              let shot=expected.first(where:{$0.id==args[1]}) else {
            throw FramedCapture.Issue("Scenery plan does not match the selected pinned camera and finite Lofoten inputs.")
        }
        let skyEnvelope=isUpward ? SkyEnvelope(shot.camera):nil
        guard !isUpward || skyEnvelope != nil else {throw error}
        let output=URL(fileURLWithPath:args[3],isDirectory:true).standardizedFileURL
        let parent=output.deletingLastPathComponent()
        guard output.path != parent.path,output.path==output.resolvingSymlinksInPath().path,
              parent.path==parent.resolvingSymlinksInPath().path,
              try parent.resourceValues(forKeys:[.isDirectoryKey]).isDirectory==true,
              !FileManager.default.fileExists(atPath:output.path) else {throw error}
        let worldURL=URL(fileURLWithPath:args[2],isDirectory:true)
        let world=try LocalSurfaceInput.open(worldURL)
        let detailed=try await world.initial(coordinate,checkDetail:true)
        guard world.hasWaterCoverage,detailed.status == .detail,
              PairedWaterSunMetal.admits(detailed.surface),
              try world.origin(coordinate)==SIMD2<Double>.zero,
              let ground=detailed.surface.mesh.height(at:SIMD2(shot.camera.eye[0],shot.camera.eye[2])),
              shot.camera.eye[1]>ground+65 else {throw error}
        let weather:Weather=shot.preset=="clear" ? .skyClear:.goldenCumulus
        let style=weather.style
        let phase=weather == .skyClear ? nil:CloudLaunchPhase.originalFlyby(latitude:coordinate.x,longitude:coordinate.y,
            aircraft:.zero,windMetresPerSecond:SIMD2(style.windX,style.windZ))
        guard weather == .skyClear ? (style.densityMultiplier==0 && style.cirrusStrength==0):phase != nil else {throw error}
        let sun=weather == .skyClear ? SIMD2(24.0,254):SIMD2(14.0,238)
        // This is only a virtual atmosphere anchor, never a drawn aircraft.
        let start=PreparedFlyby(anchor:world.anchor,position:SIMD3(0,6000,0),yaw:0,weather:weather,
                                sun:sun,coverage:0.51,camera:.chase,orbit:nil,subject:nil)
        let photo=try options["--terrain-photo-raster"].map {
            try PairedPhotoRaster.open(URL(fileURLWithPath:$0,isDirectory:true),for:detailed.surface)
        }
        let outer=try options["--terrain-outer"].map {
            try SceneryOuterRing.open(URL(fileURLWithPath:$0,isDirectory:true),pairedWith:detailed.surface)
        }
        let outerPhoto=try options["--terrain-outer-photo"].map {
            guard let outer else {throw error}
            return try SceneryOuterPhoto.open(URL(fileURLWithPath:$0,isDirectory:true),ring:outer)
        }
        let shoreRaster=try options["--terrain-shore-mask"].map {
            try PairedShoreRaster.load(URL(fileURLWithPath:$0,isDirectory:true),for:detailed.surface)
        }
        let fineTerrain=fineGeometry ? try SceneryFineTerrain.read(world:worldURL,anchor:world.anchor,pair:detailed.surface) : nil
        let normals=options["--terrain-normals"] != nil
        guard !normals || PairedTerrainNormalMetal.admits(detailed.surface) else {throw error}
        guard !ridgeWaterReceiver || (weather == .skyClear && fineTerrain != nil && photo != nil &&
              PairedWaterSunMetal.admits(detailed.surface)) else {throw error}
        return Self(shot:shot,planSHA256:LocalDigest.sha256(bytes),pair:detailed.surface,start:start,
                    cloudPhase:phase,skyEnvelope:skyEnvelope,output:output,photo:photo,outer:outer,outerPhoto:outerPhoto,fineTerrain:fineTerrain,shoreRaster:shoreRaster,haze:options["--terrain-aerial"] != nil,
                    wetSun:options["--wet-terrain-sun"] != nil,normals:normals,landLighting:landLighting,daylightSky:options["--source-daylight-sky"] != nil,shoreSurvey:shoreSurvey,outerSeam:outerSeam,pairedWaterOptics:pairedWaterOptics,ridgePhotoLand:ridgePhotoLand,ridgeWaterReceiver:ridgeWaterReceiver,inletTransition:transition,goldenLight:goldenLight)
    }

    /// The browser adapter supplies these constants inside its square, not
    /// actual worldwide bank distances. Only the frozen local pair may use them.
    struct WaterOpticsEvidence:Encodable,Sendable {
        let transform="original-browser"
        let scope:String
        let bankMetres=0,trustInside=1
        let geometryChanged=false
        let classificationChanged:Bool
    }

    struct Report:Encodable {
        let scene="fixed-lofoten-scenery"
        let rendered=false
        let noAircraft=true
        let nearFarMetres=SceneryCapture.clip
        let planSHA256:String
        let shot:Shot
        let requestedDrawable=FramedCapture.Drawable()
        let weather:String
        let sun:[Double]
        let cloudPhase:CloudLaunchPhase?
        let cloudDensityMultiplier,cirrusStrength:Double
        let surface:FlightCapture.Surface
        let photo:PairedPhotoRaster.Evidence?
        let terrainOuter:SceneryOuterRing.Evidence?
        let terrainOuterPhoto:SceneryOuterPhoto.Evidence?
        let terrainOuterSeam:SceneryOuterSeam.Evidence?
        let skyEnvelope:SkyEnvelope?
        let fineTerrain:SceneryFineTerrain.Evidence?
        let ridgePhotoLand:RidgePhotoLand?
        let ridgeWaterReceiver:RidgeWaterReceiverMetal.Evidence?
        let shoreRaster:PairedShoreRaster.Evidence?
        let shoreSurvey:PairedShoreRaster.SurveyEvidence?
        let pairedWaterOptics:WaterOpticsEvidence?
        let inletTransition,heldSurface:TransitionEvidence?
        let goldenLight:GoldenLightEvidence?
        let terrainAerial,wetTerrainSun,terrainNormals,terrainLandLighting,sourceDaylightSky:Bool
    }
    var report:Report {
        Report(planSHA256:planSHA256,shot:shot,weather:start.weather.rawValue,
               sun:[start.sun.x,start.sun.y],cloudPhase:cloudPhase,
               cloudDensityMultiplier:start.weather.style.densityMultiplier,cirrusStrength:start.weather.style.cirrusStrength,
               surface:.init(pair),photo:photo?.evidence,terrainOuter:outer?.evidence,terrainOuterPhoto:outerPhoto?.evidence,terrainOuterSeam:outerSeam ? .init():nil,skyEnvelope:skyEnvelope,fineTerrain:fineTerrain?.evidence,ridgePhotoLand:ridgePhotoLand,ridgeWaterReceiver:ridgeWaterEvidence,shoreRaster:shoreRaster?.evidence,shoreSurvey:shoreSurvey ? .init():nil,pairedWaterOptics:waterEvidence,inletTransition:inletEvidence,heldSurface:heldEvidence,goldenLight:goldenLight?.evidence,terrainAerial:haze,wetTerrainSun:wetSun,terrainNormals:normals,terrainLandLighting:landLighting,sourceDaylightSky:daylightSky)
    }

    struct Record:Encodable,Sendable {
        let version=1
        let scene="fixed-lofoten-scenery"
        let renderer="experimental-hdr"
        let gpuCompleted=true
        let fallback=false
        let loadedAirframe=false
        let airframeDraws=0
        let simulationTimeSeconds=0.0
        let nearFarMetres=SceneryCapture.clip
        let width=SceneryCapture.width,height=SceneryCapture.height
        let ocean=true,classifiedWater=true
        let shot,planSHA256,sha256,weather,cloudField:String
        let fov:Double
        let eye,forward,up,right:[Float]
        let sun:[Double]
        let cloudPhase:CloudLaunchPhase?
        let cloudDensityMultiplier,cirrusStrength:Double
        let zeroDeltaWarmupDraws:Int
        let raster:FlightCapture.Raster
        let surface:FlightCapture.Surface
        let bloomMipSizes:[[Int]]
        let outputTransfer:FlightCapture.Output
        let terrainPhotoRaster:PairedPhotoRaster.Evidence?
        let terrainOuter:SceneryOuterRing.Evidence?
        let terrainOuterPhoto:SceneryOuterPhoto.Evidence?
        let terrainOuterSeam:SceneryOuterSeam.Evidence?
        let terrainAerial:FlightCapture.TerrainAerial?
        let wetTerrainSun:FlightCapture.WetTerrainSun?
        let terrainNormals:PairedTerrainNormalMetal.Evidence?
        let fineTerrain:SceneryFineTerrain.Evidence?
        let terrainLandLighting:PairedLandLightingMetal.Evidence?
        let daylightSky:FlightDaylightSkyMetal.Evidence?
        let skyEnvelope:SkyEnvelope?
        let shoreRaster:PairedShoreRaster.Evidence?
        let shoreSurvey:PairedShoreRaster.SurveyEvidence?
        let pairedWaterOptics:WaterOpticsEvidence?
        let inletTransition,heldSurface:TransitionEvidence?
        let goldenLight:GoldenLightEvidence?
        let ridgeWaterReceiver:RidgeWaterReceiverMetal.Evidence?
        let cloudTemporal:FramedMotion.Temporal?
    }

    func save(png:Data,record:Record)throws {
        let error=FramedCapture.Issue("Scenery capture may only write a new verified result directory without crossing the disk floor.")
        let fs=FileManager.default
        let parent=output.deletingLastPathComponent()
        let bytes=try JSONEncoder().encode(record)
        guard (1...24_000_000).contains(png.count),(1...32_768).contains(bytes.count),
              record.sha256==LocalDigest.sha256(png),!fs.fileExists(atPath:output.path),
              (try parent.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity ?? 0)>=Self.minimumFree else {throw error}
        let pending=parent.appendingPathComponent(".tailfin-scene-"+UUID().uuidString,isDirectory:true)
        try fs.createDirectory(at:pending,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? fs.removeItem(at:pending)}
        try png.write(to:pending.appendingPathComponent("scene.png"),options:.withoutOverwriting)
        try bytes.write(to:pending.appendingPathComponent("receipt.json"),options:.withoutOverwriting)
        try fs.moveItem(at:pending,to:output)
    }

}
