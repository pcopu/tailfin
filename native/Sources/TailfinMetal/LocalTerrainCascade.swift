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
        fileprivate let dataset:Dataset?
        var revision:String? {dataset?.revision}
    }
    static func rolling(_ root:URL,initial:Prepared,adaptive:Bool=false,cohesive:Bool=false,progressive:Bool=false)throws -> RollingTerrainCascade {
        let u=root.standardizedFileURL
        guard u.resolvingSymlinksInPath().path==u.path else {throw TerrainCascade.Issue.invalid}
        guard !progressive || adaptive && !cohesive else {throw TerrainCascade.Issue.invalid}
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
            let source=try LocalSurfaceInput.open(dir,allowCascade:true)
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
        try validate?()
        return RollingTerrainCascade(initial:initial.rings,adaptive:adaptiveRead,cohesive:cohesive,validate:validate,warm:warm,read:{ index,center,snap in
            guard let source=inputs[index] else {return nil}
            do {
                let staged=try await source.stream.request(at:center,base:source.base,detail:index==2 ? source.detail:nil,snap:snap)
                return staged.status == .retained ? nil:TerrainCascade.Ring(staged.surface)
            } catch is CancellationError {throw CancellationError()}
            catch {return nil}
        })
    }
    static func load(_ root:URL,start:SIMD2<Double>?=nil,cohesive:Bool=false)async throws->Prepared {
        let u=root.standardizedFileURL
        guard u.resolvingSymlinksInPath().path==u.path else {throw TerrainCascade.Issue.invalid}
        let dataset=try cohesive ? Dataset(u):nil
        let farFolder=u.appendingPathComponent("far",isDirectory:true)
        guard farFolder.resolvingSymlinksInPath().path==farFolder.path else {throw TerrainCascade.Issue.invalid}
        let far=try LocalSurfaceInput.open(farFolder,allowCascade:true)
        let point=try far.origin(start),a=far.anchor
        guard let initial=TerrainCascade.Ring(try await far.initial(start).surface),initial.contains(point) else {throw TerrainCascade.Issue.invalid}
        func layer(_ name:String)async->TerrainCascade.Ring? {
            do {
                try Task.checkCancellation()
                let dir=u.appendingPathComponent(name,isDirectory:true)
                guard dir.resolvingSymlinksInPath().path==dir.path else {return nil}
                let source=try LocalSurfaceInput.open(dir,allowCascade:true)
                guard source.anchor.coordinates(at:source.anchor.center)==a.coordinates(at:a.center) else {return nil}
                return TerrainCascade.Ring(try await source.initial(start).surface)
            } catch {return nil}
        }
        let mid=await layer("mid"),detail=await layer("detail")
        try Task.checkCancellation()
        let validMid=mid.flatMap { r in (try? TerrainCascade(far:initial,mid:r,detail:nil))?.mid }
        let validDetail=detail.flatMap { r in (try? TerrainCascade(far:initial,mid:validMid,detail:r))?.detail }
        if cohesive {
            guard validMid != nil,validDetail != nil else {throw Issue.dataset}
            try dataset?.validate()
        }
        return try Prepared(rings:TerrainCascade(far:initial,mid:validMid,detail:validDetail),anchor:a,origin:point,
                            loaded:[true,validMid != nil,validDetail != nil],dataset:dataset)
    }
}
