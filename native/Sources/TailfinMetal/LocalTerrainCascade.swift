import Foundation
import TailfinCore

/// Local fixtures are authored at a common geographic anchor and hold paired complete windows.
enum LocalTerrainCascade {
    enum Issue:LocalizedError {
        case dataset
        var errorDescription:String? {
            "Cohesive cascades require three complete local rings, one geographic anchor and matching immutable surface.json revisions."
        }
    }

    fileprivate struct Dataset:Sendable {
        let revision:String
        private let files:[URL], manifests:[Data]
        init(_ root:URL)throws {
            files=["far","mid","detail"].map {root.appendingPathComponent($0+"/surface.json")}
            manifests=try files.map {try HangarFinishes.read($0,cap:16_384)}
            let specs=try manifests.map {try JSONDecoder().decode(LocalSurfaceInput.Config.self,from:$0)}
            guard let first=specs.first,let revision=first.revision,
                  revision.range(of:#"\A[A-Za-z0-9._-]{1,80}\z"#,options:.regularExpression) != nil,
                  specs.allSatisfy({$0.revision==revision && $0.latitude==first.latitude && $0.longitude==first.longitude})
            else {throw Issue.dataset}
            self.revision=revision
        }
        func validate()throws {
            guard try files.map({try HangarFinishes.read($0,cap:16_384)})==manifests else {throw Issue.dataset}
        }
    }

    struct Prepared:Sendable {
        let rings:TerrainCascade,anchor:GeoAnchor,origin:SIMD2<Double>
        let loaded:[Bool]
        let sealedAlpineSource:Bool
        fileprivate let dataset:Dataset?
        var revision:String? {dataset?.revision}
    }
    static func rolling(_ root:URL,initial:Prepared,adaptive:Bool=false,cohesive:Bool=false,progressive:Bool=false,
                        movingAlpineDetail:Bool=false)throws -> RollingTerrainCascade {
        let u=root.standardizedFileURL
        guard u.resolvingSymlinksInPath().path==u.path else {throw TerrainCascade.Issue.invalid}
        guard !progressive || adaptive && !cohesive else {throw TerrainCascade.Issue.invalid}
        guard !movingAlpineDetail || (initial.sealedAlpineSource && cohesive && !adaptive && !progressive)
        else {throw SourceAlpineEntry.Issue.localCoverage}
        guard !initial.sealedAlpineSource || (cohesive && !adaptive && !progressive)
        else {throw SourceAlpineEntry.Issue.localCoverage}
        let validate:RollingTerrainCascade.SourceSeal?
        if cohesive {
            let dataset=try Dataset(u)
            guard dataset.revision==initial.dataset?.revision,initial.loaded.allSatisfy({$0}) else {throw Issue.dataset}
            validate={try dataset.validate()}
        } else {validate=nil}
        let inputs:[LocalSurfaceInput?]=try ["far","mid","detail"].enumerated().map { i,name in
            let dir=u.appendingPathComponent(name,isDirectory:true)
            guard dir.resolvingSymlinksInPath().path==dir.path else {throw TerrainCascade.Issue.invalid}
            guard FileManager.default.fileExists(atPath:dir.path) else {
                if i==0 {throw TerrainCascade.Issue.invalid}
                return nil
            }
            let source=try LocalSurfaceInput.open(dir,allowCascade:true,allowWideFar:i==0,
                                                  sealedAlpineSource:initial.sealedAlpineSource)
            guard !adaptive || !source.wideFarCoverage else {throw TerrainCascade.Issue.invalid}
            guard source.anchor.coordinates(at:source.anchor.center)==initial.anchor.coordinates(at:initial.anchor.center)
            else {throw TerrainCascade.Issue.invalid}
            return source
        }
        let adaptiveRead:RollingTerrainCascade.AdaptiveSource?
        if adaptive {
            adaptiveRead={ index,center,snap,window,levels in
                guard let source=inputs[index] else {return nil}
                return try await source.stream.adaptive(at:center,snap:snap,window:window,levels:levels,spatialDetail:progressive).flatMap {TerrainCascade.Ring($0)}
            }
        } else {adaptiveRead=nil}
        let warm:RollingTerrainCascade.WarmSource?
        if progressive {
            warm={tier,center,forward,window,layout,limit in
                guard let source=inputs[tier.rawValue] else {return (0,0)}
                return try await source.stream.warm(layout:layout,tier:tier,
                    at:center,forward:forward,window:window,limit:limit)
            }
        } else {warm=nil}
        let movingRead:RollingTerrainCascade.MovingAlpineDetail?
        if movingAlpineDetail,let detail=inputs[2] {
            movingRead={ center,snap,profile in
                do { return TerrainCascade.Ring(try await detail.stream.exactAlpineDetail(at:center,snap:snap,profile:profile)) }
                catch is CancellationError {throw CancellationError()}
                catch {return nil}
            }
        } else {movingRead=nil}
        try validate?()
        return RollingTerrainCascade(initial:initial.rings,adaptive:adaptiveRead,cohesive:cohesive,validate:validate,
                                     warm:warm,movingAlpineDetail:movingRead,read:{ index,center,snap in
            guard let source=inputs[index] else {return nil}
            do {
                let staged=try await source.stream.request(at:center,base:source.base,detail:index==2 ? source.detail:nil,snap:snap)
                return staged.status == .retained ? nil:TerrainCascade.Ring(staged.surface)
            } catch is CancellationError {throw CancellationError()}
            catch {return nil}
        })
    }
    struct FarSupply:Encodable {
        struct Layer:Encodable {
            let required:[String],missing:[String],invalid:[String]
        }
        let coverageSpanMetres=220_000, rendered=false, providerRequests=0, layerLimit=128
        let elevation,imagery:Layer
        let requiredDecodedBytes:Int
        let filesReady:Bool
    }
    /// Inspect the same fixed bilinear tile inventory used for admission.
    /// Count correctly sized regular inputs without reading any raster bytes.
    static func planFarSupply(_ root:URL,at location:SIMD2<Double>?)async throws->FarSupply {
        let u=root.standardizedFileURL
        guard u.resolvingSymlinksInPath().path==u.path else {throw TerrainCascade.Issue.invalid}
        let far=u.appendingPathComponent("far",isDirectory:true)
        guard far.resolvingSymlinksInPath().path==far.path else {throw TerrainCascade.Issue.invalid}
        let input=try LocalSurfaceInput.open(far,allowCascade:true,allowWideFar:true)
        guard input.wideFarCoverage else {throw TerrainCascade.Issue.invalid}
        let position=try input.origin(location)
        let keys=try await input.stream.plan(at:position,level:input.base)
        func report(_ layer:SurfaceStream.Layer)throws->FarSupply.Layer {
            var required=[String](),missing=[String](),invalid=[String]()
            for key in keys where key.layer==layer {
                try Task.checkCancellation()
                let a=key.address
                let name="\(layer.rawValue)/\(a.zoom)/\(a.x)-\(a.y).rgb"
                let file=far.appendingPathComponent(name)
                required.append(name)
                if file.resolvingSymlinksInPath().path != file.path {invalid.append(name);continue}
                if (try? FileManager.default.destinationOfSymbolicLink(atPath:file.path)) != nil {
                    invalid.append(name);continue
                }
                if !FileManager.default.fileExists(atPath:file.path) {missing.append(name);continue}
                guard let info=try? file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
                      info.isRegularFile==true,info.isSymbolicLink != true,info.fileSize==TerrainSourceCascade.rgbBytes
                else {invalid.append(name);continue}
            }
            return .init(required:required,missing:missing,invalid:invalid)
        }
        let elevation=try report(.elevation),imagery=try report(.imagery)
        return .init(elevation:elevation,imagery:imagery,
                     requiredDecodedBytes:keys.count*TerrainSourceCascade.rgbBytes,
                     filesReady:elevation.missing.isEmpty && imagery.missing.isEmpty &&
                                elevation.invalid.isEmpty && imagery.invalid.isEmpty)
    }

    static func load(_ root:URL,start:SIMD2<Double>?=nil,cohesive:Bool=false,sourceAlpine:Bool=false,
                     sealedAlpineSource:Bool=false)async throws->Prepared {
        let u=root.standardizedFileURL
        guard u.resolvingSymlinksInPath().path==u.path else {throw TerrainCascade.Issue.invalid}
        let dataset=try cohesive ? Dataset(u):nil
        if sealedAlpineSource {
            guard sourceAlpine,cohesive,start==nil,try SourceAlpineSupply.plan(u).inventoryComplete
            else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
            try dataset?.validate()
        }
        let farFolder=u.appendingPathComponent("far",isDirectory:true)
        guard farFolder.resolvingSymlinksInPath().path==farFolder.path else {throw TerrainCascade.Issue.invalid}
        let far=try LocalSurfaceInput.open(farFolder,allowCascade:true,allowWideFar:true,sealedAlpineSource:sealedAlpineSource)
        let a=far.anchor,windows=sourceAlpine ? SourceAlpineEntry.windows:[]
        guard !sourceAlpine || (start==nil && cohesive && SourceAlpineEntry.admits(a))
        else {throw SourceAlpineEntry.Issue.localCoverage}
        let point=try sourceAlpine ? SourceAlpineEntry.start:far.origin(start)
        func loadBand(_ input:LocalSurfaceInput,index:Int)async throws->SurfaceStream.Result {
            if sourceAlpine {
                let w=windows[index]
                return try await input.stream.request(at:w.center,base:input.base,snap:w.snap)
            }
            return try await input.initial(start)
        }
        guard let initial=TerrainCascade.Ring(try await loadBand(far,index:0).surface),initial.contains(point)
        else {throw TerrainCascade.Issue.invalid}
        func layer(_ name:String,index:Int)async->TerrainCascade.Ring? {
            do {
                try Task.checkCancellation()
                let dir=u.appendingPathComponent(name,isDirectory:true)
                guard dir.resolvingSymlinksInPath().path==dir.path else {return nil}
                let source=try LocalSurfaceInput.open(dir,allowCascade:true,sealedAlpineSource:sealedAlpineSource)
                guard source.anchor.coordinates(at:source.anchor.center)==a.coordinates(at:a.center) else {return nil}
                return TerrainCascade.Ring(try await loadBand(source,index:index).surface)
            } catch {return nil}
        }
        let mid=await layer("mid",index:1),detail=await layer("detail",index:2)
        try Task.checkCancellation()
        let validMid=mid.flatMap { r in (try? TerrainCascade(far:initial,mid:r,detail:nil))?.mid }
        let validDetail=detail.flatMap { r in (try? TerrainCascade(far:initial,mid:validMid,detail:r))?.detail }
        if cohesive {
            guard validMid != nil,validDetail != nil else {throw Issue.dataset}
            try dataset?.validate()
        }
        return try Prepared(rings:TerrainCascade(far:initial,mid:validMid,detail:validDetail),anchor:a,origin:point,
                            loaded:[true,validMid != nil,validDetail != nil],sealedAlpineSource:sealedAlpineSource,dataset:dataset)
    }
}
