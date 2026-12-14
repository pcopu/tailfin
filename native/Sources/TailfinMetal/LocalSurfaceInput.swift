import Foundation
import TailfinCore

/// User supplies regular RGB tile files; paths follow the two fixed layer names.
struct LocalSurfaceInput:Sendable {
    struct Config:Decodable {
        let latitude,longitude,spacing:Double
        let baseDEM,baseColor:Int
        let detailDEM,detailColor:Int?
    }
    let anchor:GeoAnchor
    let stream:SurfaceStream
    let base:SurfaceStream.Level
    let detail:SurfaceStream.Level?

    static func open(_ folder:URL)throws -> Self {
        let root=folder.standardizedFileURL.resolvingSymlinksInPath()
        let config=root.appendingPathComponent("surface.json")
        let data=try read(config,cap:16_384)
        let m=try JSONDecoder().decode(Config.self,from:data)
        guard (-85...85).contains(m.latitude),(-180...180).contains(m.longitude),
              let anchor=GeoAnchor(latitude:m.latitude,longitude:m.longitude),
              (0...22).contains(m.baseDEM),(0...22).contains(m.baseColor),
              (m.detailDEM==nil)==(m.detailColor==nil) else {throw SurfaceStream.Issue.invalid}
        let base=SurfaceStream.Level(dem:m.baseDEM,color:m.baseColor),detail:SurfaceStream.Level?
        if let dem=m.detailDEM,let color=m.detailColor {
            guard (m.baseDEM...22).contains(dem),(m.baseColor...22).contains(color) else {throw SurfaceStream.Issue.invalid}
            detail=SurfaceStream.Level(dem:dem,color:color)
        } else {detail=nil}
        let stream=try SurfaceStream(anchor:anchor,spacing:m.spacing,source:{ key in
            let layer=root.appendingPathComponent(key.layer.rawValue,isDirectory:true)
            let z=layer.appendingPathComponent(String(key.address.zoom),isDirectory:true)
            let path=z.appendingPathComponent("\(key.address.x)-\(key.address.y).rgb")
            guard path.resolvingSymlinksInPath().path==path.path else {throw SurfaceStream.Issue.invalid}
            guard FileManager.default.fileExists(atPath:path.path) else {return nil}
            return try read(path,cap:256*256*3)
        })
        return Self(anchor:anchor,stream:stream,base:base,detail:detail)
    }

    func origin(_ position:SIMD2<Double>?)throws -> SIMD2<Double> {
        guard let coordinates=position ?? anchor.coordinates(at:anchor.center),
              let point=anchor.world(latitude:coordinates.x,longitude:coordinates.y)
        else {throw SurfaceStream.Issue.invalid}
        return point
    }

    func initial(_ position:SIMD2<Double>?,checkDetail:Bool=false)async throws -> SurfaceStream.Result {
        try await stream.request(at:origin(position),base:base,detail:checkDetail ? detail : nil)
    }

    private static func read(_ file:URL,cap:Int)throws -> Data {
        let info=try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,
              let bytes=info.fileSize,(1...cap).contains(bytes) else {throw SurfaceStream.Issue.invalid}
        let f=try FileHandle(forReadingFrom:file)
        defer {try? f.close()}
        let body=try f.read(upToCount:bytes+1) ?? Data()
        guard body.count==bytes else {throw SurfaceStream.Issue.invalid}
        return body
    }
}
