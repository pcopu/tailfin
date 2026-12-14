import Foundation

/// Original focus bias, movement gates, and snapping, applied to authored
/// paired local windows. A stage never changes the reader's admitted scene.
public actor RollingTerrainCascade {
    public struct Movement:Sendable {
        public let position,forward:SIMD2<Double>
        public let altitude,width:Double
        public init(position:SIMD2<Double>,forward:SIMD2<Double>,altitude:Double,width:Double = .infinity) {
            self.position=position;self.forward=forward;self.altitude=altitude;self.width=width
        }
    }
    public struct Plan:Sendable {
        public let centers:[SIMD2<Double>],snaps:[Double],thresholds:[Double],detail:SurfaceDetail.Profile
        public init(_ view:Movement) {
            detail=SurfaceDetail.profile(altitude:view.altitude,frameWidth:view.width)
            centers=[view.position,view.position+view.forward*9_000,view.position+view.forward*Double(detail.bias)]
            snaps=[6000,1500,min(500,Double(detail.recenter)*0.5)]
            thresholds=[24_000,6_000,Double(detail.recenter)]
        }
        public func moves(_ index:Int,from center:SIMD2<Double>)->Bool {
            let d=centers[index]-center
            return hypot(d.x,d.y)>thresholds[index]
        }
        public func snapped(_ index:Int)->SIMD2<Double> {
            let p=centers[index],step=snaps[index]
            return SIMD2(floor(p.x/step+0.5)*step,floor(p.y/step+0.5)*step)
        }
    }
    public struct Candidate:Sendable {
        public let rings:TerrainCascade
        fileprivate let ticket:UInt64
        fileprivate let plan:Plan
    }
    public typealias Source=@Sendable (Int,SIMD2<Double>,Double) async throws->TerrainCascade.Ring?
    private let read:Source
    private var serial:UInt64=0
    private var current:TerrainCascade
    private var lastProfile:SurfaceDetail.Profile?
    public init(initial:TerrainCascade,read:@escaping Source) {
        current=initial;self.read=read
    }
    public func snapshot()->TerrainCascade {current}
    public func reset(to initial:TerrainCascade) {serial &+= 1;current=initial;lastProfile=nil}
    public func prepare(_ view:Movement)async throws -> Candidate? {
        guard view.position.x.isFinite,view.position.y.isFinite,view.forward.x.isFinite,
              view.forward.y.isFinite,view.altitude.isFinite else {throw TerrainCascade.Issue.invalid}
        serial &+= 1
        let ticket=serial,prior=current,plan=Plan(view)
        var changed=false,rings:[TerrainCascade.Ring?]=[prior.far,prior.mid,prior.detail]
        func ensureCurrent()throws {
            try Task.checkCancellation()
            guard ticket==serial else {throw SurfaceStream.Issue.stale}
        }
        for index in rings.indices {
            let old=rings[index]
            let oldCenter=old.map {$0.mesh.origin+SIMD2(repeating:$0.span*0.5)}
            let recenter=oldCenter.map {plan.moves(index,from:$0)} ?? true
            let priority=index==0 && !prior.far.contains(view.position)
            guard recenter || priority || (index==2 && lastProfile != plan.detail) else {continue}
            let wanted=plan.snapped(index)
            let candidate=try await read(index,wanted,plan.snaps[index])
            try ensureCurrent()
            guard let candidate else {
                if index==0 {return nil} // Never replace a missing far window with unrelated height.
                continue // Do not discard an admitted finer overlay just because the next one is missing.
            }
            let center=candidate.mesh.origin+SIMD2(repeating:candidate.span/2)
            guard center==wanted else {continue}
            if index==0 && !candidate.contains(view.position) {return nil}
            if let old,old.surface.generation==candidate.surface.generation,
               old.mesh.origin==candidate.mesh.origin,old.surface.level==candidate.surface.level {continue}
            rings[index]=candidate;changed=true
        }
        try ensureCurrent()
        guard changed,let far=rings[0],far.contains(view.position),
              let proposed=try? TerrainCascade(far:far,mid:rings[1],detail:rings[2]) else {return nil}
        // Existing fine coverage cannot be silently dropped by a far move.
        return Candidate(rings:proposed,ticket:ticket,plan:plan)
    }
    public func admit(_ candidate:Candidate,at position:SIMD2<Double>)->Bool {
        guard candidate.ticket==serial,candidate.rings.far.contains(position),!Task.isCancelled else {return false}
        serial &+= 1;current=candidate.rings;lastProfile=candidate.plan.detail
        return true
    }
}
