import Foundation
import TailfinCore

/// An opt-in profile for a complete private fleet, not a provider selector.
/// Use the existing readers and launch pipeline. Never enable a network flag
/// or infer an aircraft profile from its filename alone.
struct OfflineFleet {
    let arguments: [String]
    private let hangar: LocalHangar
    private let world: URL
    private let atlas: LocalAtlas?
    private let place: LocalAtlas.Destination?
    private let layout: OfflineFlightLibrary.Report

    init(_ args: [String]) throws {
        guard args.count == 1 || (args.count == 3 && args[1] == "--atlas-place"),
              !args[0].isEmpty else { throw OfflineFlightLibrary.Issue.directory }
        let root = URL(fileURLWithPath: args[0], isDirectory: true).standardizedFileURL
        let library = try OfflineFlightLibrary(root: root)
        layout = library.report
        guard layout.hangar else { throw LocalHangar.Issue.unavailable }
        world = root.appendingPathComponent("world", isDirectory: true)
        hangar = try LocalHangar(root: root.appendingPathComponent("hangar", isDirectory: true), useFleetPaint: true)
        let planes = try hangar.inventory(HangarFinishes())
        guard planes.count == HangarFinishes.aircraft.count,
              planes.allSatisfy({ $0.choices.contains(where: { $0.id == "stock" }) })
        else { throw LocalHangar.Issue.unavailable }
        atlas = layout.atlas ? try LocalAtlas(file: root.appendingPathComponent("atlas.json")) : nil
        var options = library.arguments
        if args.count == 3 {
            guard let destination = atlas?.destinations.first(where: { $0.id == args[2] }) else {
                throw LocalAtlas.Issue.invalid
            }
            place = destination
            options += ["--atlas-place", destination.id]
        } else { place = nil }
        options += ["--renderer", "experimental-hdr", "--airframe-optics", "experimental",
                    "--ocean-surface", "experimental", "--ocean-reflections", "experimental",
                    "--cloud-surface-shadows", "experimental", "--storm-precipitation", "experimental",
                    "--storm-lightning", "experimental", "--wing-light-spill", "experimental",
                    "--flight-audio", "enabled"]
        let audio = root.appendingPathComponent("audio", isDirectory: true)
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: audio.path)) != nil {
            throw OfflineFlightLibrary.Issue.entry("audio")
        }
        if FileManager.default.fileExists(atPath: audio.path) {
            guard audio.resolvingSymlinksInPath().path == audio.path,
                  try audio.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
                throw OfflineFlightLibrary.Issue.entry("audio")
            }
            options += ["--audio-directory", audio.path]
        }
        arguments = options
    }

    struct Profile: Encodable {
        let aircraft, airframeSHA256: String
        let bindings, surfaces: Int
        let paint: LocalAirlinerPaint.Evidence?
    }
    struct Report: Encodable {
        let rendered = false
        let profiles: [Profile]
        let layout: OfflineFlightLibrary.Report
        let atlasDestinations: Int, atlasPlace: String?
        let classifiedWater: Bool
        let base, detail: FlightCapture.Surface
    }

    /// Preflight is portable. No album is created, no setting is written,
    /// and no claim is made about destinations not explicitly selected.
    func check() async throws -> Report {
        let profiles = try HangarFinishes.aircraft.map { profile in
            let board = try hangar.switching(to: profile, id: "stock", optics: true)
            let model = board.aircraft
            return Profile(aircraft: HangarFinishes.id(profile), airframeSHA256: model.sourceSHA256,
                           bindings: model.rigCoverage(profile).bound.count, surfaces: model.surfaces.count,
                           paint: board.paint?.evidence)
        }
        let input = try LocalSurfaceInput.open(world)
        let location = place.map { SIMD2($0.launch.lat, $0.launch.lon) }
        let base = try await input.initial(location)
        let detail = try await input.initial(location, checkDetail: true)
        guard let level = input.detail, level != input.base, detail.status == .detail,
              detail.surface.level == level else { throw LocalAtlas.Issue.terrain }
        if let place {
            for profile in HangarFinishes.aircraft {
                let frame = try place.frame(profile, mode: .formation)
                let flyby = try PreparedFlyby.make(frame, anchor: input.anchor, mesh: base.surface.mesh)
                let position = flyby.position
                guard let ground = detail.surface.mesh.height(at: SIMD2(position.x, position.z)),
                      position.y >= ground + 65 else { throw LocalAtlas.Issue.terrain }
            }
        }
        return Report(profiles: profiles, layout: layout, atlasDestinations: atlas?.destinations.count ?? 0,
                      atlasPlace: place?.id, classifiedWater: input.hasWaterCoverage,
                      base: .init(base.surface), detail: .init(detail.surface))
    }
}
