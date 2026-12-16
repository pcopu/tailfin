import Foundation
import TailfinCore

/// Felix Yang's MIT Tailfin geo-math.ts and atlas-compositor.ts. The source
/// itself synthesizes the poles. Do not pass these bytes off as map data.
enum PolarSurface: String, Sendable {
    case arctic, antarctic
    static let side = 256
    static let step = 128.0
    static let strideMeters = Double(side / 4) * step
    var title: String { self == .arctic ? "Arctic sea ice" : "Antarctic plateau" }

    enum Issue: LocalizedError {
        case launch
        var errorDescription: String? {
            "Use --polar-surface arctic|antarctic with only local aircraft, weather, audio or rendering options."
        }
    }

    static func option(_ args: [String]) throws -> PolarSurface? {
        guard args.contains("--polar-surface") else { return nil }
        guard args.count >= 2, args.count.isMultiple(of: 2), args[0] == "--polar-surface",
              let mode = PolarSurface(rawValue: args[1]) else { throw Issue.launch }
        let allowed: Set<String> = [
            "--renderer", "--cloud-field", "--airframe", "--aircraft", "--airframe-rig",
            "--airframe-optics", "--airliner-paint", "--hangar", "--hangar-state",
            "--flight-handling", "--flight-audio", "--audio-directory", "--wing-light-spill",
            "--storm-precipitation", "--storm-lightning", "--reduce-flashes", "--cloud-surface-shadows"
        ]
        for index in stride(from: 2, to: args.count, by: 2) {
            guard allowed.contains(args[index]) else { throw Issue.launch }
        }
        return mode
    }

    static func center(near point: SIMD2<Double>) -> SIMD2<Double> {
        let unit = strideMeters
        return SIMD2((point.x/unit).rounded(), (point.y/unit).rounded()) * unit
    }

    /// Match the upstream 256x256 image scratch pad at pixel centers. A
    /// quarter-span move leaves the overlap exactly aligned, even below zero.
    func generate(at center: SIMD2<Double>, generation: UInt64) throws -> SurfaceStream.Snapshot {
        let origin = center - SIMD2(repeating: Double(Self.side-1)*Self.step/2)
        var rgba = [UInt8]()
        rgba.reserveCapacity(Self.side*Self.side*4)
        func byte(_ value: Double) -> UInt8 { UInt8(clamping: Int(value.rounded())) }
        let mesh = GroundMesh(count: Self.side, spacing: Self.step, origin: origin) { point in
            let h=PolarTerrain.height(north:self == .arctic,world:point)
            let drift=PolarTerrain.drift(world:point)
            if self == .antarctic || h > 0.2 {
                let shade = 0.86 + drift*0.14
                rgba.append(byte(216*shade)); rgba.append(byte(228*shade)); rgba.append(byte(240*shade))
            } else {
                rgba.append(byte(14 + drift*10)); rgba.append(byte(36 + drift*16)); rgba.append(byte(58 + drift*22))
            }
            rgba.append(255)
            return h
        }
        guard let mesh else { throw Issue.launch }
        return .init(mesh: mesh, rgba: rgba, level: .init(dem: 0,color: 0), generation: generation)
    }
}
