// Portable evidence and exact local tile inventory for the stock Alpine lens widths.
import Foundation
import TailfinCore

enum AlpineMovingDetail {
    struct Cue:Sendable {
        let altitude:Double
        let width:Double?
        var movement:RollingTerrainCascade.Movement {
            let yaw=SourceAlpineEntry.yaw,camera=SIMD2(-sin(yaw),-cos(yaw))
            return SourceAlpineEntry.terrainMovement(at:SourceAlpineEntry.start,camera:camera,effectiveAltitude:altitude,
               lens:width.map {(SourceAlpineEntry.landmark,$0)},latitude:nil)
        }
    }
    private static let cues=[Cue(altitude:7000,width:nil),Cue(altitude:6500,width:nil),
      Cue(altitude:4500,width:nil),Cue(altitude:4500,width:3970),Cue(altitude:4500,width:2120),
      Cue(altitude:4500,width:1070),Cue(altitude:4500,width:520)]

    struct Row:Encodable {
        let span:Int
        let center:[Double]
        let snap:Double
        let dem,rgb:Int
        let elevation,imagery:[String]
    }
    struct Plan:Encodable {
        let rendered=false,provider=false
        let windows:[Row]
    }
    static func plan()async throws->Plan {
        let reference=SourceAlpineEntry.reference
        guard let anchor=GeoAnchor(latitude:reference.x,longitude:reference.y) else {throw TerrainCascade.Issue.invalid}
        let reader=try SurfaceStream(anchor:anchor,spacing:28000/256,count:257,sealedAlpineSource:true,source:{_ in
            throw TerrainCascade.Issue.invalid // Inventory must not read any tile.
        })
        var rows=[Row]()
        for cue in cues {
            let plan=RollingTerrainCascade.Plan(cue.movement),center=plan.snapped(2),snap=plan.snaps[2]
            let window=try await reader.planExactAlpineDetail(at:center,snap:snap,profile:plan.detail)
            func names(_ layer:SurfaceStream.Layer)->[String] {
                window.tiles.filter {$0.layer==layer}.map { item in
                    let a=item.address
                    return "detail/\(layer.rawValue)/\(a.zoom)/\(a.x)-\(a.y).rgb"
                }
            }
            rows.append(Row(span:plan.detail.window,center:[center.x,center.y],snap:snap,dem:window.level.dem,
                            rgb:window.level.color,elevation:names(.elevation),imagery:names(.imagery)))
        }
        return Plan(windows:rows)
    }

    struct Check:Encodable {
        let rendered=false,provider=false
        let spans:[Int]
        let pairs:[[Int]]
        let firstColors:[[UInt8]]
        let firstHeights:[Float]
        let firstCenter:[Double]
        let previousHeld:Bool,coarseUnchanged:Bool,fixedControl:Bool
    }

    static func check(_ folder:URL,missingMacro:Bool)async throws->Check {
        let loaded=try await LocalTerrainCascade.load(folder,cohesive:true,sourceAlpine:true,sealedAlpineSource:true)
        guard let baseMid=loaded.rings.mid,let startup=loaded.rings.detail else {throw TerrainCascade.Issue.invalid}
        let moving=try LocalTerrainCascade.rolling(folder,initial:loaded,cohesive:true,movingAlpineDetail:true)
        let fixed=try LocalTerrainCascade.rolling(folder,initial:loaded,cohesive:true)
        let initial=try await moving.prepare(cues[0].movement)
        guard initial==nil else {throw TerrainCascade.Issue.invalid}
        let same=try await fixed.prepare(cues[1].movement)
        guard intSpan(await fixed.snapshot().detail)==28000,
              same.map({intSpan($0.rings.detail)==28000}) ?? true
        else {throw TerrainCascade.Issue.invalid}
        var spans=[Int(startup.span)],pairs=[[startup.surface.level.dem,startup.surface.level.color]]
        var rgb=[Array(startup.surface.rgba.prefix(4))],heights=[startup.mesh.heights[0]]
        var firstCenter=[Double]()
        let expected=try await plan().windows
        for i in [1,2,3,4,5,6] {
            let cue=cues[i],before=await moving.snapshot()
            let next=try await moving.prepare(cue.movement)
            if missingMacro && i==6 {
                guard next==nil,let detail=(await moving.snapshot()).detail,let previous=before.detail,
                      detail.mesh.origin==previous.mesh.origin,detail.surface.generation==previous.surface.generation,
                      detail.surface.rgba==previous.surface.rgba,detail.mesh.heights==previous.mesh.heights
                else {throw TerrainCascade.Issue.invalid}
                break
            }
            guard let next,let detail=next.rings.detail,let mid=next.rings.mid,
                  next.rings.far.surface.generation==loaded.rings.far.surface.generation,mid.surface.generation==baseMid.surface.generation,
                  next.rings.far.surface.rgba==loaded.rings.far.surface.rgba,mid.surface.rgba==baseMid.surface.rgba,
                  next.rings.far.mesh.heights==loaded.rings.far.mesh.heights,mid.mesh.heights==baseMid.mesh.heights,
                  intSpan(detail)==expected[i].span,detail.surface.mixedLevels==nil,
                  detail.surface.level.dem==expected[i].dem,detail.surface.level.color==expected[i].rgb,
                  await moving.admit(next,at:cue.movement.position)
            else {throw TerrainCascade.Issue.invalid}
            let center=detail.mesh.origin+SIMD2(repeating:detail.span/2)
            guard [center.x,center.y]==expected[i].center else {throw TerrainCascade.Issue.invalid}
            if i==1 {firstCenter=[center.x,center.y]}
            spans.append(expected[i].span);pairs.append([expected[i].dem,expected[i].rgb])
            rgb.append(Array(detail.surface.rgba.prefix(4)));heights.append(detail.mesh.heights[0])
        }
        return Check(spans:spans,pairs:pairs,firstColors:rgb,firstHeights:heights,firstCenter:firstCenter,
                     previousHeld:missingMacro,coarseUnchanged:true,fixedControl:true)
    }

    private static func intSpan(_ band:TerrainCascade.Ring?)->Int {Int(band?.span.rounded() ?? 0)}
}
