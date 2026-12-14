import Foundation

/// An independently prepared, local set of georeferenced waterfront triangles.
/// No provider schema, building assets or geographical data is assumed.
public struct LocalHarbor:Sendable {
    private struct Document:Decodable {
        let version:Int,latitude:Double,longitude:Double
        let triangles:[Triangle]
        struct Triangle:Decodable {let points:[[Double]],linearRGB:[Double]}
    }
    public struct Vertex:Sendable {public let point,linearRGB:SIMD4<Float>}
    public struct Summary:Encodable,Sendable {public let triangles:Int,latitude,longitude:Double}
    public let vertices:[Vertex]
    public let summary:Summary
    public enum Issue:LocalizedError {
        case invalid,origin
        public var errorDescription:String? {
            self == .invalid ? "Invalid bounded local harbor triangle file." : "Harbor triangle origin does not match the supplied local surface."
        }
    }
    public static func read(_ file:URL,anchor:GeoAnchor?=nil)throws->Self {
        let cap=3_145_728
        let data=try HangarFinishes.read(file,cap:cap)
        let raw=try JSONDecoder().decode(Document.self,from:data)
        guard raw.version==1,(1...8192).contains(raw.triangles.count),
            (-85...85).contains(raw.latitude),(-180...180).contains(raw.longitude) else {throw Issue.invalid}
        if let anchor {
            guard let center=anchor.coordinates(at:anchor.center),
                  abs(center.x-raw.latitude)<1e-7,abs(center.y-raw.longitude)<1e-7 else {throw Issue.origin}
        }
        var verts=[Vertex]();verts.reserveCapacity(raw.triangles.count*3)
        for triangle in raw.triangles {
            let rgb=triangle.linearRGB,coords=triangle.points
            guard rgb.count==3,rgb.allSatisfy({(0...8).contains($0)}),
                  coords.count==3,coords.allSatisfy({a in
                a.count==3 && abs(a[0])<=200_000 && (-100...1200).contains(a[1]) && abs(a[2])<=200_000
            }) else {throw Issue.invalid}
            let points=coords.map {SIMD3($0[0],$0[1],$0[2])},a=points[1]-points[0],b=points[2]-points[0]
            let normal=SIMD3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)
            guard normal.x*normal.x+normal.y*normal.y+normal.z*normal.z>1e-8 else {throw Issue.invalid}
            let color=SIMD4(Float(rgb[0]),Float(rgb[1]),Float(rgb[2]),1)
            verts.append(contentsOf:points.map {Vertex(point:SIMD4(Float($0.x),Float($0.y),Float($0.z),1),linearRGB:color)})
        }
        return Self(vertices:verts,summary:Summary(triangles:raw.triangles.count,latitude:raw.latitude,longitude:raw.longitude))
    }
    public static func mirror(_ source:NativeCloudCamera)->NativeCloudCamera {
        let flip=SIMD3(1.0,-1,1)
        return NativeCloudCamera(eye:source.eye*flip,right:source.right*flip,up:-source.up*flip,
                               forward:source.forward*flip,lens:source.lens*0.86,near:source.near)
    }
    public struct Timing:Sendable {
        private var previous:(elapsed:Double,fov:Double,aspect:Double)?
        public init(){}
        public mutating func plan(elapsed:Double,height:Double,fov:Double,aspect:Double,visible:Bool,geometry:Bool)->Bool {
            guard visible,geometry,height<9600 else {previous=nil;return false}
            if let previous,abs(previous.elapsed-elapsed)<1/24,
               abs(previous.fov-fov)<0.5,abs(previous.aspect-aspect)<0.01 {return false}
            return true
        }
        public mutating func commit(elapsed:Double,fov:Double,aspect:Double) {previous=(elapsed,fov,aspect)}
        public mutating func invalidate(){previous=nil}
    }
}
