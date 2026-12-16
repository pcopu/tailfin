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

    private static func hash(_ x: Double, _ z: Double) -> Double {
        func fraction(_ t: Double) -> Double { t - floor(t) }
        let a = fraction((x - floor(x / 512) * 512) * 0.1031)
        let b = fraction((z - floor(z / 512) * 512) * 0.1031)
        let d = a * (b + 33.33) + b * (a + 33.33) + a * (a + 33.33)
        let u = a + d, v = b + d
        return fraction((u + v) * u)
    }

    private static func noise(_ x: Double, _ z: Double) -> Double {
        func smooth(_ t: Double) -> Double { t*t*t * (t * (t*6 - 15) + 10) }
        let i = floor(x), j = floor(z), u = smooth(x-i), v = smooth(z-j)
        let a = hash(i,j), b = hash(i,j+1)
        let top = a + (hash(i+1,j)-a) * u
        let bottom = b + (hash(i+1,j+1)-b) * u
        return top + (bottom-top) * v
    }

    private static func field(_ x: Double, _ z: Double, ridged: Bool = false) -> Double {
        var x = x, z = z, sum = 0.0, norm = 0.0
        var weight = ridged ? 0.55 : 0.54
        for _ in 0..<3 {
            let sample = noise(x,z)
            if ridged {
                let n = sample * 2 - 1, ridge = max(0, 1 - sqrt(n*n + 0.02))
                sum += ridge*ridge * weight
                (x,z) = (x*1.62 - z*1.22 + 17.1, x*1.22 + z*1.62 - 12.4)
            } else {
                sum += sample * weight
                (x,z) = (x*1.6 - z*1.2 + 13.7, x*1.2 + z*1.6 - 9.3)
            }
            norm += weight
            weight *= 0.48
        }
        return sum / norm
    }

    private func elevation(_ x: Double, _ z: Double) -> Double {
        if self == .antarctic {
            let dome = Self.field(x*0.000045 + 2.1, z*0.000045 - 1.7)
            let ridges = Self.field(x*0.00016 - 4.2, z*0.00016 + 3.5, ridged: true)
            return 2450 + dome*680 + ridges*140
        }
        let floes = Self.field(x*0.00024 + 5.7, z*0.00024 - 3.3)
        let pressure = Self.field(x*0.00065 - 1.4, z*0.00065 + 6.2, ridged: true)
        let t = min(1, max(0, (floes-0.38)/(0.56-0.38)))
        return -22 + ((1.4 + pressure*4.2) + 22) * (t*t * (3-2*t))
    }

    /// Match the upstream 256x256 image scratch pad at pixel centers. A
    /// quarter-span move leaves the overlap exactly aligned, even below zero.
    func generate(at center: SIMD2<Double>, generation: UInt64) throws -> SurfaceStream.Snapshot {
        let origin = center - SIMD2(repeating: Double(Self.side-1)*Self.step/2)
        var rgba = [UInt8]()
        rgba.reserveCapacity(Self.side*Self.side*4)
        func byte(_ value: Double) -> UInt8 { UInt8(clamping: Int(value.rounded())) }
        let mesh = GroundMesh(count: Self.side, spacing: Self.step, origin: origin) { point in
            let x = point.x, z = point.y
            let h = elevation(x,z)
            let drift = Self.field(x*0.00035 + 1.3,z*0.00035 - 2.9)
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
