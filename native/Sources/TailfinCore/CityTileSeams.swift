import Foundation

public enum CityTileSeams {
    /// OpenMapTiles can include complete buffered rings in more than one tile.
    /// Admit full in-detail geometry once, in the half-open tile containing its
    /// bounds midpoint. This is native duplicate suppression, not polygon healing.
    public static func owner(_ rings:[[SIMD2<Double>]])->Bool {
        let points=rings.flatMap{$0}
        guard (3...512).contains(points.count),points.allSatisfy({
            (-0.25...1.25).contains($0.x) && (-0.25...1.25).contains($0.y)
        }) else {return false}
        let xs=points.map(\.x),ys=points.map(\.y)
        guard let x0=xs.min(),let x1=xs.max(),let y0=ys.min(),let y1=ys.max() else {return false}
        return (0..<1).contains((x0+x1)*0.5) && (0..<1).contains((y0+y1)*0.5)
    }
}
