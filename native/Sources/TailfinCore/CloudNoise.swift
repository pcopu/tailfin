// Swift port of Felix Yang's MIT-licensed src/atmosphere/cloud-noise.ts.
import Foundation

public enum CloudNoise {
    private struct Generator {
        var seed: UInt32
        mutating func next() -> Float {
            seed &+= 0x6d2b79f5
            var t = (seed ^ (seed >> 15)) &* (1 | seed)
            t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
            return Float(Double(t ^ (t >> 14)) / 4294967296)
        }
    }

    /// X changes fastest. Generation uses the original Float32 feature points
    /// and converts Double results to Float only at the stored voxel boundary.
    public static func worley(size: Int, period: Int, seed: UInt32) -> [Float] {
        precondition((1...128).contains(size) && (1...64).contains(period))
        var rng = Generator(seed: seed)
        let p2 = period * period
        let points = (0..<(period*p2)).map { _ in SIMD3(rng.next(),rng.next(),rng.next()) }
        let step = Double(period) / Double(size)
        func axis(_ n: Int) -> (fraction: Double, neighbors: [Int]) {
            let f = Double(n) * step
            let c = Int(floor(f))
            return (f-Double(c), [(c-1+period)%period,c%period,(c+1)%period])
        }
        let axes = (0..<size).map(axis)
        var result = [Float]()
        result.reserveCapacity(size*size*size)
        for z in axes {
            for y in axes {
                for x in axes {
                    var best = 10.0
                    for iz in 0..<3 {
                        for iy in 0..<3 {
                            for ix in 0..<3 {
                                let q = points[z.neighbors[iz]*p2+y.neighbors[iy]*period+x.neighbors[ix]]
                                let dx = Double(ix-1)+Double(q.x)-x.fraction
                                let dy = Double(iy-1)+Double(q.y)-y.fraction
                                let dz = Double(iz-1)+Double(q.z)-z.fraction
                                best = min(best, dx*dx+dy*dy+dz*dz)
                            }
                        }
                    }
                    let inv = 1 - min(1,sqrt(best)*1.04)
                    result.append(Float(inv*inv*(3-2*inv)))
                }
            }
        }
        return result
    }
}
