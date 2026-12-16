import Foundation
import TailfinCore

/// A single frozen launch through the *same* flight renderer. Unlike recording a
/// showcase this never needs an archive, a network provider, or a timed keypress.
struct FramedCapture {
    struct Issue: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }
    let frame: FlightPlaceCode.Frame
    let view: PreparedFlyby
    let model: AirframeMesh
    let paint: LocalAirlinerPaint?
    let pair: SurfaceStream.Snapshot
    let albumFolder: URL
    let ocean, classifiedWater: Bool
    let horizonSegments:Int
    let cloudPhase:CloudLaunchPhase?
    let outputTransform:FlightDisplayTransform
    let airbusExterior:Bool
    let drawable:Drawable?
    let sourceBloom:Bool
    let airbusSelfShadow:Bool
    let sourceTerrainAerial:Bool
    let sourceOceanTerrainSun:Bool
    let photoRaster:PairedPhotoRaster?

    /// The comparison is defined only at the previously pinned 2,000 × 1,300 viewport.
    /// This is an actual drawable and scene requirement, never a resizing instruction.
    struct Drawable:Encodable,Sendable {
        let width=2000,height=1300
        let quality=FlightQuality.high.rawValue
        static func parse(_ value:String?)throws -> Self? {
            guard let value else {return nil}
            guard value=="2000x1300" else {throw Issue("The matched drawable must be exactly 2000x1300.")}
            return Self()
        }
        func matches(width:Int,height:Int)->Bool {width==self.width && height==self.height}
        var usesFullScene:Bool {
            FlightQuality.high.sceneSize(drawableWidth:width,drawableHeight:height)==SIMD2(width,height)
        }
    }

    private static let expected: Set<String> = [
        "--capture-framed-once", "--framed-flyby", "--world-surface", "--airframe",
        "--airframe-rig", "--airframe-optics", "--renderer", "--album"
    ]

    static func prepare(_ args: [String]) async throws -> Self {
        let error = Issue("Framed capture requires local surface, Flyby, model with rig and optics, experimental HDR and a new or empty album.")
        guard (16...40).contains(args.count),args.count.isMultiple(of:2) else { throw error }
        var fields: [String:String] = [:]
        for i in stride(from: 0, to: args.count, by: 2) {
            guard fields[args[i]] == nil, !args[i+1].isEmpty else { throw error }
            fields[args[i]] = args[i+1]
        }
        let extra = Set(fields.keys).subtracting(expected)
        guard expected.isSubset(of: fields.keys),
              extra.isSubset(of: ["--ocean-surface","--airliner-paint","--ocean-horizon","--cloud-phase","--output-transform","--airbus-exterior-optics","--capture-drawable","--source-bloom","--airbus-self-shadow","--terrain-aerial","--wet-terrain-sun","--terrain-photo-raster"]),
              fields["--airbus-exterior-optics"] == nil || fields["--airbus-exterior-optics"] == "experimental",
              fields["--output-transform"] == nil || (fields["--output-transform"] == "original-browser" && fields["--cloud-phase"] != nil),
              fields["--cloud-phase"] == nil || fields["--cloud-phase"] == "original-flyby",
              fields["--ocean-horizon"] == nil || (fields["--ocean-horizon"] == "experimental" && fields["--ocean-surface"] == "experimental"),
              fields["--ocean-surface"] == nil || fields["--ocean-surface"] == "experimental",
              fields["--capture-framed-once"] == "enabled", fields["--renderer"] == "experimental-hdr",
              fields["--airframe-rig"] == "enabled", fields["--airframe-optics"] == "experimental",
              let code = fields["--framed-flyby"], let frame = FlightPlaceCode.decodeFrame(code),
              let world = fields["--world-surface"], let modelFile = fields["--airframe"],
              let album = fields["--album"] else { throw error }
        let drawable=try Drawable.parse(fields["--capture-drawable"])
        if fields["--terrain-photo-raster"] != nil {
            guard drawable != nil,fields["--ocean-horizon"]==nil else {
                throw Issue("Detailed photo needs the full matched drawable without procedural continuation.")
            }
        }
        let sourceOceanTerrainSun=fields["--wet-terrain-sun"] != nil
        guard !sourceOceanTerrainSun || (fields["--wet-terrain-sun"] == "original-browser" &&
                                         fields["--ocean-surface"] == "experimental" &&
                                         drawable != nil && fields["--ocean-horizon"] == nil) else {
            throw Issue("Wet terrain sun needs the full matched drawable, classified local ocean and no procedural continuation.")
        }
        let sourceTerrainAerial=fields["--terrain-aerial"] != nil
        guard !sourceTerrainAerial || (fields["--terrain-aerial"] == "original-browser" &&
                                       drawable != nil && fields["--ocean-horizon"] == nil) else {
            throw Issue("Source terrain aerial perspective needs the full matched drawable and no procedural ocean continuation.")
        }
        let sourceBloom=fields["--source-bloom"] != nil
        guard !sourceBloom || (fields["--source-bloom"] == "original-browser" &&
                              fields["--output-transform"] == "original-browser" && drawable != nil) else {
            throw Issue("Source bloom needs the original-browser output and the full 2000x1300 drawable.")
        }
        let airbusSelfShadow=fields["--airbus-self-shadow"] != nil
        guard !airbusSelfShadow || (fields["--airbus-self-shadow"] == "experimental" &&
                                   fields["--airbus-exterior-optics"] == "experimental" && drawable != nil) else {
            throw Issue("The A350 self-shadow diagnostic needs the exterior material option and the full matched drawable.")
        }
        guard drawable?.usesFullScene ?? true else {throw Issue("The matched HDR scene budget cannot preserve the exact drawable.")}
        let folder = URL(fileURLWithPath: album, isDirectory: true).standardizedFileURL
        if FileManager.default.fileExists(atPath: folder.path) {
            let meta = try folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard meta.isDirectory == true, meta.isSymbolicLink != true,
                  try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty else { throw error }
        }
        let input = try LocalSurfaceInput.open(URL(fileURLWithPath: world, isDirectory: true))
        let location = SIMD2(frame.lat, frame.lon)
        // Normal flight resolves the framed target against the initial base
        // window; do not change the target as higher-resolution tiles arrive.
        let base = try await input.initial(location)
        let flight = try PreparedFlyby.make(frame, anchor: input.anchor, mesh: base.surface.mesh)
        let detailed = try await input.initial(location, checkDetail: true)
        guard let expectedLevel = input.detail, expectedLevel != input.base,
              detailed.status == .detail, detailed.surface.level == expectedLevel,
              let ground = detailed.surface.mesh.height(at: SIMD2(flight.position.x,flight.position.z)),
              flight.position.y >= ground + 65 else { throw Issue("A complete local detail pair and clear launch position are required.") }
        guard !sourceOceanTerrainSun || (input.hasWaterCoverage && PairedWaterSunMetal.admits(detailed.surface)) else {
            throw Issue("Wet terrain sun needs the exact classified 257-square paired Lofoten inputs.")
        }
        let photoRaster=try fields["--terrain-photo-raster"].map {
            try PairedPhotoRaster.open(URL(fileURLWithPath:$0,isDirectory:true),for:detailed.surface)
        }
        let mesh: AirframeMesh, paint: LocalAirlinerPaint?
        let file = URL(fileURLWithPath: modelFile)
        if let folder = fields["--airliner-paint"] {
            guard frame.airframe == .heavy else {throw AirframeLiveFinish.Issue.material}
            let painted = try LocalAirlinerPaint.load(URL(fileURLWithPath: folder, isDirectory: true), file: file)
            mesh = painted.0; paint = painted.1
        } else {
            mesh = try AirframeMesh.read(file: file, optics: true)
            paint = nil
        }
        guard mesh.admitsSwitch(to: frame.airframe, optics: true) else {
            throw Issue("The supplied rig, optics or aircraft do not match the Flyby.")
        }
        var horizon=0
        if fields["--ocean-horizon"] != nil {
            let arcs=OceanHorizon.classifiedSegments(detailed.surface.mesh,rgba:detailed.surface.rgba)
            guard input.hasWaterCoverage,!arcs.isEmpty else {throw Issue("The procedural horizon needs a positively classified sea-level perimeter.")}
            horizon=OceanHorizon.admits(detailed.surface.mesh) ? 4*(detailed.surface.mesh.count-1) : arcs.count
        }
        var phase:CloudLaunchPhase?
        if fields["--cloud-phase"] != nil {
            let spawn=SIMD2(flight.position.x,flight.position.z)
            let style=flight.weather.style
            // The original rebases to the Flyby point. A translated or
            // differently scaled native chart is not an exact field lock.
            guard hypot(spawn.x,spawn.y)<1e-6,flight.weather != .skyClear,
                  let verified=CloudLaunchPhase.originalFlyby(latitude:frame.lat,longitude:frame.lon,aircraft:.zero,
                                                                windMetresPerSecond:SIMD2(style.windX,style.windZ))
            else {throw Issue("Original Flyby phase needs an exactly anchored, cloudy local launch.")}
            phase=verified
        }
        let airbusExterior = fields["--airbus-exterior-optics"] != nil
        guard !airbusExterior || frame.airframe == .heavy else {
            throw Issue("The exterior material diagnostic requires the actual A350.")
        }
        let output:FlightDisplayTransform=fields["--output-transform"] == nil ? .nativeLinear:.originalBrowser
        guard output != .originalBrowser || flight.weather == .goldenCumulus else {
            throw Issue("The original-browser output diagnostic requires frozen Golden Cumulus and its source settle.")
        }
        return FramedCapture(frame: frame, view: flight, model: mesh, paint: paint, pair: detailed.surface,
                             albumFolder: folder, ocean: fields["--ocean-surface"] != nil, classifiedWater: input.hasWaterCoverage,
                             horizonSegments:horizon,cloudPhase:phase,outputTransform:output,airbusExterior:airbusExterior,drawable:drawable,sourceBloom:sourceBloom,airbusSelfShadow:airbusSelfShadow,sourceTerrainAerial:sourceTerrainAerial,sourceOceanTerrainSun:sourceOceanTerrainSun,photoRaster:photoRaster)
    }

    struct Report: Encodable {
        let rendered = false
        let ocean, classifiedWater: Bool
        let proceduralOceanSegments:Int?
        let cloudPhase:CloudLaunchPhase?
        let outputTransform:FlightDisplayTransform?
        let airbusExteriorOptics:Bool?
        let requestedDrawable:Drawable?
        let sourceBloom:Bool?
        let airbusSelfShadow:Bool?
        let sourceTerrainAerial:Bool?
        let sourceOceanTerrainSun:Bool?
        let terrainPhotoRaster:PairedPhotoRaster.Evidence?
        let airframeSHA256: String
        let bindings: Int
        let paint: LocalAirlinerPaint.Evidence?
        let surface: FlightCapture.Surface
        let flyby: PreparedFlyby.Report
    }

    var report: Report {
        Report(ocean: ocean, classifiedWater: ocean && classifiedWater,
               proceduralOceanSegments:horizonSegments>0 ? horizonSegments:nil,cloudPhase:cloudPhase,outputTransform:outputTransform == .originalBrowser ? outputTransform:nil,airbusExteriorOptics:airbusExterior ? true:nil,requestedDrawable:drawable,sourceBloom:sourceBloom ? true:nil,airbusSelfShadow:airbusSelfShadow ? true:nil,sourceTerrainAerial:sourceTerrainAerial ? true:nil,sourceOceanTerrainSun:sourceOceanTerrainSun ? true:nil,terrainPhotoRaster:photoRaster?.evidence,airframeSHA256: model.sourceSHA256, bindings: model.rigCoverage(frame.airframe).bound.count,
               paint: paint?.evidence, surface: .init(pair), flyby: view.report(frame))
    }
}
