import Foundation

public enum ShowcaseSourceFrame:Equatable,Sendable {
    case losslessPNG, draftJPEG
    public var ffmpegDecoder:String {self == .draftJPEG ? "mjpeg":"png"}
    public var report:String {self == .draftJPEG ? "source-x264-mjpeg-q98":"source-x264-png"}
}

/// The optional capture archive chooses the render path. An explicit HDR
/// request is an assertion, never permission to silently record a legacy take.
public struct ShowcaseRendering {
    public enum CloudShadow:String,Codable,Equatable,Sendable {
        case daylight="original-daylight", original="original-browser"
        public func admitsMappedCuts(_ mapped:Set<Int>,packed:Set<Int>)->Bool {
            self == .daylight || mapped.isEmpty || mapped==packed
        }
    }
    public enum Issue:LocalizedError {
        case options,archive,airframe,nightCloudShadow,mappedCloudShadow,mappedNightLights,mappedSpectralWater,mappedCityAerial,mappedCityCurvature,mappedCityShadowFocus,mappedCityShadowCadence,mappedCityShrink,mappedCityGround,mappedCityIrradiance,mappedCityRoofPhoto,mappedCityStreet,mappedHarborWetGate,mappedHarborIrradiance,mappedHarborPhotography,mappedHarborSolar,mappedHarborAerial,mappedHarborCloud,mappedCityPriority,mappedCityRoofPlant,mappedManhattanSites,mappedManhattanMaterial,mappedBrooklynBridge,mappedCoveredBridges,mappedCoveredMonuments,mappedAuthoredCityMaterials
        public var errorDescription:String? {
            switch self {
            case .options: "After the dimensions, use [ARCHIVE] [--renderer experimental-hdr] [--airframe-rig enabled] [--airframe-optics experimental] [--video-raster original-ultra] [--ffmpeg /path/to/ffmpeg] [--fast] [--director-cloud-phase original-browser] [--director-camera-cloud original-browser] [--director-display original-browser] [--director-bloom original-browser] [--director-sky original-browser] [--director-terrain-aerial original-browser] [--director-terrain-sun original-browser] [--director-land-climate original-browser] [--director-ground-light original-browser] [--director-cloud-shadow original-daylight|original-browser] [--director-geometric-bump original-browser] [--director-thermal-basin original-browser] [--director-night-lights original-browser] [--director-exterior-precipitation original-browser] [--director-spectral-water original-browser] [--director-city-aerial original-browser] [--director-city-curvature original-browser] [--director-city-shadow-focus original-browser] [--director-city-shadow-cadence original-browser] [--director-city-shrink original-browser] [--director-city-ground original-browser] [--director-city-priority original-browser] [--director-city-roof-plant original-browser] [--director-city-manhattan original-browser] [--director-city-manhattan-material original-browser] [--director-city-brooklyn original-browser] [--director-city-bridges original-browser] [--director-city-monuments original-browser] [--director-city-authored-material original-browser] [--director-city-irradiance original-browser] [--director-city-roof-photo original-browser] [--director-city-street-reflection original-browser] [--director-harbor-wet-gate original-browser] [--director-harbor-irradiance original-browser] [--director-harbor-photo original-browser] [--director-harbor-solar original-browser] [--director-harbor-aerial original-browser] [--director-harbor-cloud-shadow original-browser]. Optics require the rig; draft requires local ffmpeg; camera response requires the covered original director phase; original display also requires that camera response and the full Ultra raster, and original bloom requires original display. Covered exterior precipitation requires original camera response and Ultra. Covered city aerial requires the original terrain aerial pass and mapped city geometry. Original sky, terrain aerial perspective, terrain sun, land climate, ground light, cloud shadow and geometric bump require covered original phase and the full Ultra raster. The covered thermal basin requires those inputs plus original terrain sun, ground light and cloud shadow."
            case .archive: "Director and experimental HDR recordings require a covered capture archive."
            case .airframe: "The local model does not have the complete rig and material bindings requested for this aircraft."
            case .nightCloudShadow: "Original daylight cloud shadow requires sun elevation at or above -4° in every covered draw. Use original-browser for an admitted lunar take."
            case .mappedCityCurvature: "Original city curvature requires a covered Ultra mapped take with admitted building geometry."
            case .mappedHarborCloud: "Original reflected-city cloud shadow requires the covered reflected solar material and original mapped cloud lighting."
            case .mappedHarborAerial: "Original reflected-city aerial perspective requires the covered reflected material and the matching visible city aerial pass."
            case .mappedHarborSolar: "Original reflected-city solar shading requires both the covered reflected photo material and the original visible city shadow schedule."
            case .mappedHarborPhotography: "Original reflected-city photos require the completed covered roof/street maps and a lit wet harbor cut."
            case .mappedHarborIrradiance: "Original harbor city irradiance requires the original visible city light and a wet mapped cut with building geometry."
            case .mappedHarborWetGate: "Original harbor activation requires the exact indexed vector surface masks for every covered cut."
            case .mappedCityStreet: "Original visible street reflections require covered city curvature, roof imagery and irradiance."
            case .mappedCityRoofPhoto: "Original city roof photos require the complete indexed city and packed middle/detail imagery on every cut."
            case .mappedCityIrradiance: "Original city irradiance requires covered mapped city geometry and the admitted original surface lighting pass."
            case .mappedAuthoredCityMaterials: "Original authored landmark materials require covered stock monuments or bridges and the complete original city lighting and photographs."
            case .mappedCoveredMonuments: "Original covered monuments need a locked city focus, complete packed support under their footprints and the bounded authored geometry budget."
            case .mappedCoveredBridges: "Original covered bridges need a locked city focus, complete packed elevation across their span, and an unmodified sea/beacon datum."
            case .mappedBrooklynBridge: "The original covered Brooklyn Bridge requires a locked city focus near the bridge and complete packed elevation coverage along its span."
            case .mappedManhattanMaterial: "The original covered tower material requires admitted Manhattan geometry and the original covered city roof, street and illuminant inputs."
            case .mappedManhattanSites: "Original covered Manhattan sites require complete packed terrain and a locked city focus covering Empire State or One World Trade."
            case .mappedCityRoofPlant: "Original covered roof equipment requires the ranked city archive, original terrain anchoring and building height falloff."
            case .mappedCityPriority: "Original city priority requires a complete covered Ultra mapped take with admitted ranked building geometry."
            case .mappedCityGround: "Original city footing requires complete packed DEM support at every admitted building footprint."
            case .mappedCityShrink: "Original city height fade requires a sealed Ultra mapped take with admitted building footprints."
            case .mappedCityShadowCadence: "Original city shadow cadence requires a sealed mapped take and each later cut to have a verified geographic reset."
            case .mappedCityShadowFocus: "Original city shadow focus requires the locked city survey point inside a complete covered DEM, with mapped building geometry."
            case .mappedCityAerial: "Original city haze requires the complete mapped take with at least one cut containing admitted building geometry."
            case .mappedSpectralWater: "Original spectral water requires all mapped cut archives and admitted packed source imagery/elevation."
            case .mappedNightLights: "Original night-light scheduling requires a complete mapped archive and original covered phase."
            case .mappedCloudShadow: "Covered original lunar cloud lighting requires mapped receivers on every admitted packed cut, or on none of them."
            }
        }
    }
    public let archive:URL?
    public let rig,optics:Bool
    public let raster:ShowcaseExportPolicy.Raster
    public let sourceEncoder:URL?
    public let sourceFrame:ShowcaseSourceFrame
    public let sourcePhase,sourceCamera,sourceDisplay,sourceBloom,sourceSky,sourceAerial,sourceTerrainSun,sourceLandClimate,sourceGroundLight,sourceGeometricBump,sourceThermalBasin,sourceNightLights,sourceExteriorPrecipitation,sourceSpectralWater,sourceCityAerial,sourceCityCurvature,sourceCityShadowFocus,sourceCityShadowCadence,sourceCityShrink,sourceCityGround,sourceCityPriority,sourceCityRoofPlant,sourceCityManhattan,sourceCityManhattanMaterial,sourceCityBrooklyn,sourceCityBridges,sourceCityMonuments,sourceCityAuthoredMaterial,sourceCityIrradiance,sourceCityRoofPhoto,sourceCityStreet,sourceHarborWetGate,sourceHarborIrradiance,sourceHarborPhotography,sourceHarborSolar,sourceHarborAerial,sourceHarborCloud:Bool
    public var sourceCityCustomMaterial:Bool {sourceCityManhattanMaterial || sourceCityAuthoredMaterial}
    public let cloudShadow:CloudShadow?
    public var sourceCloudShadow:Bool {cloudShadow != nil}
    public var sourceLunarCloudShadow:Bool {cloudShadow == .original}
    public var hdr:Bool {archive != nil}

