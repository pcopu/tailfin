import Foundation
import TailfinCore

/// User supplies regular RGB tile files; paths follow the two fixed layer names.
struct LocalSurfaceInput:Sendable {
    struct Config:Decodable {
        let latitude,longitude,spacing:Double
        let baseDEM,baseColor:Int
        let detailDEM,detailColor:Int?
        let revision:String?
        let offlineAlternates:Bool?
        let cascadeGrid:Int?
        let surfaceGrid:Int?
        let vectorSurfaceZoom:Int?
    }
    let anchor:GeoAnchor
    let stream:SurfaceStream
    let base:SurfaceStream.Level
    let detail:SurfaceStream.Level?
    let diskCache:LocalTileDiskCache?
    var hasLocalVectors=false

    static func open(_ folder:URL,cache parent:URL?=nil,allowCascade:Bool=false)throws -> Self {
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
        let diskCache:LocalTileDiskCache?
        if let parent {
            do {diskCache=try cache(for:root,parent:parent,revision:m.revision,alternates:m.offlineAlternates==true,create:true)}
            catch LocalTileDiskCache.Issue.busy {diskCache=nil}
        } else {diskCache=nil}
        let overlay:SurfaceStream.Overlay?
        if let zoom=m.vectorSurfaceZoom {
            guard !allowCascade else {throw SurfaceStream.Issue.invalid}
            let source=try LocalVectorSurface(root:root.appendingPathComponent("vectors",isDirectory:true),zoom:zoom)
            overlay={anchor,mesh,rgba in try source.paint(anchor:anchor,mesh:mesh,rgba:rgba)}
        } else {overlay=nil}
        // Local paired imagery is sampled at the mesh vertices. Let a prepared
        // flight keep twice as many samples per axis without changing defaults.
        let count=allowCascade ? m.cascadeGrid ?? 129 : m.surfaceGrid ?? 129
        guard allowCascade || count==129 || count==257 else {throw SurfaceStream.Issue.invalid}
        let stream=try SurfaceStream(anchor:anchor,spacing:m.spacing,count:count,overlay:overlay,source:{ key in
            let slot=LocalTileDiskCache.Key(layer:key.layer == .elevation ? .dem : .satNative,
                                          z:key.address.zoom,x:key.address.x,y:key.address.y)
            if let diskCache,let slot,let data=await diskCache.get(slot),data.count==256*256*3 {return data}
            let primary:TerrainSourceCascade.Reader={key,_ in
                try readTile(key,root:root,alternate:false)
            }
            let alternate:TerrainSourceCascade.Reader?
            if m.offlineAlternates == true {
                alternate={key,_ in try readTile(key,root:root,alternate:true)}
            } else {alternate=nil}
            guard let resolved=try await TerrainSourceCascade.read(key,primary:primary,alternate:alternate) else {return nil}
            if let diskCache,let slot {await diskCache.put(slot,data:resolved.data)}
            return resolved.data
        })
        return Self(anchor:anchor,stream:stream,base:base,detail:detail,diskCache:diskCache,hasLocalVectors:overlay != nil)
    }

    static func existingCache(_ folder:URL,parent:URL)throws ->LocalTileDiskCache {
        let root=folder.standardizedFileURL.resolvingSymlinksInPath()
        let data=try read(root.appendingPathComponent("surface.json"),cap:16_384)
        let config=try JSONDecoder().decode(Config.self,from:data)
        return try cache(for:root,parent:parent,revision:config.revision,alternates:config.offlineAlternates==true,create:false)
    }

    private static func cache(for root:URL,parent:URL,revision:String?,alternates:Bool,create:Bool)throws ->LocalTileDiskCache {
        guard let revision,revision.range(of:#"\A[A-Za-z0-9._-]{1,80}\z"#,options:.regularExpression) != nil else {
            throw NSError(domain:"Local world tile caching requires an immutable source revision in surface.json.",code:4)
        }
        let namespace=LocalDigest.sha256(Data(("surface-rgb-v1\0"+root.path+"\0"+revision+(alternates ? "\0offline-alternates-v1" : "")).utf8))
        return try LocalTileDiskCache(parent:parent,namespace:namespace,create:create)
    }

    func origin(_ position:SIMD2<Double>?)throws -> SIMD2<Double> {
        guard let coordinates=position ?? anchor.coordinates(at:anchor.center),
              let point=anchor.world(latitude:coordinates.x,longitude:coordinates.y)
        else {throw SurfaceStream.Issue.invalid}
        return point
    }

    func stagingFork()async throws->Self {
        let independent=try await stream.stagingFork()
        return Self(anchor:anchor,stream:independent,base:base,detail:detail,diskCache:diskCache,hasLocalVectors:hasLocalVectors)
    }

    func initial(_ position:SIMD2<Double>?,checkDetail:Bool=false)async throws -> SurfaceStream.Result {
        try await stream.request(at:origin(position),base:base,detail:checkDetail ? detail : nil)
    }

    private static func readTile(_ key:SurfaceStream.Key,root:URL,alternate:Bool)throws->Data? {
        let base=alternate ? root.appendingPathComponent("alternate",isDirectory:true) : root
        let layer=base.appendingPathComponent(key.layer.rawValue,isDirectory:true)
        let z=layer.appendingPathComponent(String(key.address.zoom),isDirectory:true)
        let path=z.appendingPathComponent("\(key.address.x)-\(key.address.y).rgb")
        guard path.resolvingSymlinksInPath().path==path.path else {throw TerrainSourceCascade.Issue.invalid}
        guard FileManager.default.fileExists(atPath:path.path) else {return nil}
        // An unreadable/oversize file is not a valid decoded tile. A malformed returned file
        // is rejected by the cascade before cache insertion.
        do {return try read(path,cap:TerrainSourceCascade.rgbBytes)}
        catch {throw TerrainSourceCascade.Issue.malformed}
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
