// Exact highest source zooms for the pinned initial Alpine camera.
// This read-only inventory does not carry licenses or install terrain.
import Foundation
import TailfinCore

enum SourceAlpineSupply {
    struct Layer:Encodable {
        let zoom:Int
        let required,missing,invalid:[String]
        let sizedRegularFiles:Int
        let withinOrdinaryPairedLimit:Bool
    }
    struct Band:Encodable {
        let name:String
        let center:[Double],span:Double
        let elevation,imagery:Layer
        let manifestMatches:Bool
    }
    struct Report:Encodable {
        let rendered=false,provider=false,verifiedContent=false
        let boundsOnly:Bool
        let bands:[Band]
        let byteCount,ordinaryLayerLimit:Int
        let inventoryComplete:Bool
    }
    private enum State {case file,notFound,invalid}

    private static func status(_ file:URL)->State {
        if file.resolvingSymlinksInPath().path != file.path ||
            (try? FileManager.default.destinationOfSymbolicLink(atPath:file.path)) != nil {return .invalid}
        guard FileManager.default.fileExists(atPath:file.path) else {return .notFound}
        guard let values=try? file.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey]),
              values.isRegularFile==true,values.fileSize==TerrainSourceCascade.rgbBytes else {return .invalid}
        return .file
    }

    static func plan(_ root:URL?=nil)throws->Report {
        let folder=root?.standardizedFileURL
        if let folder {
            guard folder.resolvingSymlinksInPath().path==folder.path,
                  (try? folder.resourceValues(forKeys:[.isDirectoryKey]))?.isDirectory==true
            else {throw SourceAlpineEntry.Issue.localCoverage}
        }
        let reference=SourceAlpineEntry.reference
        guard let anchor=GeoAnchor(latitude:reference.x,longitude:reference.y),
              let layout=AdaptiveTerrainLayout(latitude:reference.x,profile:SurfaceDetail.profile(altitude:SourceAlpineEntry.altitude))
        else {throw SourceAlpineEntry.Issue.localCoverage}
        let names=["far","mid","detail"],windows=SourceAlpineEntry.windows
        // Record nominal maximum source coverage, not the browser's choice to
        // temporarily substitute warmed parents while its high tiles arrive.
        let levels=[(layout.far,layout.far),(layout.mid,layout.midColor),(layout.detail,layout.detailColor)]
        let ordinaryLimit=24
        var revisions=Set<String>(),bands=[Band]()
        for i in names.indices {
            let name=names[i],window=windows[i],(dem,photo)=levels[i]
            let radius=SIMD2(repeating:window.span/2)
            let origin=window.center-radius,end=window.center+radius
            func layer(_ kind:String,_ zoom:Int)throws->Layer {
                let tiles=try TerrainStream.localCoverageInventory(anchor:anchor,zoom:zoom,min:origin,max:end)
                let required=tiles.map {"\(name)/\(kind)/\($0.zoom)/\($0.x)-\($0.y).rgb"}
                var missing=[String](),invalid=[String](),found=0
                if let folder {
                    for relative in required {
                        switch status(folder.appendingPathComponent(relative)) {
                        case .file:found+=1
                        case .notFound:missing.append(relative)
                        case .invalid:invalid.append(relative)
                        }
                    }
                }
                return .init(zoom:zoom,required:required,missing:missing,invalid:invalid,sizedRegularFiles:found,
                             withinOrdinaryPairedLimit:required.count<=ordinaryLimit)
            }
            var manifestMatches=false
            if let file=folder?.appendingPathComponent(name+"/surface.json"),
                let bytes=try? HangarFinishes.read(file,cap:16_384),
                let config=try? JSONDecoder().decode(LocalSurfaceInput.Config.self,from:bytes),
                let revision=config.revision,revision.range(of:#"\A[A-Za-z0-9._-]{1,80}\z"#,options:.regularExpression) != nil,
                abs(config.latitude-reference.x)<1e-9,abs(config.longitude-reference.y)<1e-9,
                config.baseDEM==dem,config.baseColor==photo {
                let grid=config.cascadeGrid ?? 129
                if (9...257).contains(grid),grid%2==1,abs(Double(grid-1)*config.spacing-window.span)<0.01 {
                    revisions.insert(revision);manifestMatches=true
                }
            }
            try bands.append(.init(name:name,center:[window.center.x,window.center.y],span:window.span,
                elevation:layer("elevation",dem),imagery:layer("imagery",photo),manifestMatches:manifestMatches))
        }
        let complete=folder != nil && revisions.count==1 && bands.allSatisfy {
            $0.manifestMatches && $0.elevation.sizedRegularFiles==$0.elevation.required.count &&
                $0.imagery.sizedRegularFiles==$0.imagery.required.count
        }
        let bytes=bands.reduce(0) {$0+($1.elevation.required.count+$1.imagery.required.count)*TerrainSourceCascade.rgbBytes}
        return .init(boundsOnly:folder==nil,bands:bands,byteCount:bytes,ordinaryLayerLimit:ordinaryLimit,inventoryComplete:complete)
    }
}