    public init(options:ArraySlice<String>,director:Bool)throws {
        var remaining=options
        if let first=remaining.first,!first.hasPrefix("--"),!first.isEmpty {
            archive=URL(fileURLWithPath:remaining.removeFirst(),isDirectory:true)
        } else {archive=nil}
        var requireHDR=false,rig=false,optics=false,sourcePhase=false,sourceCamera=false,sourceDisplay=false,sourceBloom=false,sourceSky=false,sourceAerial=false,sourceTerrainSun=false,sourceLandClimate=false,sourceGroundLight=false,sourceGeometricBump=false,sourceThermalBasin=false,sourceNightLights=false,sourceExteriorPrecipitation=false,sourceSpectralWater=false,sourceCityAerial=false,sourceCityCurvature=false,sourceCityShadowFocus=false,sourceCityShadowCadence=false,sourceCityShrink=false,sourceCityGround=false,sourceCityPriority=false,sourceCityRoofPlant=false,sourceCityManhattan=false,sourceCityManhattanMaterial=false,sourceCityBrooklyn=false,sourceCityBridges=false,sourceCityMonuments=false,sourceCityAuthoredMaterial=false,sourceCityIrradiance=false,sourceCityRoofPhoto=false,sourceCityStreet=false,sourceHarborWetGate=false,sourceHarborIrradiance=false,sourceHarborPhotography=false,sourceHarborSolar=false,sourceHarborAerial=false,sourceHarborCloud=false
        var cloudShadow:CloudShadow?
        var raster=ShowcaseExportPolicy.Raster.nativeDefault
        var sourceEncoder:URL?
        var sourceFrame=ShowcaseSourceFrame.losslessPNG
        while let option=remaining.popFirst() {
            if option=="--fast" {
                guard sourceFrame == .losslessPNG else {throw Issue.options}
                sourceFrame = .draftJPEG
                continue
            }
            guard let value=remaining.popFirst() else {throw Issue.options}
            switch (option,value) {
            case ("--renderer","experimental-hdr") where !requireHDR: requireHDR=true
            case ("--airframe-rig","enabled") where !rig: rig=true
            case ("--airframe-optics","experimental") where !optics: optics=true
            case ("--video-raster","original-ultra") where raster == .nativeDefault: raster = .originalUltra
            case ("--director-cloud-phase","original-browser") where director && !sourcePhase: sourcePhase=true
            case ("--director-camera-cloud","original-browser") where director && !sourceCamera: sourceCamera=true
            case ("--director-display","original-browser") where director && !sourceDisplay: sourceDisplay=true
            case ("--director-bloom","original-browser") where director && !sourceBloom: sourceBloom=true
            case ("--director-sky","original-browser") where director && !sourceSky: sourceSky=true
            case ("--director-terrain-aerial","original-browser") where director && !sourceAerial: sourceAerial=true
            case ("--director-terrain-sun","original-browser") where director && !sourceTerrainSun: sourceTerrainSun=true
            case ("--director-land-climate","original-browser") where director && !sourceLandClimate: sourceLandClimate=true
            case ("--director-ground-light","original-browser") where director && !sourceGroundLight: sourceGroundLight=true
            case ("--director-city-curvature","original-browser") where director && !sourceCityCurvature: sourceCityCurvature=true
            case ("--director-city-shadow-focus","original-browser") where director && !sourceCityShadowFocus: sourceCityShadowFocus=true
            case ("--director-city-shadow-cadence","original-browser") where director && !sourceCityShadowCadence: sourceCityShadowCadence=true
            case ("--director-city-shrink","original-browser") where director && !sourceCityShrink: sourceCityShrink=true
            case ("--director-city-ground","original-browser") where director && !sourceCityGround: sourceCityGround=true
            case ("--director-city-priority","original-browser") where director && !sourceCityPriority: sourceCityPriority=true
            case ("--director-city-roof-plant","original-browser") where director && !sourceCityRoofPlant: sourceCityRoofPlant=true
            case ("--director-city-manhattan","original-browser") where director && !sourceCityManhattan: sourceCityManhattan=true
            case ("--director-city-manhattan-material","original-browser") where director && !sourceCityManhattanMaterial: sourceCityManhattanMaterial=true
            case ("--director-city-brooklyn","original-browser") where director && !sourceCityBrooklyn: sourceCityBrooklyn=true
            case ("--director-city-bridges","original-browser") where director && !sourceCityBridges: sourceCityBridges=true
            case ("--director-city-monuments","original-browser") where director && !sourceCityMonuments: sourceCityMonuments=true
            case ("--director-city-authored-material","original-browser") where director && !sourceCityAuthoredMaterial: sourceCityAuthoredMaterial=true
            case ("--director-city-irradiance","original-browser") where director && !sourceCityIrradiance: sourceCityIrradiance=true
            case ("--director-city-roof-photo","original-browser") where director && !sourceCityRoofPhoto: sourceCityRoofPhoto=true
            case ("--director-city-street-reflection","original-browser") where director && !sourceCityStreet: sourceCityStreet=true
            case ("--director-harbor-wet-gate","original-browser") where director && !sourceHarborWetGate: sourceHarborWetGate=true
            case ("--director-harbor-irradiance","original-browser") where director && !sourceHarborIrradiance: sourceHarborIrradiance=true
            case ("--director-harbor-photo","original-browser") where director && !sourceHarborPhotography: sourceHarborPhotography=true
            case ("--director-harbor-solar","original-browser") where director && !sourceHarborSolar: sourceHarborSolar=true
            case ("--director-harbor-aerial","original-browser") where director && !sourceHarborAerial: sourceHarborAerial=true
            case ("--director-harbor-cloud-shadow","original-browser") where director && !sourceHarborCloud: sourceHarborCloud=true
            case ("--director-city-aerial","original-browser") where director && !sourceCityAerial: sourceCityAerial=true
            case ("--director-spectral-water","original-browser") where director && !sourceSpectralWater: sourceSpectralWater=true
            case ("--director-exterior-precipitation","original-browser") where director && !sourceExteriorPrecipitation: sourceExteriorPrecipitation=true
            case ("--director-night-lights","original-browser") where director && !sourceNightLights: sourceNightLights=true
            case ("--director-thermal-basin","original-browser") where director && !sourceThermalBasin: sourceThermalBasin=true
            case ("--director-geometric-bump","original-browser") where director && !sourceGeometricBump: sourceGeometricBump=true
            case ("--director-cloud-shadow",let mode) where director && cloudShadow==nil:
                guard let chosen=CloudShadow(rawValue:mode) else {throw Issue.options}
                cloudShadow=chosen
            case ("--ffmpeg",let path) where sourceEncoder==nil:
                guard path.hasPrefix("/"),URL(fileURLWithPath:path).lastPathComponent=="ffmpeg" else {throw Issue.options}
                sourceEncoder=URL(fileURLWithPath:path)
            default: throw Issue.options
            }
        }
        guard (!optics || rig),(!sourceCamera || sourcePhase),
              (!sourceDisplay || (sourceCamera && raster == .originalUltra)),(!sourceBloom || sourceDisplay),
              (!(sourceSky || sourceAerial || sourceTerrainSun || sourceLandClimate || sourceGroundLight || sourceGeometricBump || sourceNightLights || sourceSpectralWater || sourceCityCurvature || sourceCityShadowFocus || sourceCityShrink || sourceCityGround || sourceCityPriority || sourceCityRoofPhoto || sourceHarborWetGate || cloudShadow != nil) || (sourcePhase && raster == .originalUltra)),
              (!sourceCityAerial || sourceAerial),
              (!(sourceCityRoofPlant || sourceCityManhattan || sourceCityBrooklyn || sourceCityBridges || sourceCityMonuments) || (sourceCityPriority && sourceCityGround && sourceCityShrink)),
              (!sourceCityManhattanMaterial || (sourceCityManhattan && sourceCityStreet)),
              (!sourceCityAuthoredMaterial || ((sourceCityMonuments || sourceCityBridges || sourceCityBrooklyn) && sourceCityStreet)),
              (!sourceCityIrradiance || sourceGroundLight),
              (!sourceHarborIrradiance || (sourceHarborWetGate && sourceCityIrradiance)),
              (!sourceHarborPhotography || (sourceHarborIrradiance && sourceCityStreet)),
              (!sourceHarborSolar || (sourceHarborPhotography && sourceCityShadowCadence)),
              (!sourceHarborAerial || (sourceHarborPhotography && sourceCityAerial)),
              (!sourceHarborCloud || (sourceHarborSolar && cloudShadow == .original)),
              (!sourceCityStreet || (sourceCityCurvature && sourceCityRoofPhoto && sourceCityIrradiance)),
              (!sourceCityShadowCadence || (sourceCityShadowFocus && sourceCityCurvature)),
              (!sourceExteriorPrecipitation || (sourceCamera && raster == .originalUltra)),
              (!sourceThermalBasin || (sourceTerrainSun && sourceGroundLight && cloudShadow == .original)),
              sourceFrame == .losslessPNG || sourceEncoder != nil else {throw Issue.options}
        guard archive != nil || !(director || requireHDR || raster == .originalUltra || sourceEncoder != nil) else {throw Issue.archive}
        self.rig=rig;self.optics=optics;self.raster=raster;self.sourceEncoder=sourceEncoder;self.sourceFrame=sourceFrame;self.sourcePhase=sourcePhase;self.sourceCamera=sourceCamera;self.sourceDisplay=sourceDisplay;self.sourceBloom=sourceBloom;self.sourceSky=sourceSky;self.sourceAerial=sourceAerial;self.sourceTerrainSun=sourceTerrainSun;self.sourceLandClimate=sourceLandClimate;self.sourceGroundLight=sourceGroundLight;self.sourceGeometricBump=sourceGeometricBump;self.sourceThermalBasin=sourceThermalBasin;self.sourceNightLights=sourceNightLights;self.sourceExteriorPrecipitation=sourceExteriorPrecipitation;self.sourceSpectralWater=sourceSpectralWater;self.sourceCityAerial=sourceCityAerial;self.sourceCityCurvature=sourceCityCurvature;self.sourceCityShadowFocus=sourceCityShadowFocus;self.sourceCityShadowCadence=sourceCityShadowCadence;self.sourceCityShrink=sourceCityShrink;self.sourceCityGround=sourceCityGround;self.sourceCityPriority=sourceCityPriority;self.sourceCityRoofPlant=sourceCityRoofPlant;self.sourceCityManhattan=sourceCityManhattan;self.sourceCityManhattanMaterial=sourceCityManhattanMaterial;self.sourceCityBrooklyn=sourceCityBrooklyn;self.sourceCityBridges=sourceCityBridges;self.sourceCityMonuments=sourceCityMonuments;self.sourceCityAuthoredMaterial=sourceCityAuthoredMaterial;self.sourceCityIrradiance=sourceCityIrradiance;self.sourceCityRoofPhoto=sourceCityRoofPhoto;self.sourceCityStreet=sourceCityStreet;self.sourceHarborWetGate=sourceHarborWetGate;self.sourceHarborIrradiance=sourceHarborIrradiance;self.sourceHarborPhotography=sourceHarborPhotography;self.sourceHarborSolar=sourceHarborSolar;self.sourceHarborAerial=sourceHarborAerial;self.sourceHarborCloud=sourceHarborCloud;self.cloudShadow=cloudShadow
    }

