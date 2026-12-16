// Original Tailfin bloom settings and Three.js r187 BloomNode pass layout.
import Foundation

public struct FlightBloomPlan: Sendable {
    public struct Level: Sendable {
        public let size: SIMD2<Int>
        /// Center weight, pair count, then fractional offset/combined weight for each pair.
        public let taps: [Float]
    }

    public let drawable: SIMD2<Int>
    public let levels: [Level]
    public let allocationBytes: Int
    public static let strength = 0.14
    public static let radius = 0.4
    public static let threshold = 1.55
    public static let width = 0.01
    public static let blend = [1.0, 0.8, 0.6, 0.4, 0.2].map {
        Float($0 + (1.2 - 2 * $0) * radius)
    }

    public init?(width: Int, height: Int) {
        // All five floor-divided mips must survive, with a bounded private allocation.
        guard (32...8192).contains(width), (32...8192).contains(height),
              width <= 8_294_400 / height else {return nil}
        drawable = SIMD2(width, height)
        var size = SIMD2(width / 2, height / 2), shapes = [Level]()
        for radius in [6, 10, 14, 18, 22] {
            let sigma = Double(radius) / 3
            let kernel = (0..<radius).map {i in
                let x = Double(i) / sigma
                return 0.39894 * exp(-0.5 * x * x) / sigma
            }
            var taps: [Float] = [Float(kernel[0]), Float(radius / 2)]
            for i in stride(from: 1, to: radius, by: 2) {
                let a = kernel[i], b = i + 1 < radius ? kernel[i + 1] : 0
                taps.append(Float((Double(i) * a + Double(i + 1) * b) / (a + b)))
                taps.append(Float(a + b))
            }
            shapes.append(.init(size: size, taps: taps))
            size /= 2
        }
        levels = shapes
        let bright = shapes[0].size
        allocationBytes = 8 * (bright.x * bright.y + 2 * shapes.reduce(0) { $0 + $1.size.x * $1.size.y })
    }
}
