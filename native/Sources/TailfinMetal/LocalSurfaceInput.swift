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
        let wideFarCoverage:Bool?
        let surfaceGrid:Int?
        let vectorSurfaceZoom:Int?
        let vectorCityPriority:String?
        let vectorCityBudget:String?
        let vectorCityExclusions:String?
        let vectorCityDeveloped:String?
        let vectorCityAltitude:String?
        let vectorCityShadowFocus:String?
        let vectorCityShadowCadence:String?
        let waterCoverageZoom:Int?
        let vectorWaterComposition:String?
    }
    let anchor:GeoAnchor
    let stream:SurfaceStream
    let base:SurfaceStream.Level
    let detail:SurfaceStream.Level?
    let diskCache:LocalTileDiskCache?
    var hasLocalVectors=false
    var waterCoverageZoom:Int?=nil
    var hasWaterCoverage:Bool {waterCoverageZoom != nil}
    var acceptsFramingWindow=false // Only authorized files, never display-only remote imagery.
    var wideFarCoverage=false
    var originalCityAltitude=false
    var originalCityShadowFocus=false
    var originalCityShadowCadence=false
    var sceneryCredits:String?=nil
    var admitsOpeningRGB=false

    static func open(_ folder:URL,cache parent:URL?=nil,allowCascade:Bool=false,allowWideFar:Bool=false,
                     sealedAlpineSource:Bool=false)throws -> Self {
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
        guard !sealedAlpineSource || (allowCascade && parent==nil && m.offlineAlternates != true &&
              m.detailDEM==nil && m.detailColor==nil && m.vectorSurfaceZoom==nil && m.waterCoverageZoom==nil)
        else {throw SurfaceStream.Issue.invalid}
        let diskCache:LocalTileDiskCache?
        if let parent {
            do {diskCache=try cache(for:root,parent:parent,revision:m.revision,alternates:m.offlineAlternates==true,create:true)}
            catch LocalTileDiskCache.Issue.busy {diskCache=nil}
        } else {diskCache=nil}
        guard m.vectorCityPriority==nil || (m.vectorCityPriority=="original-browser" && m.vectorSurfaceZoom==CityFootprintPriority.zoom && !allowCascade),
              m.vectorCityBudget==nil || (m.vectorCityBudget=="original-browser" && m.vectorCityPriority=="original-browser"),
              m.vectorCityExclusions==nil || (m.vectorCityExclusions=="original-browser" && m.vectorCityPriority=="original-browser"),
              m.vectorCityDeveloped==nil || (m.vectorCityDeveloped=="original-browser" && m.vectorCityPriority=="original-browser"),
              m.vectorCityAltitude==nil || (m.vectorCityAltitude=="original-browser" && m.vectorCityPriority=="original-browser"),
              m.vectorCityShadowFocus==nil || (m.vectorCityShadowFocus=="original-browser" && m.vectorCityPriority=="original-browser"),
              m.vectorCityShadowCadence==nil || (m.vectorCityShadowCadence=="original-browser" && m.vectorCityShadowFocus=="original-browser")
        else {throw SurfaceStream.Issue.invalid}
        let composed=m.vectorWaterComposition=="separate-classification"
        guard m.vectorWaterComposition==nil || (composed && m.vectorSurfaceZoom != nil &&
            m.waterCoverageZoom.map({(0...22).contains($0)})==true && !allowCascade)
        else {throw SurfaceStream.Issue.invalid}
        let overlay:SurfaceStream.Overlay?
        if let zoom=m.vectorSurfaceZoom {
            guard !allowCascade,m.waterCoverageZoom==nil || composed else {throw SurfaceStream.Issue.invalid}
            let source=try LocalVectorSurface(root:root.appendingPathComponent("vectors",isDirectory:true),zoom:zoom,
                                             originalCityLatitude:m.vectorCityPriority=="original-browser" ? m.latitude:nil,
                                             originalCityBudget:m.vectorCityBudget=="original-browser",
                                             originalCityExclusions:m.vectorCityExclusions=="original-browser",
                                             originalCityDeveloped:m.vectorCityDeveloped=="original-browser")
            if let water=m.waterCoverageZoom {
                overlay={anchor,mesh,rgba in
                    let (photo,buildings)=try source.paint(anchor:anchor,mesh:mesh,rgba:rgba,geometryOnly:true)
                    return (try waterMask(root,water,anchor,mesh,photo),buildings)
                }
            } else {overlay={anchor,mesh,rgba in try source.paint(anchor:anchor,mesh:mesh,rgba:rgba)}}
        } else if let zoom=m.waterCoverageZoom {
            guard !allowCascade,(0...22).contains(zoom) else {throw SurfaceStream.Issue.invalid}
            overlay={anchor,mesh,rgba in (try waterMask(root,zoom,anchor,mesh,rgba),[])}
        } else {overlay=nil}
        // Local paired imagery is sampled at the mesh vertices. Let a prepared
        // flight keep twice as many samples per axis without changing defaults.
        let count=allowCascade ? m.cascadeGrid ?? 129 : m.surfaceGrid ?? 129
        guard allowCascade || count==129 || count==257 else {throw SurfaceStream.Issue.invalid}
        let wide=m.wideFarCoverage==true
        guard !wide || (allowCascade && allowWideFar && abs(Double(count-1)*m.spacing-220_000)<0.01 &&
              m.detailDEM==nil && m.offlineAlternates != true && parent==nil) else {throw SurfaceStream.Issue.invalid}
        let stream=try SurfaceStream(anchor:anchor,spacing:m.spacing,count:count,overlay:overlay,
                                     fixedLayerLimit:wide && !sealedAlpineSource ? 128:nil,
                                     sealedAlpineSource:sealedAlpineSource,source:{ key in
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
        return Self(anchor:anchor,stream:stream,base:base,detail:detail,diskCache:diskCache,
                    hasLocalVectors:m.vectorSurfaceZoom != nil,waterCoverageZoom:m.waterCoverageZoom,acceptsFramingWindow:true,wideFarCoverage:wide,
                    originalCityAltitude:m.vectorCityAltitude=="original-browser",originalCityShadowFocus:m.vectorCityShadowFocus=="original-browser",
                    originalCityShadowCadence:m.vectorCityShadowCadence=="original-browser",sceneryCredits:LocalSceneryCredits.read(from:root),
                    admitsOpeningRGB:!allowCascade && parent==nil && m.offlineAlternates != true &&
                        m.vectorSurfaceZoom==nil && m.waterCoverageZoom==nil)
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

    struct Opening:Sendable {
        let input:LocalSurfaceInput
        let point:SIMD2<Double>
        let result:SurfaceStream.Result
    }

    /// Share the actual initial paired input between portable preflight and
    /// the flight window. Nil cache retains the read-only local source.
    static func resolveOpening(_ directory:URL,position:SIMD2<Double>?,cache:URL?=nil,
                               atlasCoverageError:Bool=false,retainOpeningRGB:Bool=false)async throws->Opening {
        let input=try open(directory,cache:cache)
        let point=try input.origin(position)
        do {
            let result=try await input.initial(position,retainOpeningRGB:retainOpeningRGB && !atlasCoverageError &&
                                               cache==nil && position==nil)
            return Opening(input:input,point:point,result:result)
        } catch {
            if atlasCoverageError {throw LocalAtlas.Issue.terrain}
            throw error
        }
    }

    func origin(_ position:SIMD2<Double>?)throws -> SIMD2<Double> {
        guard let coordinates=position ?? anchor.coordinates(at:anchor.center),
              let point=anchor.world(latitude:coordinates.x,longitude:coordinates.y)
        else {throw SurfaceStream.Issue.invalid}
        return point
    }

    func stagingFork()async throws->Self {
        let independent=try await stream.stagingFork()
        return Self(anchor:anchor,stream:independent,base:base,detail:detail,diskCache:diskCache,
                    hasLocalVectors:hasLocalVectors,waterCoverageZoom:waterCoverageZoom,acceptsFramingWindow:acceptsFramingWindow,wideFarCoverage:wideFarCoverage,
                    originalCityAltitude:originalCityAltitude,originalCityShadowFocus:originalCityShadowFocus,originalCityShadowCadence:originalCityShadowCadence,sceneryCredits:sceneryCredits)
    }

    func initial(_ position:SIMD2<Double>?,checkDetail:Bool=false,retainOpeningRGB:Bool=false)async throws -> SurfaceStream.Result {
        try await stream.request(at:origin(position),base:base,detail:checkDetail ? detail : nil,
                                 retainOpeningRGB:retainOpeningRGB && admitsOpeningRGB && position==nil && !checkDetail)
    }

    /// Nil means the fixed lattice cannot cover all required points. A
    /// geometrically valid window with missing RGB/DEM fails instead, so a
    /// live subject view does not silently switch to an unrelated picture.
    func framingWindow(around start:SIMD2<Double>,subject:SIMD2<Double>,lead:SIMD2<Double>?=nil,
                       detail:SurfaceStream.Level?)async throws->SurfaceStream.Result? {
        guard acceptsFramingWindow else {return nil}
        let centers=await stream.framingCenters(around:start,subject:subject,lead:lead)
        guard !centers.isEmpty else {return nil}
        for center in centers {
            try Task.checkCancellation()
            do {
                let stage=try await stream.request(at:center,base:base,detail:detail)
                try Task.checkCancellation()
                guard stage.status != .retained,stage.surface.mesh.height(at:start) != nil,
                      stage.surface.mesh.height(at:subject) != nil,
                      stage.surface.mesh.height(at:lead ?? start) != nil else {continue}
                return stage
            } catch SurfaceStream.Issue.stale {throw SurfaceStream.Issue.stale}
            catch {try Task.checkCancellation()}
        }
        throw SurfaceStream.Issue.uncovered
    }

    /// R8 = fraction positively classified as water. Invert into the unused
    /// local alpha channel (255 means no evidence). Never edit RGB or heights.
    private static func waterMask(_ root:URL,_ zoom:Int,_ anchor:GeoAnchor,_ mesh:GroundMesh,
                                  _ input:[UInt8])throws->[UInt8] {
        let n=mesh.count,extent=mesh.origin+SIMD2(repeating:Double(n-1)*mesh.spacing)
        let keys=try TerrainStream.addresses(anchor:anchor,zoom:zoom,min:mesh.origin,max:extent,limit:24)
        var tiles=[TerrainStream.Address:Data]()
        let dir=root.appendingPathComponent("water/\(zoom)",isDirectory:true)
        for key in keys {
            try Task.checkCancellation()
            let file=dir.appendingPathComponent("\(key.x)-\(key.y).r8")
            guard file.resolvingSymlinksInPath().path==file.path else {throw SurfaceStream.Issue.invalid}
            let values=try read(file,cap:256*256)
            guard values.count==256*256 else {throw SurfaceStream.Issue.invalid}
            tiles[key]=values
        }
        let side=256<<zoom
        func value(_ x:Int,_ y:Int)throws->Double {
            let i=(x%side+side)%side
            guard (0..<side).contains(y),let tile=tiles[.init(zoom:zoom,x:i/256,y:y/256)]
            else {throw SurfaceStream.Issue.uncovered}
            return Double(tile[(y%256)*256+i%256])
        }
        var output=input
        for j in 0..<n {
            try Task.checkCancellation()
            for i in 0..<n {
                let p=mesh.origin+SIMD2(Double(i),Double(j))*mesh.spacing
                guard let uv=anchor.tileFraction(world:p,zoom:zoom) else {throw SurfaceStream.Issue.invalid}
                let u=uv.x.truncatingRemainder(dividingBy:Double(1<<zoom))*256-0.5,v=uv.y*256-0.5
                let x=Int(floor(u)),y=Int(floor(v)),fx=u-Double(x),fy=v-Double(y)
                let nx=fx==0 ? x:x+1,ny=fy==0 ? y:y+1
                let top=try value(x,y)*(1-fx)+value(nx,y)*fx
                let bottom=try value(x,ny)*(1-fx)+value(nx,ny)*fx
                output[(j*n+i)*4+3]=255-UInt8(clamping:Int((top*(1-fy)+bottom*fy).rounded()))
            }
        }
        return output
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
