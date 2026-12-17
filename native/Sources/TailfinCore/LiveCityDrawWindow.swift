import Foundation

/// Appends at the live local vector upload already place all ordinary shells
/// and equipment before authored sites. A single admitted range is shared by
/// the visible city, solar caster and dynamic harbor.
public struct LiveCityDrawWindow:Sendable {
    public static let sourceAltitudeLimit=9_500.0
    public let ordinaryCount,totalCount:Int
    public init?(vertices:[VectorBuildingMesh.Vertex]) {
        guard vertices.count%3==0,vertices.count<=240_000 else {return nil}
        var firstAuthored=vertices.count
        for i in stride(from:0,to:vertices.count,by:3) {
            let type=vertices[i].material.z
            guard vertices[i+1].material.z==type,vertices[i+2].material.z==type else {return nil}
            if type==1 {firstAuthored=min(firstAuthored,i)}
            else if (type != 2 && type != 3) || firstAuthored != vertices.count {return nil}
        }
        ordinaryCount=firstAuthored;totalCount=vertices.count
    }
    public func range(altitude:Double,stock:Bool)->Range<Int>? {
        guard altitude.isFinite else {return nil}
        let first = stock && altitude>Self.sourceAltitudeLimit ? ordinaryCount : 0
        return first..<totalCount
    }
}
