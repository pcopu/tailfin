import Foundation
import TailfinCore

struct TerrainStreamInput: Sendable {
    enum MapzenCacheMode:String,Sendable {
        case mayFetch,cacheOnly="enabled"
        static let option="--mapzen-cache-only"

        func validate(cache:URL?,mapzen:Bool,otherSource:Bool=false)throws {
            guard self != .cacheOnly || (mapzen && cache != nil && !otherSource) else {
                throw TerrainStream.Issue.configuration
            }
        }
    }

    static func mapzenFlight(center:SIMD2<Double>,start:SIMD2<Double>?=nil,cache:URL?,
                             mode:MapzenCacheMode,polarBoundary:TerrainStream.PolarBoundary)throws->Self {
        try mode.validate(cache:cache,mapzen:true)
        if mode == .cacheOnly {
            // The launch, rolling cache and every reanchored provider retain
            // this exact no-transport closure. Never fall through to the network.
            return try mapzen(center:center,start:start,cache:cache,cacheOnly:true,
                              polarBoundary:polarBoundary,transport:{_,_ in throw TerrainStream.Issue.configuration})
        }
        return try mapzen(center:center,start:start,cache:cache,polarBoundary:polarBoundary)
    }

    struct Config:Decodable {
        let latitude,longitude:Double
        let zoom:Int
        let spacing:Double?
        let region:String?
    }
    let anchor:GeoAnchor
    let region:FlightRegion?
    let stream:TerrainStream
    let start:SIMD2<Double>
    let yaw:Double
    let route:[ScenicRoute.Waypoint]
    let diskCache:LocalTileDiskCache?

    static func mapzen(center:SIMD2<Double>,start geographicStart:SIMD2<Double>?=nil,zoom:Int=10,
                       cache parent:URL?=nil,cacheOnly:Bool=false,polarBoundary:TerrainStream.PolarBoundary = .refuse,
                       transport:@escaping MapzenTerrain.Transport=MapzenTerrain.download)throws->Self {
        let target=geographicStart ?? center
        let continuation=polarBoundary == .originalBrowserContinuation
        guard !cacheOnly || parent != nil,
              !polarBoundary.enabled || (abs(center.x)<=85.05 && (continuation || abs(target.x)<=85.05)),
              MapzenTerrain.zoomRange.contains(zoom),let anchor=GeoAnchor(latitude:center.x,longitude:center.y),
              let start=continuation ? anchor.originalPolarContinuation(latitude:target.x,longitude:target.y):
                                       anchor.world(latitude:target.x,longitude:target.y)
        else {throw TerrainStream.Issue.configuration}
        let disk:LocalTileDiskCache?
        if let parent {
            do {disk=try mapzenCache(parent:parent,create:!cacheOnly)}
            catch LocalTileDiskCache.Issue.busy where !cacheOnly {disk=nil}
        } else {disk=nil}
        // At z10 a 16 km window can straddle six tile rows and columns at
        // valid high latitudes. Budget both sides of those bilinear seams.
        let stream=try TerrainStream(anchor:anchor,zoom:zoom,spacing:125,capacity:36,
            polarBoundary:polarBoundary,provider:{ address in
            if let disk,let key=LocalTileDiskCache.Key(layer:.dem,z:address.zoom,x:address.x,y:address.y) {
                if let data=await disk.get(key),let tile=TerrariumTile(rgb:Array(data),stride:3) {return tile}
                guard !cacheOnly else {return nil}
                guard let data=try await MapzenTerrain.readRGB(address,transport:transport),
                      let tile=TerrariumTile(rgb:Array(data),stride:3) else {return nil}
                try Task.checkCancellation()
                await disk.put(key,data:data)
                return tile
            }
            guard !cacheOnly else {return nil}
            return try await MapzenTerrain.read(address,transport:transport)
        })
        return Self(anchor:anchor,region:nil,stream:stream,start:start,yaw:0,route:[],diskCache:disk)
    }

