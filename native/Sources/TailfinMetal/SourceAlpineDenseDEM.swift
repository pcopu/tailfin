// Produce only the canonical pre-shelf elevation lattices for an existing
// authorized local Alpine pack. No RGB fabrication or network fallback.
import Foundation
import TailfinCore

enum SourceAlpineDenseDEM {
    enum Issue:LocalizedError {
        case unsafeOutput,shortSpace
        var errorDescription:String? {
            switch self {
            case .unsafeOutput:"Use a new output directory outside the source pack, with a real parent directory."
            case .shortSpace:"Dense Alpine preprocessing needs 64 MiB free for the fixed archive or 128 MiB for the moving archive."
            }
        }
    }
    struct Band:Encodable {
        let name,file:String
        let zoom,size,count,bytes:Int
        let sha256:String
    }
    struct Result:Encodable {
        let rendered=false,provider=false,hasColor=false
        let bands:[Band]
    }

    struct MovingSeal:Codable {
        struct Plane:Codable {
            let file,sha256:String
            let bytes:Int
        }
        static let filename="moving-detail-seal.json"
        let version:Int,revision:String
        let planes:[Plane]
    }
    private struct Work {
        let name:String
        let tier:Int,dem:Int,rgb:Int
        let window:CaptureTerrainPlan.Window
        init(name:String,tier:Int,dem:Int,rgb:Int,span:Double,center:[Double]) {
            self.name=name;self.tier=tier;self.dem=dem;self.rgb=rgb
            window = .init(center:SIMD2(center[0],center[1]),span:span)
        }
    }

    static func prepare(input:URL,output:URL,moving:[AlpineMovingDetail.Row]=[])throws->Result {
        let files=FileManager.default,root=input.standardizedFileURL,destination=output.standardizedFileURL
        let parent=destination.deletingLastPathComponent().standardizedFileURL
        guard root.resolvingSymlinksInPath().path==root.path,parent.resolvingSymlinksInPath().path==parent.path,
              destination.path != root.path,!destination.path.hasPrefix(root.path+"/"),
              !files.fileExists(atPath:destination.path),
              (try? files.destinationOfSymbolicLink(atPath:destination.path))==nil,
              (try? parent.resourceValues(forKeys:[.isDirectoryKey]))?.isDirectory==true else {throw Issue.unsafeOutput}
        let space=try files.attributesOfFileSystem(forPath:parent.path)
        let reserve:Int64=(moving.isEmpty ? 64:128)*1024*1024
        guard let free=space[.systemFreeSize] as? NSNumber,free.int64Value>=reserve else {throw Issue.shortSpace}
        let names=["far","mid","detail"]
        let manifests=names.map {root.appendingPathComponent($0+"/surface.json")}
        let before=try manifests.map {try HangarFinishes.read($0,cap:16_384)}
        let info=try SourceAlpineSupply.plan(root),configs=try before.map {try JSONDecoder().decode(LocalSurfaceInput.Config.self,from:$0)}
        guard info.inventoryComplete,let revision=configs[0].revision,
              configs.allSatisfy({$0.revision==revision}) else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
        let anchor=GeoAnchor.originalAlpineAtlas
        var windows=info.bands.enumerated().map { i,band in
            Work(name:names[i],tier:i,dem:band.elevation.zoom,rgb:band.imagery.zoom,span:band.span,center:band.center)
        }
        if !moving.isEmpty {
            guard moving.map(\.span)==[28_000,14_000,9_200,6_650,3_850,1_860,920],
                  moving[0].center==info.bands[2].center else {throw TerrainCascade.Issue.invalid}
            windows += moving.dropFirst().map {
                Work(name:"detail",tier:2,dem:$0.dem,rgb:$0.rgb,span:Double($0.span),center:$0.center)
            }
        }
        let stage=parent.appendingPathComponent(".tailfin-alpine-dem-"+UUID().uuidString,isDirectory:true)
        try files.createDirectory(at:stage,withIntermediateDirectories:false)
        defer {try? files.removeItem(at:stage)}
        var made=[Band]()
        for band in windows {
            try Task.checkCancellation()
            let zoom=band.dem,n=TerrainPackedDEM.sizes[band.tier],window=band.window
            let end=window.origin+SIMD2(repeating:window.span)
            let addresses=try TerrainStream.localCoverageInventory(anchor:anchor,zoom:zoom,min:window.origin,max:end)
            var decoded=[EarthElevation.Key:TerrariumTile]()
            for key in addresses {
                try Task.checkCancellation()
                let relative="\(band.name)/elevation/\(zoom)/\(key.x)-\(key.y).rgb"
                let data=try HangarFinishes.read(root.appendingPathComponent(relative),cap:TerrainSourceCascade.rgbBytes)
                guard data.count==TerrainSourceCascade.rgbBytes,let tile=TerrariumTile(rgb:Array(data),stride:3)
                else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
                decoded[.init(x:key.x,y:key.y)]=tile
            }
            guard let source=EarthElevation(zoom:zoom,tiles:decoded) else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
            let values=try source.completeOriginalAtlas(anchor:anchor,origin:window.origin,span:window.span,side:n)
            let words=values.map {$0.bitPattern.littleEndian},bytes=words.withUnsafeBytes {Data($0)}
            let key=try RollingAtlasSource.Key(captureTier:band.tier,window:window,level:.init(dem:zoom,color:band.rgb))
            try bytes.write(to:stage.appendingPathComponent(key.demFilename),options:.withoutOverwriting)
            made.append(.init(name:band.name,file:key.demFilename,zoom:zoom,size:n,count:values.count,
                              bytes:bytes.count,sha256:LocalDigest.sha256(bytes)))
        }
        guard try manifests.map({try HangarFinishes.read($0,cap:16_384)})==before
        else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
        try Data((revision+"\n").utf8).write(to:stage.appendingPathComponent("source-revision"),options:.withoutOverwriting)
        if !moving.isEmpty {
            let seal=MovingSeal(version:1,revision:revision,planes:made.map {
                MovingSeal.Plane(file:$0.file,sha256:$0.sha256,bytes:$0.bytes)
            })
            let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
            try encoder.encode(seal).write(to:stage.appendingPathComponent(MovingSeal.filename),options:.withoutOverwriting)
        }
        try Task.checkCancellation()
        guard !files.fileExists(atPath:destination.path),
              (try? files.destinationOfSymbolicLink(atPath:destination.path))==nil else {throw Issue.unsafeOutput}
        try files.moveItem(at:stage,to:destination)
        return .init(bands:made)
    }
}