    public func validateBindings(model:AirframeMesh,profile:FlightAirframe)throws {
        if rig && !model.admitsSwitch(to:profile,optics:optics) {throw Issue.airframe}
    }

    /// Written only after the stream has passed AVFoundation verification.
    public func summary(_ policy:ShowcaseExportPolicy)->String {
        let path=hdr ? "archive/experimental-hdr" : "paired/legacy"
        let fullRaster=policy.raster == .originalUltra ? " \(policy.width)×\(policy.height) full HDR scene/depth=Ultra":""
        let encoderNote=sourceEncoder == nil ? "":" encoder="+sourceFrame.report
        let phaseNote=sourcePhase ? " cloud-phase=original-browser":""
        let cameraNote=sourceCamera ? " camera-cloud=original-browser":""
        let displayNote=sourceDisplay ? " display=original-browser ACES/sRGB drawable":""
        let bloomNote=sourceBloom ? " bloom=original-browser (five mips)":""
        let skyNote=sourceSky ? " sky=original-browser":""
        let aerialNote=sourceAerial ? " terrain-aerial=original-browser":""
        let terrainSunNote=sourceTerrainSun ? " terrain-sun=original-packed-middle":""
        let landNote=sourceLandClimate ? " land-climate=original-geographic":""
        let groundLightNote=sourceGroundLight ? " ground-light=original-surface-sun":""
        let bumpNote=sourceGeometricBump ? " geometric-bump=original-triangle-normal":""
        let thermalNote=sourceThermalBasin ? " thermal-basin=original-resolved-surface":""
        let nightNote=sourceNightLights ? " night-lights=original-cut-schedule":""
        let precipitationNote=sourceExteriorPrecipitation ? " precipitation=original-exterior-motion":""
        let spectralWaterNote=sourceSpectralWater ? " spectral-water=original-supported-packed":""
        let cityAerialNote=sourceCityAerial ? " city-aerial=original-covered":""
        let cityCurvatureNote=sourceCityCurvature ? " city-curvature=original-eye":""
        let cityFocusNote=sourceCityShadowFocus ? " city-shadow=original-survey-focus":""
        let cityCadenceNote=sourceCityShadowCadence ? " city-shadow-cadence=original":""
        let cityShrinkNote=sourceCityShrink ? " city-shrink=original-footprint":""
        let cityGroundNote=sourceCityGround ? " city-ground=original-packed-footing":""
        let cityPriorityNote=sourceCityPriority ? " city-priority=original-ranked-per-tile":""
        let cityRoofPlantNote=sourceCityRoofPlant ? " city-roof-plant=original-covered-candidates":""
        let cityManhattanNote=sourceCityManhattan ? " city-manhattan=original-covered-tower-geometry":""
        let cityManhattanMaterialNote=sourceCityManhattanMaterial ? " city-manhattan-material=original-custom-surface":""
        let cityBrooklynNote=sourceCityBrooklyn ? " city-brooklyn=original-covered-sea-datum-geometry":""
        let cityBridgesNote=sourceCityBridges ? " city-bridges=original-covered-sea-datum-geometry":""
        let cityMonumentsNote=sourceCityMonuments ? " city-monuments=original-covered-authored-geometry":""
        let cityAuthoredMaterialNote=sourceCityAuthoredMaterial ? " city-authored-material=original-custom-surface":""
        let cityIrradianceNote=sourceCityIrradiance ? " city-light=original-surface-irradiance":""
        let cityRoofNote=sourceCityRoofPhoto ? " city-roof=original-tier-photos":""
        let cityStreetNote=sourceCityStreet ? " city-street=original-detail-reflection":""
        let harborWetNote=sourceHarborWetGate ? " harbor-activation=original-indexed-water":""
        let harborLightNote=sourceHarborIrradiance ? " harbor-light=original-surface-irradiance":""
        let harborPhotoNote=sourceHarborPhotography ? " harbor-photo=original-reflected-tiers":""
        let harborSolarNote=sourceHarborSolar ? " harbor-solar=original-current-city-atlas":""
        let harborAerialNote=sourceHarborAerial ? " harbor-aerial=original-main-eye":""
        let harborCloudNote=sourceHarborCloud ? " harbor-cloud-shadow=original-pre-bake-cache":""
        let cloudShadowNote=cloudShadow.map {" cloud-shadow="+$0.rawValue} ?? ""
        return "Showcase: \(policy.frames) frames at \(policy.fps) fps; renderer=\(path) rig=\(rig) optics=\(optics) output=H.264/Rec.709 SDR, silent"+fullRaster+encoderNote+phaseNote+cameraNote+displayNote+bloomNote+skyNote+aerialNote+terrainSunNote+landNote+groundLightNote+cloudShadowNote+bumpNote+thermalNote+nightNote+precipitationNote+spectralWaterNote+cityAerialNote+cityCurvatureNote+cityFocusNote+cityCadenceNote+cityShrinkNote+cityGroundNote+cityPriorityNote+cityRoofPlantNote+cityManhattanNote+cityManhattanMaterialNote+cityBrooklynNote+cityBridgesNote+cityMonumentsNote+cityAuthoredMaterialNote+cityIrradianceNote+cityRoofNote+cityStreetNote+harborWetNote+harborLightNote+harborPhotoNote+harborSolarNote+harborAerialNote+harborCloudNote
    }
}
