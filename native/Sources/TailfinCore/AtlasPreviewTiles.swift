// Offline equivalent of Tailfin's DestinationImage satellite tile plan.
import Foundation

public enum AtlasPreviewTiles {
    public struct Tile: Codable, Equatable, Sendable {
        public let z, x, y: Int
        public let left, top: Double
        public var relativePath: String { "\(z)/\(x)/\(y).png" }
    }

    public static func plan(lat: Double, lon: Double, altitude: Double, heritage: Bool) -> [Tile] {
        guard (-85.05112878...85.05112878).contains(lat), (-180...180).contains(lon),
              altitude.isFinite, altitude > 0 else { return [] }
        let radians = lat * .pi / 180
        let requested = log2(40_075_016.7 * cos(radians) / (altitude * (heritage ? 0.92 : 2.2)))
        let z = Int(max(8, min(lat < -60 ? 13 : 16, floor(requested + 0.5))))
        let n = 1 << z
        let x = (lon / 360 + 0.5) * Double(n)
        let y = (1 - asinh(tan(radians)) / .pi) * Double(n) / 2
        return [(0, 0), (1, 0), (0, 1), (1, 1)].map { i, j in
            let col = Int(floor(x + 0.5)) - 1 + i, row = Int(floor(y + 0.5)) - 1 + j
            return Tile(z: z, x: (col + n) % n, y: max(0, min(n-1, row)),
                        left: Double(col)-x, top: Double(row)-y)
        }
    }
}
