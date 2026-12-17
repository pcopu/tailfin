import Foundation

/// Original focus bias, movement gates, and snapping, applied to authored
/// paired local windows. A stage never changes the reader's admitted scene.
public actor RollingTerrainCascade {
    public struct Movement:Sendable {
        public let position,forward:SIMD2<Double>
        public let altitude,width:Double
        public let latitude:Double?,survey:SIMD2<Double>?
        public init(position:SIMD2<Double>,forward:SIMD2<Double>,altitude:Double,width:Double = .infinity,latitude:Double?=nil,survey:SIMD2<Double>?=nil) {
            self.position=position;self.forward=forward;self.altitude=altitude;self.width=width;self.latitude=latitude;self.survey=survey
        }
    }
    public struct Plan:Sendable {
        public let centers:[SIMD2<Double>],snaps:[Double],thresholds:[Double],detail:SurfaceDetail.Profile
        public init(_ view:Movement) {
            detail=SurfaceDetail.profile(altitude:view.altitude,frameWidth:view.width)
            centers=[view.position,view.position+view.forward*9_000,view.survey ?? view.position+view.forward*Double(detail.bias)]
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
        fileprivate let updatesDetail:Bool
        fileprivate let ticket:UInt64
        fileprivate let plan:Plan
        fileprivate let touched:[Int]
    }
    public typealias Source=@Sendable (Int,SIMD2<Double>,Double) async throws->TerrainCascade.Ring?
    public typealias MovingAlpineDetail=@Sendable (SIMD2<Double>,Double,SurfaceDetail.Profile) async throws->TerrainCascade.Ring?
    public typealias AdaptiveSource=@Sendable (Int,SIMD2<Double>,Double,Double,[SurfaceStream.Level]) async throws->TerrainCascade.Ring?
    public typealias SourceSeal=@Sendable ()throws->Void
    public typealias WarmSource=@Sendable (TerrainTilePriority.Tier,SIMD2<Double>,SIMD2<Double>,Double,AdaptiveTerrainLayout,Int) async throws->(reads:Int,hits:Int)
    private let read:Source
    private let cohesive:Bool
    /// True only for the all-or-nothing local path with an independent source seal.
    public nonisolated let sealedCohesive:Bool
    private let validate:SourceSeal?
    private let adaptive:AdaptiveSource?
    private let movingAlpineDetail:MovingAlpineDetail?
    private let warm:WarmSource?
    private var lastPump = -Double.infinity, warmed=[false,false,false]
    private var attempts=[Double](repeating:-Double.infinity,count:3)
    private var serial:UInt64=0
    private var current:TerrainCascade
    private var lastProfile:SurfaceDetail.Profile?
    public init(initial:TerrainCascade,adaptive:AdaptiveSource?=nil,cohesive:Bool=false,validate:SourceSeal?=nil,warm:WarmSource?=nil,
                movingAlpineDetail:MovingAlpineDetail?=nil,read:@escaping Source) {
        current=initial;self.read=read;self.adaptive=adaptive;self.cohesive=cohesive;self.validate=validate;self.warm=cohesive ? nil:warm
        sealedCohesive=cohesive && validate != nil
        self.movingAlpineDetail=sealedCohesive && adaptive==nil ? movingAlpineDetail:nil
    }
    private func complete(_ rings:TerrainCascade)->Bool {rings.mid?.opacity==1 && rings.detail?.opacity==1}
    public func snapshot()->TerrainCascade {current}
    public func reset(to initial:TerrainCascade) {
        serial &+= 1;current=initial;lastProfile=nil;attempts=[Double](repeating:-Double.infinity,count:3)
        lastPump = -Double.infinity;warmed=[false,false,false]
    }
    public func prepare(_ view:Movement,now:Double=ProcessInfo.processInfo.systemUptime)async throws -> Candidate? {
        guard view.position.x.isFinite,view.position.y.isFinite,view.forward.x.isFinite,
              view.forward.y.isFinite,view.altitude.isFinite else {throw TerrainCascade.Issue.invalid}
        serial &+= 1
        let ticket=serial,prior=current,plan=Plan(view)
        if cohesive {
            try Task.checkCancellation()
            guard complete(prior) else {return nil}
            try validate?()
        }
        var updatedDetail=false,touched=[Int](),rings:[TerrainCascade.Ring?]=[prior.far,prior.mid,prior.detail]
        func ensureCurrent()throws {
            try Task.checkCancellation()
            guard ticket==serial else {throw SurfaceStream.Issue.stale}
        }
        let layout=view.latitude.flatMap {AdaptiveTerrainLayout(latitude:$0,profile:plan.detail)}
        if warm != nil || movingAlpineDetail != nil,lastProfile==nil,let detail=prior.detail,
           abs(detail.span-Double(plan.detail.window))<1e-6 {
            let center=detail.mesh.origin+SIMD2(repeating:detail.span*0.5)
            let target=plan.snapped(2)
            if hypot(center.x-target.x,center.y-target.y)<1e-6 {lastProfile=plan.detail}
        }
        let touch=rings.indices.map { i in
            guard let old=rings[i] else {return true}
            let center=old.mesh.origin+SIMD2(repeating:old.span*0.5)
            return plan.moves(i,from:center) || i==0 && !old.contains(view.position) ||
                   i==2 && lastProfile != plan.detail ||
                   layout.map { abs($0.span(i,profile:plan.detail)-old.span)>1e-6 || !$0.levels(i).contains(old.surface.level) } == true
        }
        // While moving, center changes and adaptive reprojection remain
        // first priority. Between those changes, use the browser's idle job
        // order on the current paired windows, not on imaginary new coverage.
        let idle=warm != nil && !touch.contains(true)
        if idle,let warm,let layout {
            let tiers=TerrainTilePriority.idleOrder(nowMS:now*1000,lastMS:lastPump*1000,detailPending:0,farPending:0)
            if !tiers.isEmpty {
                lastPump=now
                var remaining=12
                for tier in tiers where remaining>0 {
                    guard let ring=rings[tier.rawValue] else {continue}
                    let center=ring.mesh.origin+SIMD2(repeating:ring.span*0.5)
                    let result=try await warm(tier,center,view.forward,Double(plan.detail.window),layout,remaining)
                    try ensureCurrent()
                    remaining-=result.reads
                    warmed[tier.rawValue] = warmed[tier.rawValue] || result.hits>0
                }
            }
        }
        let order=adaptive != nil && layout != nil
            ? AdaptiveTerrainLayout.stagingOrder(ready:rings.map {$0 != nil},touched:idle ? warmed:touch,
                elapsedMS:attempts.map {(now-$0)*1000},pendingDetail:idle ? 0:1)
            : Array(rings.indices)
        if cohesive {
            // Stage the entire requested cohort. If one touched ring is still
            // cooling down, keep the previous coherent tuple instead of
            // admitting the other tiers early.
            let required=touch.indices.filter {touch[$0]}
            guard !required.isEmpty,required.allSatisfy(order.contains) else {return nil}
        }
        for index in order {
            let old=rings[index]
            let oldCenter=old.map {$0.mesh.origin+SIMD2(repeating:$0.span*0.5)}
            let recenter=oldCenter.map {plan.moves(index,from:$0)} ?? true
            let priority=index==0 && !prior.far.contains(view.position)
            let refining=idle && warmed[index]
            guard recenter || priority || (index==2 && lastProfile != plan.detail) || adaptive != nil && touch[index] || refining else {continue}
            let wanted=refining ? oldCenter ?? plan.snapped(index):plan.snapped(index)
            if refining {warmed[index]=false}
            let candidate:TerrainCascade.Ring?
            if index==2,let movingAlpineDetail {
                candidate=try await movingAlpineDetail(wanted,plan.snaps[index],plan.detail)
            } else if let adaptive,let layout {
                attempts[index]=now
                candidate=try await adaptive(index,wanted,plan.snaps[index],layout.span(index,profile:plan.detail),layout.levels(index))
            } else {candidate=try await read(index,wanted,plan.snaps[index])}
            try ensureCurrent()
            guard let candidate else {
                if index==0 || cohesive {return nil} // Never replace a missing far window with unrelated height.
                continue // Do not discard an admitted finer overlay just because the next one is missing.
            }
            let center=candidate.mesh.origin+SIMD2(repeating:candidate.span/2)
            guard hypot(center.x-wanted.x,center.y-wanted.y)<1e-6 else {
                if cohesive {return nil}
                continue
            }
            if index==0 && !candidate.contains(view.position) {return nil}
            if refining,let old {
                let next=candidate.surface.mixedLevels ?? candidate.surface.level
                let previous=old.surface.mixedLevels ?? old.surface.level
                let floor=candidate.surface.level,priorFloor=old.surface.level
                guard floor.dem>=priorFloor.dem,floor.color>=priorFloor.color,
                      next.dem>=previous.dem,next.color>=previous.color else {continue}
                let rangesImprove=floor.dem>priorFloor.dem || floor.color>priorFloor.color ||
                    next.dem>previous.dem || next.color>previous.color
                guard candidate.surface.improvesDetail(over:old.surface) ?? rangesImprove else {continue}
            }
            if let old,old.surface.generation==candidate.surface.generation,
               old.mesh.origin==candidate.mesh.origin,old.mesh.spacing==candidate.mesh.spacing,old.surface.level==candidate.surface.level {continue}
            rings[index]=candidate;touched.append(index);updatedDetail=updatedDetail || index==2
            if adaptive != nil && layout != nil && !cohesive {break}
        }
        try ensureCurrent()
        guard !touched.isEmpty,let far=rings[0],far.contains(view.position),
              let proposed=try? TerrainCascade(far:far,mid:rings[1],detail:rings[2]) else {return nil}
        if cohesive {
            guard complete(proposed) else {return nil}
            try validate?()
        }
        // Existing fine coverage cannot be silently dropped by a far move.
        return Candidate(rings:proposed,updatesDetail:updatedDetail,ticket:ticket,plan:plan,touched:touched)
    }
    public func admit(_ candidate:Candidate,at position:SIMD2<Double>,completedAt:Double?=nil)->Bool {
        guard candidate.ticket==serial,candidate.rings.far.contains(position),!Task.isCancelled else {return false}
        if cohesive {
            guard complete(candidate.rings) else {return false}
            do {try validate?()} catch {
                // A failed source seal revokes the staged ticket; repairing
                // a manifest requires recomputing the full candidate.
                serial &+= 1
                return false
            }
        }
        if let completedAt,completedAt.isFinite {
            for tier in candidate.touched {attempts[tier]=max(attempts[tier],completedAt)}
        }
        serial &+= 1;current=candidate.rings;if candidate.updatesDetail {lastProfile=candidate.plan.detail}
        for tier in candidate.touched {warmed[tier]=false}
        return true
    }
}
