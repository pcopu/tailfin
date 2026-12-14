import Foundation

/// A regular mesh with the same diagonal from (0,0) to (1,1) as the Metal triangles.
public struct GroundMesh: Sendable {
    public let count: Int
    public let spacing: Double
    public let origin: SIMD2<Double>
    public let heights: [Float]

    public init?(count: Int, spacing: Double, origin: SIMD2<Double>,
                 sample: (SIMD2<Double>) -> Double?) {
        self.init(count:count,spacing:spacing,origin:origin,minimumSpacing:20,sample:sample)
    }
    init?(count:Int,spacing:Double,origin:SIMD2<Double>,minimumSpacing:Double,sample:(SIMD2<Double>)->Double?) {
        guard (2...257).contains(count), spacing.isFinite, (minimumSpacing...1000).contains(spacing),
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

    /// Preserve authored cells bit-for-bit when only their horizontal basis moves.
    func rebased(origin:SIMD2<Double>,scale:Double)->GroundMesh? {
        let next=spacing*scale
        guard origin.x.isFinite,origin.y.isFinite,next.isFinite,next>0 else {return nil}
        return GroundMesh(count:count,spacing:next,origin:origin,heights:heights)
    }

    private init(count:Int,spacing:Double,origin:SIMD2<Double>,heights:[Float]) {
        (self.count,self.spacing,self.origin,self.heights)=(count,spacing,origin,heights)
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

    /// Single-grid analogue of the upstream elevation-cascade disk maximum.
    /// No streamed/far elevation fallback is implied for a finite local mesh.
    public func maximum(near center: SIMD2<Double>, radius: Double) -> Double? {
        guard radius.isFinite, radius >= 0, center.x.isFinite, center.y.isFinite else { return nil }
        let span=Double(count-1)*spacing, end=origin+SIMD2(repeating:span)
        guard center.x+radius>=origin.x, center.x-radius<=end.x,
              center.y+radius>=origin.y, center.y-radius<=end.y else { return nil }
        func cell(_ coord: Double,_ start: Double)->Double {
            min(1,max(0,(coord-start)/span))*Double(count-1)
        }
        let x0=Int(floor(cell(center.x-radius,origin.x))), x1=Int(ceil(cell(center.x+radius,origin.x)))
        let y0=Int(floor(cell(center.y-radius,origin.y))), y1=Int(ceil(cell(center.y+radius,origin.y)))
        let step=max(1,max(x1-x0,y1-y0)/48), inv=1/Double(count-1), r2=radius*radius
        var peak = -Double.infinity
        for j in stride(from:y0,through:y1,by:step) {
            let z=origin.y+Double(j)*inv*span-center.y
            for i in stride(from:x0,through:x1,by:step) {
                let x=origin.x+Double(i)*inv*span-center.x
                if x*x+z*z<=r2 { peak=max(peak,Double(heights[j*count+i])) }
            }
        }
        return peak.isFinite ? peak : nil
    }
}
