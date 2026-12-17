// Visibility/ranking laws for OpenMapTiles footprints from MIT Tailfin city-geometry.ts.
import Foundation

public enum CityFootprintPriority {
    public static let zoom=14
    /// The source city projection uses its launch/terrain chart's latitude,
    /// not the geographic midpoint of each queried tile row.
    public static func tileMeters(latitude:Double)->Double? {
        guard latitude.isFinite,abs(latitude)<=74 else {return nil}
        let normPerMeter=1/(40_075_016.685_578_49*cos(latitude*(.pi/180)))
        return 1/(normPerMeter*Double(1<<zoom))
    }

    /// Original logical budget counts indexed roof/wall vertices, not the
    /// expanded triangles used by Native. Roof ornaments are a later pass.
    public struct TileBudget:Sendable {
        private static let limit=22_000
        public private(set) var indexedVertices=0
        public init() {}
        public func fits(ringVertices:Int)->Bool {
            (3...512).contains(ringVertices) && ringVertices*5<=Self.limit-indexedVertices
        }
        @discardableResult public mutating func include(ringVertices:Int)->Bool {
            guard fits(ringVertices:ringVertices) else {return false}
            indexedVertices+=ringVertices*5
            return true
        }
    }

    /// Return high silhouettes first, stably. This is original tile-space
    /// priority only; terrain/no-data, native seam ownership and output limits
    /// remain with the existing renderer.
    public static func order(_ shapes:[VectorSurfaceTile.Shape],meters:Double)->[VectorSurfaceTile.Shape] {
        guard meters.isFinite,meters>0 else {return []}
        var eligible=[(shape:VectorSurfaceTile.Shape,weight:Double,index:Int)]()
        for (index,shape) in shapes.enumerated() {
            guard let height=shape.buildingHeight,let base=shape.buildingBase,
                  (18...1000).contains(height),base>=0,base<height else {continue}
            var minX=Double.infinity,minZ=Double.infinity,maxX = -Double.infinity,maxZ = -Double.infinity
            for ring in shape.points {for point in ring {
                minX=min(minX,point.x);minZ=min(minZ,point.y)
                maxX=max(maxX,point.x);maxZ=max(maxZ,point.y)
            }}
            guard minX<1,minZ<1,maxX>0,maxZ>0,minX<maxX,minZ<maxZ else {continue}
            let radius:Double
            if let n=shape.sourceBuildingExtent {
                // Restore exact integer PBF distances before applying the
                // original order. Identical rectangles must tie at any extent.
                let width=(maxX*n).rounded()-(minX*n).rounded()
                let depth=(maxZ*n).rounded()-(minZ*n).rounded()
                radius=sqrt(width*depth)*meters/n
            } else {radius=sqrt((maxX-minX)*(maxZ-minZ))*meters}
            guard radius.isFinite,radius>=6 || height>=110 else {continue}
            eligible.append((shape,height*min(1.3,max(0.7,radius/29)),index))
        }
        return eligible.sorted {
            $0.weight == $1.weight ? $0.index<$1.index : $0.weight>$1.weight
        }.map(\.shape)
    }
}
