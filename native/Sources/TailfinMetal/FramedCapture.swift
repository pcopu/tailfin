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

    private static let expected: Set<String> = [
        "--capture-framed-once", "--framed-flyby", "--world-surface", "--airframe",
        "--airframe-rig", "--airframe-optics", "--renderer", "--album"
    ]

    static func prepare(_ args: [String]) async throws -> Self {
        let error = Issue("Framed capture requires local surface, Flyby, model with rig and optics, experimental HDR and a new or empty album.")
        guard [16,18,20,22].contains(args.count) else { throw error }
        var fields: [String:String] = [:]
        for i in stride(from: 0, to: args.count, by: 2) {
            guard fields[args[i]] == nil, !args[i+1].isEmpty else { throw error }
            fields[args[i]] = args[i+1]
        }
        let extra = Set(fields.keys).subtracting(expected)
        guard expected.isSubset(of: fields.keys),
              extra.isSubset(of: ["--ocean-surface","--airliner-paint","--ocean-horizon"]),
              fields["--ocean-horizon"] == nil || (fields["--ocean-horizon"] == "experimental" && fields["--ocean-surface"] == "experimental"),
              fields["--ocean-surface"] == nil || fields["--ocean-surface"] == "experimental",
              fields["--capture-framed-once"] == "enabled", fields["--renderer"] == "experimental-hdr",
              fields["--airframe-rig"] == "enabled", fields["--airframe-optics"] == "experimental",
              let code = fields["--framed-flyby"], let frame = FlightPlaceCode.decodeFrame(code),
              let world = fields["--world-surface"], let modelFile = fields["--airframe"],
              let album = fields["--album"] else { throw error }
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
        return FramedCapture(frame: frame, view: flight, model: mesh, paint: paint, pair: detailed.surface,
                             albumFolder: folder, ocean: fields["--ocean-surface"] != nil, classifiedWater: input.hasWaterCoverage,
                             horizonSegments:horizon)
    }

    struct Report: Encodable {
        let rendered = false
        let ocean, classifiedWater: Bool
        let proceduralOceanSegments:Int?
        let airframeSHA256: String
        let bindings: Int
        let paint: LocalAirlinerPaint.Evidence?
        let surface: FlightCapture.Surface
        let flyby: PreparedFlyby.Report
    }

    var report: Report {
        Report(ocean: ocean, classifiedWater: ocean && classifiedWater,
               proceduralOceanSegments:horizonSegments>0 ? horizonSegments:nil,airframeSHA256: model.sourceSHA256, bindings: model.rigCoverage(frame.airframe).bound.count,
               paint: paint?.evidence, surface: .init(pair), flyby: view.report(frame))
    }
}
