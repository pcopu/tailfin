import Foundation
import TailfinCore

/// Local fixtures are authored at a common geographic anchor and hold paired complete windows.
enum LocalTerrainCascade {
    struct Prepared:Sendable {
        let rings:TerrainCascade,anchor:GeoAnchor,origin:SIMD2<Double>
        let loaded:[Bool]
    }
    static func rolling(_ root:URL,initial:Prepared,adaptive:Bool=false)throws -> RollingTerrainCascade {
        let u=root.standardizedFileURL
        guard u.resolvingSymlinksInPath().path==u.path else {throw TerrainCascade.Issue.invalid}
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
                return try await source.stream.adaptive(at:center,snap:snap,window:window,levels:levels).flatMap {TerrainCascade.Ring($0)}
            }
        } else {adaptiveRead=nil}
        return RollingTerrainCascade(initial:initial.rings,adaptive:adaptiveRead,read:{ index,center,snap in
            guard let source=inputs[index] else {return nil}
            do {
                let staged=try await source.stream.request(at:center,base:source.base,detail:index==2 ? source.detail:nil,snap:snap)
                return staged.status == .retained ? nil:TerrainCascade.Ring(staged.surface)
            } catch is CancellationError {throw CancellationError()}
            catch {return nil}
        })
    }
    static func load(_ root:URL,start:SIMD2<Double>?=nil)async throws->Prepared {
        let u=root.standardizedFileURL
        guard u.resolvingSymlinksInPath().path==u.path else {throw TerrainCascade.Issue.invalid}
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
        return try Prepared(rings:TerrainCascade(far:initial,mid:validMid,detail:validDetail),anchor:a,origin:point,
                            loaded:[true,validMid != nil,validDetail != nil])
    }
}