    /// Explicit opt-in only; share valid wrapped DEM tiles across launch
    /// origins. The paired local and authorized imagery paths never use it.
    static func mapzenCache(parent:URL,create:Bool=false)throws->LocalTileDiskCache {
        let identity="mapzen-aws-elevation-tiles-prod/terrarium/decoded-rgb-v1"
        let namespace=LocalDigest.sha256(Data(identity.utf8))
        return try LocalTileDiskCache(parent:parent,namespace:namespace,create:create)
    }

    static func open(directory:URL, geographicStart:SIMD2<Double>? = nil) throws -> TerrainStreamInput {
        let root=directory.standardizedFileURL.resolvingSymlinksInPath()
        let configURL=root.appendingPathComponent("stream.json")
        let info=try configURL.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,
              let size=info.fileSize,(1...16_384).contains(size) else { throw TerrainStream.Issue.configuration }
        let handle=try FileHandle(forReadingFrom:configURL)
        defer { try? handle.close() }
        let content=try handle.read(upToCount:size+1) ?? Data()
        guard content.count==size else { throw TerrainStream.Issue.configuration }
        let c=try JSONDecoder().decode(Config.self,from:content)
        let region=c.region.flatMap(FlightRegion.init(rawValue:))
        guard c.region==nil || region != nil else { throw TerrainStream.Issue.configuration }
        if let reference=region?.reference, abs(c.latitude-reference.x)>1e-9 || abs(c.longitude-reference.y)>1e-9 {
            throw TerrainStream.Issue.configuration
        }
        guard let anchor=GeoAnchor(latitude:c.latitude,longitude:c.longitude,center:region?.origin ?? .zero)
        else { throw TerrainStream.Issue.configuration }
        let start:SIMD2<Double>
        if let geographicStart {
            guard let point=anchor.world(latitude:geographicStart.x,longitude:geographicStart.y)
            else { throw TerrainStream.Issue.configuration }
            start=point
        } else {start=region?.spawn ?? .zero}
        let directory=root.appendingPathComponent("tiles",isDirectory:true)
        guard directory.resolvingSymlinksInPath().path==directory.path else { throw LocalTerrainTiles.Issue.directory }
        let provider=try LocalTerrainTiles(directory:directory)
        let stream=try TerrainStream(anchor:anchor,zoom:c.zoom,spacing:c.spacing ?? 125,capacity:96,
                                     provider:{ address in try provider.read(address) })
        return TerrainStreamInput(anchor:anchor,region:region,stream:stream,start:start,yaw:region?.yaw ?? 0,route:geographicStart == nil ? (region?.route ?? []) : [],diskCache:nil)
    }
}

enum TerrainStreamCommand {
    static func run(directory:URL,geographicStart:SIMD2<Double>? = nil) async throws -> String {
        let scene=try TerrainStreamInput.open(directory:directory,geographicStart:geographicStart)
        let window=try await scene.stream.update(around:scene.start)
        guard let altitude=window.mesh.height(at:scene.start) else { throw TerrainStream.Issue.coverage }
        if let geographicStart {
            guard let inverse=scene.anchor.coordinates(at:scene.start),
                  abs(inverse.x-geographicStart.x)<1e-8,
                  abs(sin((inverse.y-geographicStart.y)*Double.pi/360))<1e-8
            else {throw TerrainStream.Issue.configuration}
            return "Validated local geographic start at \(scene.start.x),\(scene.start.y), \(altitude) m; \(window.addresses.count) tiles."
        }
        let next=try await scene.stream.update(around:scene.start+SIMD2(window.mesh.spacing*37,0))
        guard next.generation>window.generation,next.mesh.height(at:scene.start)==altitude
        else { throw TerrainStream.Issue.coverage }
        return "Validated rolling \(window.mesh.count) × \(window.mesh.count) local terrain; \(window.addresses.count)/\(next.addresses.count) tiles, \(altitude) m at the shared spawn."
    }
}


struct TerrainStart {
    static func parse(_ input:String,allowPolar:Bool=false)->SIMD2<Double>? {
        let fields=input.split(separator:",",omittingEmptySubsequences:false)
        guard fields.count==2,let latitude=Double(fields[0]),let longitude=Double(fields[1]),
              abs(latitude)<=(allowPolar ? 90:85.05112878),(-180...180).contains(longitude) else {return nil}
        return SIMD2(latitude,longitude)
    }
}
