import Foundation

/// A regular mesh with the same diagonal from (0,0) to (1,1) as the Metal triangles.
public struct GroundMesh: Sendable {
    public let count: Int
    public let spacing: Double
    public let origin: SIMD2<Double>
    public let heights: [Float]

    public init?(count: Int, spacing: Double, origin: SIMD2<Double>,
                 sample: (SIMD2<Double>) -> Double?) {
        guard (2...257).contains(count), spacing.isFinite, (20...1000).contains(spacing),
              origin.x.isFinite, origin.y.isFinite else { return nil }
        var heights = [Float]()
        heights.reserveCapacity(count * count)
        for j in 0..<count {
            for i in 0..<count {
                let world = origin + SIMD2(Double(i),Double(j))*spacing
                guard let value = sample(world), value.isFinite, let height = Float(exactly: value) ?? Self.finiteFloat(value) else { return nil }
                heights.append(height)
            }
        }
        (self.count,self.spacing,self.origin,self.heights) = (count,spacing,origin,heights)
    }

    private static func finiteFloat(_ value: Double) -> Float? {
        let v = Float(value)
        return v.isFinite ? v : nil
    }

    public func height(at world: SIMD2<Double>) -> Double? {
        let ij = (world-origin)/spacing
        guard (0...Double(count-1)).contains(ij.x),(0...Double(count-1)).contains(ij.y) else { return nil }
        let i=min(count-2,Int(floor(ij.x))), j=min(count-2,Int(floor(ij.y)))
        let x=ij.x-Double(i), y=ij.y-Double(j)
        let a=Double(heights[j*count+i]), b=Double(heights[j*count+i+1])
        let c=Double(heights[(j+1)*count+i]), d=Double(heights[(j+1)*count+i+1])
        if x >= y { return a + (b-a)*x + (d-b)*y }
        return a + (d-c)*x + (c-a)*y
    }
}
