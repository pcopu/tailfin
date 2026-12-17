import Foundation
import TailfinCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

if CommandLine.arguments.dropFirst().first=="--check-polar-surface" {
    do {
        let fields=CommandLine.arguments
        guard [3,5,7].contains(fields.count),let mode=PolarSurface(rawValue:fields[2]) else {throw PolarSurface.Issue.launch}
        var point=SIMD2<Double>.zero,chart:PolarChart?
        if fields.count>=5 {
            guard let x=Double(fields[3]),let z=Double(fields[4]),abs(x)<=10_000_000,abs(z)<=10_000_000 else {throw PolarSurface.Issue.launch}
            point=SIMD2(x,z)
        }
        if fields.count==7 {
            guard fields[5]=="--polar-origin" else {throw PolarSurface.Issue.launch}
            chart=try mode.chart(fields[6])
        }
        let snapshot=try mode.generate(at:PolarSurface.center(near:point),generation:1)
        struct Report:Encodable {
            let mode:String;let procedural=true;let rendered=false;let surface:FlightCapture.Surface
            let origin,position,reprojected:[Double]?
        }
        func pair(_ value:SIMD2<Double>?)->[Double]? {value.map {[$0.x,$0.y]}}
        let location=chart?.coordinates(at:point)
        let report=Report(mode:mode.rawValue,surface:.init(snapshot),origin:pair(chart?.origin),position:pair(location),
                          reprojected:pair(location.flatMap {chart?.world(latitude:$0.x,longitude:$0.y)}))
        FileHandle.standardOutput.write(try JSONEncoder().encode(report))
        print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if ["--check-polar-water-option","--check-polar-atmosphere-option"].contains(CommandLine.arguments.dropFirst().first ?? "") {
    do {
        let a=Array(CommandLine.arguments.dropFirst(2))
        guard let polar=try PolarSurface.option(a) else {throw PolarSurface.Issue.launch}
        struct Report:Encodable {
            let kind:String;let wide,water,aerial,sky,normals,terrainSun,landMaterial,detailProfile,waterClouds:Bool
            let history,cloudPhase,display,bloom,packedMid,packedDetail,packedFar,rebase,packedWater:Bool?
            let rendered=false;let provider=false
        }
        let value=Report(kind:polar.kind.rawValue,wide:polar.wide,water:polar.water,aerial:polar.aerial,sky:polar.sky,normals:polar.normals,terrainSun:polar.terrainSun,landMaterial:polar.landMaterial,detailProfile:polar.detailProfile,waterClouds:polar.waterClouds,history:polar.history ? true:nil,cloudPhase:polar.cloudPhase ? true:nil,
                         display:polar.display ? true:nil,bloom:polar.bloom ? true:nil,packedMid:polar.packedMid ? true:nil,packedDetail:polar.packedDetail ? true:nil,packedFar:polar.packedFar ? true:nil,rebase:polar.rebase ? true:nil,packedWater:polar.packedWater ? true:nil)
        FileHandle.standardOutput.write(try JSONEncoder().encode(value));exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-polar-normal-bands" {
    do {
        let a=CommandLine.arguments
        guard a.count==3,let kind=PolarSurface(rawValue:a[2]),
              let source=try kind.expanded(point:.zero,direction:SIMD2(0,-1))
        else {throw PolarSurface.Issue.launch}
        for words in try PolarMacroNormalMetal.pack(source.rings) {
            FileHandle.standardOutput.write(words.withUnsafeBytes {Data($0)})
        }
        exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-polar-packed-mid" {
    do {
        let a=CommandLine.arguments
        guard a.count==3,let kind=PolarSurface(rawValue:a[2]),
              let wide=try kind.expanded(point:.zero,direction:SIMD2(0,-1)),let mid=wide.rings.mid
        else {throw PolarSurface.Issue.launch}
        let packed=try PolarPackedMidBand(kind,mid:mid)
        guard packed.matches(kind,mid:mid) else {throw TerrainCascade.Issue.invalid}
        FileHandle.standardOutput.write(packed.words.withUnsafeBytes {Data($0)})
        exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-polar-packed-detail" {
    do {
        let a=CommandLine.arguments
        guard a.count==4,let kind=PolarSurface(rawValue:a[2]),["standard","lens"].contains(a[3])
        else {throw PolarSurface.Issue.launch}
        let direction=SIMD2<Double>(0,-1)
        let lens:(SIMD2<Double>,Double)?=a[3]=="lens" ? (SIMD2(2175,-1725),520):nil
        guard let intent=PolarSurface.DetailIntent(point:.zero,look:direction,altitude:5000,lens:lens),
              let nextIntent=PolarSurface.DetailIntent(point:.zero,look:direction,altitude:7000),
              let wide=try kind.expanded(point:.zero,direction:direction,detailIntent:intent),
              let changed=try kind.expanded(point:.zero,direction:direction,previous:wide,detailIntent:nextIntent)
        else {throw TerrainCascade.Issue.invalid}
        let packed=try PolarPackedDetailBand(kind,wide:wide)
        guard packed.matches(kind,wide:wide),
              !packed.matches(kind == .arctic ? .antarctic:.arctic,wide:wide),
              !packed.matches(kind,wide:changed),
              !PolarPackedDetailBand.updates(from:wide,to:wide,rebuild:false),
              PolarPackedDetailBand.updates(from:wide,to:wide,rebuild:true),
              PolarPackedDetailBand.updates(from:wide,to:changed,rebuild:false)
        else {throw TerrainCascade.Issue.invalid}
        FileHandle.standardOutput.write(packed.words.withUnsafeBytes {Data($0)})
        exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-polar-packed-far" {
    do {
        let a=CommandLine.arguments
        guard a.count==3,let kind=PolarSurface(rawValue:a[2]) else {throw PolarSurface.Issue.launch}
        let direction=SIMD2<Double>(0,-1),shift=SIMD2<Double>(40_000,0)
        guard let wide=try kind.expanded(point:.zero,direction:direction),
              let changed=try kind.expanded(point:shift,direction:direction,previous:wide)
        else {throw TerrainCascade.Issue.invalid}
        let packed=try PolarPackedFarBand(kind,wide:wide)
        guard packed.matches(kind,wide:wide),
              !packed.matches(kind == .arctic ? .antarctic:.arctic,wide:wide),
              !packed.matches(kind,wide:changed),
              !PolarPackedFarBand.updates(from:wide,to:wide,rebuild:false),
              PolarPackedFarBand.updates(from:wide,to:wide,rebuild:true),
              PolarPackedFarBand.updates(from:wide,to:changed,rebuild:false)
        else {throw TerrainCascade.Issue.invalid}
        FileHandle.standardOutput.write(packed.words.withUnsafeBytes {Data($0)})
        exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

await AlpineCommands.run()

if CommandLine.arguments.dropFirst().first=="--check-polar-coverage" {
    do {
        let args=CommandLine.arguments
        guard args.count==7,let mode=PolarSurface(rawValue:args[2]),
              let x=Double(args[3]),let z=Double(args[4]),abs(x)<=120_000,abs(z)<=120_000,
              let u=Double(args[5]),let v=Double(args[6]),hypot(u,v)<=1.00001,
              let initial=try mode.expanded(point:.zero,direction:SIMD2(0,-1))
        else {throw PolarSurface.Issue.launch}
        struct Ring:Encodable {
            let span:Double,source:FlightCapture.Surface
        }
        struct Coverage:Encodable {
            let rendered=false;let provider=false;let wider:Bool
            let initial,result:[Ring];let centers:[[Double]]
            let flightHeight:Double?,previousHeight:Double?
        }
        let point=SIMD2(x,z)
        let candidate=try mode.expanded(point:point,direction:SIMD2(u,v),previous:initial)
        let current=candidate ?? initial
        func rows(_ r:TerrainCascade)->[Ring] {
            [Optional(r.far),r.mid,r.detail].compactMap { ring in ring.map {
                Ring(span:$0.span,source:FlightCapture.Surface($0.surface))
            } }
        }
        let centers=[current.farCenter,current.midCenter,current.nearCenter].map {[$0.x,$0.y]}
        let report=Coverage(wider:candidate != nil,initial:rows(initial.rings),result:rows(current.rings),centers:centers,
                            flightHeight:current.rings.flightHeight(at:point),previousHeight:initial.rings.flightHeight(at:point))
        FileHandle.standardOutput.write(try JSONEncoder().encode(report));exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-polar-detail-layout" {
    do {
        let a=CommandLine.arguments
        struct Frame:Decodable {let point,look:[Double];let altitude:Double;let lens:[Double]?}
        struct Cue:Decodable {let frame:Frame;let observed:Frame?;let warp:Bool?}
        struct Row:Encodable {
            let replaced,rejected:Bool;let profile:[Int];let centers:[[Double]]
            let bands:[FlightCapture.Surface];let physicalHeight:Double?
            let reuse,resetForRefresh:[Bool]?
        }
        guard a.count==4,let kind=PolarSurface(rawValue:a[2]),a[3].utf8.count<20_000,
              let route=try? JSONDecoder().decode([Cue].self,from:Data(a[3].utf8)),(1...64).contains(route.count)
        else {throw PolarSurface.Issue.launch}
        func unpack(_ f:Frame)throws->(SIMD2<Double>,SIMD2<Double>,PolarSurface.DetailIntent) {
            guard f.point.count==2,f.look.count==2,f.point.allSatisfy({abs($0)<=150_000}),
                  f.look.allSatisfy({abs($0)<=1}),(0...20_000).contains(f.altitude),
                  f.lens.map({$0.count==3 && abs($0[0])<=150_000 && abs($0[1])<=150_000 && (1...100_000).contains($0[2])}) ?? true
            else {throw PolarSurface.Issue.launch}
            let point=SIMD2(f.point[0],f.point[1]),look=SIMD2(f.look[0],f.look[1])
            let lens=f.lens.map {(SIMD2($0[0],$0[1]),$0[2])}
            guard let intent=PolarSurface.DetailIntent(point:point,look:look,altitude:f.altitude,lens:lens)
            else {throw PolarSurface.Issue.launch}
            return (point,look,intent)
        }
        var prior:PolarSurface.Wide?,rows=[Row]()
        for cue in route {
            let (point,look,intent)=try unpack(cue.frame)
            let candidate=try kind.expanded(point:point,direction:look,previous:prior,detailIntent:intent,warp:cue.warp==true)
            let actual=cue.observed ?? cue.frame
            let (at,_,now)=try unpack(actual)
            let admitted=candidate.map { proposed in
                now.admits(proposed) && (prior==nil || prior?.rings.flightHeight(at:at) != nil) &&
                    (proposed.rings.flightHeight(at:at).map {actual.altitude>max(0,$0)} ?? false)
            } ?? false
            guard let current=admitted ? candidate:prior,let profile=current.nearProfile,
                  let mid=current.rings.mid,let near=current.rings.detail else {throw PolarSurface.Issue.launch}
            let rings=[current.rings.far,mid,near],centers=[current.farCenter,current.midCenter,current.nearCenter]
            let reuse=admitted ? PolarBandReuse.plan(from:prior?.rings,to:current.rings).slots:nil
            let physical=current.rings.flightHeight(at:at)
            let resets:[Bool]?=admitted && prior != nil ? [false,true].map {
                PolarSurface.invalidatesCloudHistory(rebuild:false,detail:true,original:$0)
            }:nil
            rows.append(Row(replaced:admitted,rejected:candidate != nil && !admitted,
                            profile:[profile.window,profile.bias,profile.recenter,profile.zoom],centers:centers.map {[$0.x,$0.y]},
                            bands:rings.map {FlightCapture.Surface($0.surface)},physicalHeight:physical,reuse:reuse,
                            resetForRefresh:resets))
            prior=current
        }
        guard let prior else {throw PolarSurface.Issue.launch}
        let rebuildRefused=PolarBandReuse.plan(from:prior.rings,to:prior.rings,newChart:true).slots==[false,false,false]
        let positiveZero:[Float]=[0,7],negativeZero:[Float]=[Float(bitPattern:0x8000_0000),7]
        let signedZeroRefused=positiveZero.withUnsafeBytes { first in
            negativeZero.withUnsafeBytes { second in !PolarBandReuse.exact(first,second) }
        }
        struct Report:Encodable {
            let rendered=false;let provider=false;let rows:[Row]
            let rebuildRefused,signedZeroRefused:Bool
            let resetForCanonicalRebuild:[Bool]
        }
        let canonical=[false,true].map {PolarSurface.invalidatesCloudHistory(rebuild:true,detail:true,original:$0)}
        let report=Report(rows:rows,rebuildRefused:rebuildRefused,signedZeroRefused:signedZeroRefused,
                          resetForCanonicalRebuild:canonical)
        FileHandle.standardOutput.write(try JSONEncoder().encode(report));exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-polar-packed-rebase" {
    do {
        let a=CommandLine.arguments
        guard a.count==6,let kind=PolarSurface(rawValue:a[2]),let x=Double(a[4]),let z=Double(a[5]),
              abs(x)<=100_000,abs(z)<=100_000 else {throw PolarSurface.Issue.launch}
        let chart=try kind.chart(a[3]),point=SIMD2<Double>(x,z),direction=SIMD2<Double>(0,-1)
        let plane=FixedWing(tuning:FlightAirframe.light.tuning,position:SIMD3(x,5000,z),yaw:0.55,altitude:5000)
        guard let intent=PolarSurface.DetailIntent(point:point,look:direction,altitude:5000),
              let original=try kind.expanded(point:point,direction:direction,detailIntent:intent),
              let mid=original.rings.mid,
              let shift=try kind.shiftWide(chart:chart,flight:plane,holding:original),
              let canonical=PolarSurface.DetailIntent(point:.zero,look:direction,altitude:5000),
              let rebuilt=try kind.expanded(point:.zero,direction:direction,previous:shift.field,
                                            rebuildChart:true,detailIntent:canonical),
              let rebuiltMiddle=rebuilt.rings.mid else {throw TerrainCascade.Issue.invalid}
        let old=try [PolarPackedFarBand(kind,wide:original).words,PolarPackedMidBand(kind,mid:mid).words,
             PolarPackedDetailBand(kind,wide:original).words]
        let transfer=try PolarPackedTranslation(from:original,to:shift.field,shift:shift.origin)
        func rejects(_ candidate:PolarSurface.Wide,_ delta:SIMD2<Double>)->Bool {
            (try? PolarPackedTranslation(from:original,to:candidate,shift:delta))==nil
        }
        guard rejects(shift.field,shift.origin+SIMD2(1,0)),rejects(rebuilt,shift.origin),
              shift.field.rings.far.mesh.origin==original.rings.far.mesh.origin-shift.origin,
              let near=shift.field.rings.detail
        else {throw TerrainCascade.Issue.invalid}
        var rgba=near.surface.rgba;rgba[0] ^= 1
        let damaged=SurfaceStream.Snapshot(mesh:near.mesh,rgba:rgba,level:near.surface.level,
                                           generation:near.surface.generation)
        guard let bad=TerrainCascade.Ring(damaged) else {throw TerrainCascade.Issue.invalid}
        let badRings=try TerrainCascade(far:shift.field.rings.far,mid:shift.field.rings.mid,detail:bad)
        let stale=PolarSurface.Wide(rings:badRings,farCenter:shift.field.farCenter,midCenter:shift.field.midCenter,
                                    nearCenter:shift.field.nearCenter,nearProfile:shift.field.nearProfile)
        guard rejects(stale,shift.origin) else {throw TerrainCascade.Issue.invalid}
        let new=try [PolarPackedFarBand(kind,wide:rebuilt).words,PolarPackedMidBand(kind,mid:rebuiltMiddle).words,
                    PolarPackedDetailBand(kind,wide:rebuilt).words]
        func bands(_ wide:PolarSurface.Wide)->[FlightCapture.Surface] {
            [Optional(wide.rings.far),wide.rings.mid,wide.rings.detail].compactMap {$0.map {FlightCapture.Surface($0.surface)}}
        }
        func digests(_ values:[[UInt16]])->[String] {
            values.map {$0.withUnsafeBytes {LocalDigest.sha256(Data($0))}}
        }
        let position=shift.flight.position
        let motion=shift.flight.velocity==plane.velocity && shift.flight.yaw==plane.yaw &&
            shift.flight.bank==plane.bank && shift.flight.engine.rpm==plane.engine.rpm
        struct Report:Encodable {
            let rendered=false;let provider=false
            let heldCount:Int;let words:[Int];let before,after:[FlightCapture.Surface]
            let oldPacked,newPacked:[String];let chart,position:[Double]
            let groundError:Double;let motion:Bool
        }
        guard let h=original.rings.flightHeight(at:point),let q=shift.field.rings.flightHeight(at:.zero)
        else {throw TerrainCascade.Issue.invalid}
        let report=Report(heldCount:3,words:old.map(\.count),before:bands(transfer.old),after:bands(transfer.held),
                          oldPacked:digests(old),newPacked:digests(new),
                          chart:[shift.chart.origin.x,shift.chart.origin.y],position:[position.x,position.y,position.z],
                          groundError:abs(h-q),motion:motion)
        FileHandle.standardOutput.write(try JSONEncoder().encode(report));exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-polar-coverage-rebase" {
    do {
        let a=CommandLine.arguments
        guard a.count==7,let kind=PolarSurface(rawValue:a[2]),let x=Double(a[4]),let z=Double(a[5]),
              abs(x)<=120_000,abs(z)<=120_000,let altitude=Double(a[6]),(0...12_000).contains(altitude)
        else {throw PolarSurface.Issue.launch}
        let chart=try kind.chart(a[3]),point=SIMD2(x,z)
        guard let source=try kind.expanded(point:point,direction:SIMD2(0,-1)) else {throw PolarSurface.Issue.launch}
        let plane=FixedWing(tuning:FlightAirframe.light.tuning,position:SIMD3(x,altitude,z),yaw:0.55,altitude:altitude)
        let stage=try kind.shiftWide(chart:chart,flight:plane,holding:source)
        struct Report:Encodable {
            let rendered=false;let provider=false;let shifted:Bool
            let chart,position:[Double];let held:[FlightCapture.Surface];let before:[FlightCapture.Surface]
            let rebuilt:[FlightCapture.Surface]?;let groundError:Double?;let unchangedMotion:Bool?
        }
        func surfaces(_ s:PolarSurface.Wide)->[FlightCapture.Surface] {
            [Optional(s.rings.far),s.rings.mid,s.rings.detail].compactMap { $0.map {FlightCapture.Surface($0.surface)} }
        }
        let native=stage?.flight ?? plane,current=stage?.chart ?? chart
        let rebuilt=try stage.flatMap {
            try kind.expanded(point:.zero,direction:SIMD2(0,-1),previous:$0.field,rebuildChart:true)
        }
        let ground=stage.flatMap { shifted in
            source.rings.flightHeight(at:point).flatMap { before in shifted.field.rings.flightHeight(at:.zero).map{abs($0-before)} }
        }
        let motion=stage.map {$0.flight.velocity==plane.velocity && $0.flight.yaw==plane.yaw &&
            $0.flight.bank==plane.bank && $0.flight.autopilot==plane.autopilot && $0.flight.engine.rpm==plane.engine.rpm}
        let report=Report(shifted:stage != nil,chart:[current.origin.x,current.origin.y],
                          position:[native.position.x,native.position.y,native.position.z],held:surfaces(stage?.field ?? source),
                          before:surfaces(source),rebuilt:rebuilt.map(surfaces),groundError:ground,unchangedMotion:motion)
        FileHandle.standardOutput.write(try JSONEncoder().encode(report));exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-polar-rebase" {
    do {
        let a=CommandLine.arguments
        guard a.count==7,let x=Double(a[4]),let z=Double(a[5]),let altitude=Double(a[6]),
              abs(x)<=1_000_000,abs(z)<=1_000_000,(0...12_000).contains(altitude),
              let launch=try PolarSurface.option(["--polar-surface",a[2],"--polar-origin",a[3],"--polar-rebase","original-browser"]),
              let chart=launch.chart,launch.rebase else {throw PolarSurface.Issue.launch}
        let at=SIMD2(x,z)
        let snapshot=try launch.kind.generate(at:PolarSurface.center(near:at),generation:1)
        let aircraft=FixedWing(tuning:FlightAirframe.light.tuning,position:SIMD3(x,altitude,z),yaw:0.55,altitude:altitude)
        struct Report:Encodable {
            let rendered=false
            let shifted,unchangedTerrain,unchangedFlight,newFieldAccepted,staleFieldRejected:Bool
            let origin,position,bounds:[Double]
        }
        guard let next=try launch.kind.shift(chart:chart,flight:aircraft,holding:snapshot) else {
            FileHandle.standardOutput.write(try JSONEncoder().encode(Report(shifted:false,unchangedTerrain:true,
                unchangedFlight:true,newFieldAccepted:false,staleFieldRejected:true,
                origin:[chart.origin.x,chart.origin.y],position:[x,altitude,z],bounds:[snapshot.mesh.origin.x,snapshot.mesh.origin.y])))
            exit(0)
        }
        let replacement=try launch.kind.generate(at:.zero,generation:2)
        let valid=launch.kind.admitsReplacement(replacement,after:next.surface,flight:next.flight,chartShifted:true)
        let refused = !launch.kind.admitsReplacement(snapshot,after:next.surface,flight:next.flight,chartShifted:true)
        let ground=next.surface.mesh
        let same=next.flight.velocity==aircraft.velocity && next.flight.yaw==aircraft.yaw &&
                 next.flight.bank==aircraft.bank && next.flight.engine.rpm==aircraft.engine.rpm &&
                 next.flight.autopilot==aircraft.autopilot && next.flight.selectedAltitude==aircraft.selectedAltitude
        let report=Report(shifted:true,unchangedTerrain:ground.heights==snapshot.mesh.heights && next.surface.rgba==snapshot.rgba,
            unchangedFlight:same,newFieldAccepted:valid,staleFieldRejected:refused,
            origin:[next.chart.origin.x,next.chart.origin.y],position:[next.flight.position.x,next.flight.position.y,next.flight.position.z],
            bounds:[ground.origin.x,ground.origin.y])
        FileHandle.standardOutput.write(try JSONEncoder().encode(report));exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

// No public-provider requests: absent cache argument is a pure plan, and
// execution accepts only the regular owned cache with explicit source scope.
if CommandLine.arguments.dropFirst().first=="--check-mapzen-polar-return" {
    do {
        let a=CommandLine.arguments
        guard [6,8,10].contains(a.count),let origin=TerrainStart.parse(a[2],allowPolar:true),
              let chart=PolarChart(latitude:origin.x,longitude:origin.y),
              let x=Double(a[3]),let z=Double(a[4]),abs(x)<=1_000_000,abs(z)<=1_000_000,
              let altitude=Double(a[5]),(0...12_000).contains(altitude),
              a.count==6 || a[6]=="--from-cache" else {throw TerrainStream.Issue.configuration}
        if a.count==10 {
            guard a[8]==TerrainStreamInput.MapzenCacheMode.option,
                  a[9]==TerrainStreamInput.MapzenCacheMode.cacheOnly.rawValue
            else {throw TerrainStream.Issue.configuration}
        }
        struct ReturnReport:Encodable {
            let rendered=false
            let entered:Bool,target:[Double]?,addresses:[[Int]]?,projected:[Double]?,aircraft:[Double]?
            let ground:Double?,heightSHA256:String?,preservedMotion:Bool?
        }
        func output(intent:PolarSurface.ReturnIntent?,stage:PolarSurface.PreparedReturn?=nil,
                    prior:FixedWing?=nil,admitted:FixedWing?=nil)throws->Never {
            let mesh=admitted == nil ? nil:stage?.window.mesh
            let coordinates=admitted.map {SIMD2($0.position.x,$0.position.z)}
            let position=admitted.map {[$0.position.x,$0.position.y,$0.position.z]}
            let kept=admitted.flatMap { next in prior.map { old in
                next.yaw==old.yaw && next.bank==old.bank && next.velocity==old.velocity &&
                next.selectedAltitude==old.selectedAltitude && next.engine.rpm==old.engine.rpm
            } }
            let expected=try intent?.plan().map {[$0.zoom,$0.x,$0.y]}
            let report=ReturnReport(entered:admitted != nil,target:intent.map {[$0.location.x,$0.location.y]},
                addresses:expected,projected:prior.flatMap {intent?.project(SIMD2($0.position.x,$0.position.z))}
                    .map {[$0.x,$0.y]},aircraft:position,ground:coordinates.flatMap {mesh?.height(at:$0)},
                heightSHA256:mesh.map { $0.heights.withUnsafeBytes { LocalDigest.sha256(Data($0)) } },
                preservedMotion:kept)
            FileHandle.standardOutput.write(try JSONEncoder().encode(report));exit(0)
        }
        let kind:PolarSurface=chart.north ? .arctic:.antarctic
        let at=SIMD2(x,z),snapshot=try kind.generate(at:PolarSurface.center(near:at),generation:1)
        let intent=PolarSurface.ReturnIntent(chart:chart,holding:snapshot.mesh,at:at)
        if a.count==6 || intent==nil {try output(intent:intent)}
        if let intent {
            let parent=URL(fileURLWithPath:a[7],isDirectory:true)
            let source=try TerrainStreamInput.mapzenFlight(center:intent.location,cache:parent,mode:.cacheOnly,
                                                           polarBoundary:.originalBrowserContinuation)
            let staged:PolarSurface.PreparedReturn
            do {staged=try await intent.prepare(from:source.stream)}
            catch TerrainStream.Issue.missing(_) {try output(intent:intent)}
            // Model a small real movement during the asynchronous request.
            let prior=FixedWing(tuning:FlightAirframe.light.tuning,position:SIMD3(x+18,altitude,z+22),
                               yaw:0.4,altitude:altitude)
            let admitted=staged.admit(prior,holding:snapshot.mesh)
            try output(intent:intent,stage:staged,prior:prior,admitted:admitted)
        }
        throw TerrainStream.Issue.configuration
    } catch {FileHandle.standardError.write(Data(("Mapzen return unavailable: "+String(describing:error)+"\n").utf8));exit(1)}
}

if CommandLine.arguments == [CommandLine.arguments[0],"--check-mapzen-curvature-admission"] {
    let scopes=(0..<16).map { mask in
        MapzenCurvatureMetal.admits(mapzen:mask&1 != 0,hasMesh:mask&2 != 0,hasStream:mask&4 != 0,otherScene:mask&8 != 0)
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(scopes));exit(0)
}

if CommandLine.arguments.dropFirst().first=="--check-mapzen-cloud-phase" {
    do {
        let a=CommandLine.arguments
        guard a.count==5,let origin=TerrainStart.parse(a[2]),
              let location=TerrainStart.parse(a[3],allowPolar:true),
              let boundary=TerrainStream.PolarBoundary(rawValue:a[4]),
              let anchor=GeoAnchor(latitude:origin.x,longitude:origin.y),
              let point=boundary == .originalBrowserContinuation
                ? anchor.originalPolarContinuation(latitude:location.x,longitude:location.y)
                : anchor.world(latitude:location.x,longitude:location.y),
              let ground=LiveCloudCoordinates.mapzenOrigin(anchor:anchor,local:point,boundary:boundary)
        else {throw TerrainStream.Issue.configuration}
        let wind=SIMD2(Weather.goldenCumulus.style.windX,Weather.goldenCumulus.style.windZ)
        guard var phase=LiveCloudCoordinates(location:ground,local:point,renderOrigin:.zero,
                                              weatherWind:wind,arrival:.geographicOnly)
        else {throw TerrainStream.Issue.configuration}
        struct Sample:Encodable {let renderOrigin,aircraft,offset,hero:[Double]}
        struct Report:Encodable {let rendered=false;let provider=false;let location,wind:[Double]
            let arrival:LiveCloudCoordinates.Arrival;let samples:[Sample];let admissions,displayAdmissions:[Bool]}
        func arr(_ p:SIMD2<Double>)->[Double] { [p.x,p.y] }
        var renderOrigin=SIMD2<Double>.zero,samples=[Sample]()
        func witness()->Sample? {
            phase.offset(renderOrigin:renderOrigin).map {Sample(renderOrigin:arr(renderOrigin),aircraft:arr(point-renderOrigin),
                                                               offset:arr($0),hero:arr(phase.hero))}
        }
        let steps:[(SIMD2<Double>,Double)]=[(.zero,0),(SIMD2(32_001,4_001),0.45),
                                          (SIMD2(-33_017,2_840),0.003),(SIMD2(15.031,-29.92),0)]
        for (shift,seconds) in steps {
            renderOrigin+=shift;phase.advance(seconds:seconds,wind:wind)
            guard let row=witness() else {throw TerrainStream.Issue.configuration}
            samples.append(row)
        }
        let admissions=(0..<16).map { mask in
            LiveCloudCoordinates.admitsMapzen(hdr:mask&1 != 0,sourceClouds:mask&2 != 0,measuredStream:mask&4 != 0,
                                               otherScene:mask&8 != 0)
        }
        let displayAdmissions=(0..<128).map { mask in
            FlightDisplayTransform.admitsLive(output:mask&1 != 0,bloom:mask&2 != 0,hdr:mask&4 != 0,
                originalClouds:mask&8 != 0,localPair:mask&16 != 0,geographicWeather:mask&32 != 0,mapzenPhase:mask&64 != 0)
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(Report(location:arr(ground),wind:arr(wind),
            arrival:phase.arrival,samples:samples,admissions:admissions,displayAdmissions:displayAdmissions)));exit(0)
    } catch {FileHandle.standardError.write(Data(("Mapzen cloud phase unavailable: "+String(describing:error)+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-polar-cloud-phase" {
    do {
        let a=CommandLine.arguments
        guard a.count==4,let cap=PolarSurface(rawValue:a[2]) else {throw PolarSurface.Issue.launch}
        let chart=try cap.chart(a[3]),plane=SIMD2<Double>(280,-360),origin=SIMD2<Double>.zero
        let style=Weather.goldenCumulus.style,wind=SIMD2(style.windX,style.windZ)
        guard let location=PolarSurface.cloudLocation(chart,at:plane),
              var phase=LiveCloudCoordinates(location:location,local:plane,renderOrigin:origin,weatherWind:wind,arrival:.geographicOnly)
        else {throw PolarSurface.Issue.launch}
        struct Shot:Encodable {let aircraft,origin,offset,hero:[Double]}
        struct Report:Encodable {
            let rendered=false;let provider=false
            let location,wind:[Double]
            let samples:[Shot];let reset:Shot
            let displayAdmissions:[Bool]
        }
        func pair(_ p:SIMD2<Double>)->[Double] {[p.x,p.y]}
        func shot(_ phase:LiveCloudCoordinates,_ origin:SIMD2<Double>)throws->Shot {
            guard let offset=phase.offset(renderOrigin:origin) else {throw PolarSurface.Issue.launch}
            return Shot(aircraft:pair(plane-origin),origin:pair(origin),offset:pair(offset),hero:pair(phase.hero))
        }
        let sign=chart.north ? -1.0:1.0
        let steps:[(SIMD2<Double>,Double)]=[(.zero,0),(SIMD2(32_001,sign*4_001),0.45),
                                          (SIMD2(-33_017,sign*2_840),0.003),(SIMD2(15.031,-29.92),0)]
        var offset=origin,shots=[Shot]()
        for (shift,seconds) in steps {
            offset+=shift;phase.advance(seconds:seconds,wind:wind)
            let sample=try shot(phase,offset);shots.append(sample)
        }
        guard let resetLocation=PolarSurface.cloudLocation(chart,at:plane),
              let reset=LiveCloudCoordinates(location:resetLocation,local:plane,renderOrigin:origin,
                                              weatherWind:wind,arrival:.geographicOnly)
        else {throw PolarSurface.Issue.launch}
        let displayAdmissions=(0..<256).map { mask in
            FlightDisplayTransform.admitsLive(output:mask&1 != 0,bloom:mask&2 != 0,hdr:mask&4 != 0,
                originalClouds:mask&8 != 0,localPair:mask&16 != 0,geographicWeather:mask&32 != 0,
                mapzenPhase:mask&64 != 0,polarPhase:mask&128 != 0)
        }
        let report=Report(location:pair(location),wind:pair(wind),samples:shots,reset:try shot(reset,origin),
                          displayAdmissions:displayAdmissions)
        FileHandle.standardOutput.write(try JSONEncoder().encode(report));exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-framed-motion" {
    do {
        let motion=try await FramedMotion.prepare(Array(CommandLine.arguments.dropFirst(2)))
        FileHandle.standardOutput.write(try JSONEncoder().encode(motion.report))
        print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

#if !os(macOS)
if CommandLine.arguments.dropFirst().first=="--capture-framed-motion" {
    FileHandle.standardError.write(Data("Framed motion capture requires macOS and a physical Metal GPU. No images written.\n".utf8))
    exit(1)
}
#endif

if CommandLine.arguments.dropFirst().first=="--check-scenery-once" {
    do {
        let input=try await SceneryCapture.prepare(Array(CommandLine.arguments.dropFirst(2)))
        FileHandle.standardOutput.write(try JSONEncoder().encode(input.report))
        print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

#if !os(macOS)
if CommandLine.arguments.dropFirst().first=="--capture-scenery-once" {
    FileHandle.standardError.write(Data("Fixed scenery capture requires a physical Apple Metal GPU. No images written.\n".utf8))
    exit(1)
}
#endif

if CommandLine.arguments.dropFirst().first=="--check-framed-capture" {
    do {
        let input=try await FramedCapture.prepare(Array(CommandLine.arguments.dropFirst(2)))
        FileHandle.standardOutput.write(try JSONEncoder().encode(input.report))
        print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-offline-fleet" {
    do {
        let fleet=try OfflineFleet(Array(CommandLine.arguments.dropFirst(2)))
        let report=try await fleet.check()
        FileHandle.standardOutput.write(try JSONEncoder().encode(report))
        print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-offline-library" {
    do {
        let launch=try OfflineFlightLibrary.Launch(Array(CommandLine.arguments.dropFirst(2)))
        let encoder=JSONEncoder()
        if launch.renderer == .strictHDR {
            struct Report:Encodable {
                let features:OfflineFlightLibrary.Report
                let renderer="experimental-hdr",cloudField="original"
                let fallbackAllowed=false,layoutOnly=true,rendered=false,provider=false
            }
            let flags=Array(launch.arguments.suffix(4))
            guard flags==["--renderer","experimental-hdr","--cloud-field","original"]
            else {throw OfflineFlightLibrary.Issue.directory}
            FileHandle.standardOutput.write(try encoder.encode(Report(features:launch.library.report)))
        } else {FileHandle.standardOutput.write(try encoder.encode(launch.library.report))}
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)
    }
}

if CommandLine.arguments.dropFirst().first=="--preflight-offline-library" {
    do {
        let launch=try OfflineFlightLibrary.Launch(Array(CommandLine.arguments.dropFirst(2)))
        guard launch.renderer == .strictHDR else {throw OfflineFlightLibrary.Issue.directory}
        let opening=try await LocalSurfaceInput.resolveOpening(launch.library.worldDirectory,position:nil)
        let result=opening.result, surface=result.surface
        struct Pair:Encodable {
            let resolvedDefaultPair=true
            let resolvedOpeningPair,atlasChoicePending:Bool
            let coverage:String
            let demZoom,imageryZoom,columns,rows:Int
            let elevationEncoding="float32",imageryEncoding="srgba8"
            let rendered=false,gpuChecked=false,provider=false
        }
        // The strict flight presents the Atlas picker when a catalog is
        // present. Its selected destination can't be known from preflight.
        let pending=launch.library.report.atlas
        let proof=Pair(resolvedOpeningPair:!pending,atlasChoicePending:pending,coverage:result.status.rawValue,
            demZoom:surface.level.dem,imageryZoom:surface.level.color,columns:surface.mesh.count,rows:surface.mesh.count)
        FileHandle.standardOutput.write(try JSONEncoder().encode(proof));exit(0)
    } catch {
        // Do not echo file paths, coordinates, hashes, or underlying decoder messages.
        FileHandle.standardError.write(Data("Unable to resolve a complete local opening pair for the strict offline library.\n".utf8));exit(1)
    }
}

if CommandLine.arguments.dropFirst().first=="--check-offline-hdr-policy" {
    do {
        guard CommandLine.arguments.count==2 else {throw OfflineFlightLibrary.Issue.directory}
        struct Proof:Encodable {
            let combinations,strictAdmitted,legacyAdmitted,strictWithheld:Int
            let provider=false,rendered=false
        }
        var legacy=0,strict=0,withheld=0
        let renderers:[OfflineFlightLibrary.Renderer]=[.legacy,.strictHDR]
        for mask in 0..<8 {
            let paired=mask&1 != 0,hdr=mask&2 != 0,cloud=mask&4 != 0
            for renderer in renderers {
                let admitted=renderer.admits(paired:paired,hdr:hdr,originalCloudField:cloud)
                guard admitted==(renderer == .legacy || mask==7),
                      renderer.frame(hdrEncoded:true) == .hdr
                else {throw OfflineFlightLibrary.Issue.directory}
                if renderer == .legacy {
                    guard renderer.frame(hdrEncoded:false) == .legacy else {throw OfflineFlightLibrary.Issue.directory}
                    if admitted {legacy+=1}
                } else {
                    guard renderer.frame(hdrEncoded:false) == .withhold else {throw OfflineFlightLibrary.Issue.directory}
                    if admitted {strict+=1}
                    withheld+=1
                }
            }
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(
            Proof(combinations:16,strictAdmitted:strict,legacyAdmitted:legacy,strictWithheld:withheld)));exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if [3,4].contains(CommandLine.arguments.count) && CommandLine.arguments[1]=="--flyby-caption" {
    do {
        let a=CommandLine.arguments
        let payload=try FlybyCaption.make(code:a[2],deployment:a.count==4 ? a[3]:nil)
        struct Report:Encodable {let caption:String;let payload:FlybyCaption}
        FileHandle.standardOutput.write(try JSONEncoder().encode(Report(caption:payload.caption,payload:payload)));exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)
    }
}

if CommandLine.arguments.dropFirst().first=="--check-album-regional-revisit" {
    struct AlbumProof:Encodable {
        let unchanged,isolated,confirmed:Bool
        let aircraft,reopenedModel,finish:String?
        let position:[Double]?
        let yaw:Double?
        let weather:String?
        let shot:Int?
        let orbit:CameraInput.Saved?
        let conditions:FlightAlbum.Conditions?
    }
    do {
        let a=CommandLine.arguments
        guard a.count>=8,let id=UUID(uuidString:a[3]),let point=TerrainStart.parse(a[5]),let profile=FlightAirframe(rawValue:a[6])
        else {throw FlightAlbum.Issue.badFrame}
        let album=try FlightAlbum(directory:URL(fileURLWithPath:a[2],isDirectory:true))
        var selection=album,appearance:FlightAlbum.Appearance?,cancelled=false
        var options=ArraySlice(a.dropFirst(8))
        while let flag=options.popFirst() {
            switch flag {
            case "--cancelled": cancelled=true
            case "--active-model":
                guard let digest=options.popFirst() else {throw FlightAlbum.Issue.badFrame}
                appearance=FlightAlbum.Appearance(modelSHA256:digest)
            case "--gallery-snapshot":
                guard let dir=options.popFirst() else {throw FlightAlbum.Issue.badFrame}
                selection=try FlightAlbum(directory:URL(fileURLWithPath:dir,isDirectory:true))
            default:throw FlightAlbum.Issue.badFrame
            }
        }
        let photo=(try? selection.photo(id)).flatMap {try? album.confirm($0)}
        let terrain=try LocalSurfaceInput.open(URL(fileURLWithPath:a[4],isDirectory:true))
        let old=try await terrain.initial(point).surface
        let hangar=try LocalHangar(root:URL(fileURLWithPath:a[7],isDirectory:true))
        let candidate:LocalAlbumRevisit.Candidate?
        if let photo {
            let job=Task {
                if cancelled {withUnsafeCurrentTask {$0?.cancel()}}
                let staged=try await LocalAlbumRevisit.stage(photo,current:profile,appearance:appearance,input:terrain,
                                                              hangar:hangar,finishes:HangarFinishes(),optics:true)
                _=try album.confirm(photo)
                return staged
            }
            candidate=try? await job.value
        } else {candidate=nil}
        let held=await terrain.stream.current,plan=candidate?.viewed
        let summary=AlbumProof(unchanged:held?.rgba==old.rgba && held?.mesh.origin==old.mesh.origin && held?.mesh.heights==old.mesh.heights,
                               isolated:candidate.map {$0.staged.stream !== terrain.stream} ?? true,confirmed:photo != nil,
                               aircraft:plan.map {HangarFinishes.id($0.aircraft)},
                               reopenedModel:candidate?.aircraft?.aircraft.sourceSHA256,finish:candidate?.aircraft?.choice.finish.livery,
                               position:plan.map {[$0.position.x,$0.position.y,$0.position.z]},
                               yaw:plan?.yaw,weather:plan?.weather.rawValue,shot:plan?.camera.rawValue,
                               orbit:plan?.orbit,conditions:plan?.conditions)
        FileHandle.standardOutput.write(try JSONEncoder().encode(summary));exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)
    }
}

if [7,8].contains(CommandLine.arguments.count) && CommandLine.arguments[1]=="--check-cross-aircraft-atlas" {
    struct Proof:Encodable {let unchanged,isolated:Bool;let target:String?;let frame:PreparedFlyby.Report?}
    do {
        let a=CommandLine.arguments,hangar=try LocalHangar(root:URL(fileURLWithPath:a[2],isDirectory:true))
        let terrain=try LocalSurfaceInput.open(URL(fileURLWithPath:a[3],isDirectory:true))
        guard let start=TerrainStart.parse(a[4]),let view=FlightPlaceCode.decodeFrame(a[5]),
              let from=FlightAirframe(rawValue:a[6]) else {throw LocalAtlas.Issue.invalid}
        let old=try await terrain.initial(start).surface
        let candidate:CrossAircraftAtlas.Candidate?
        if a.last=="--cancelled" {
            let work=Task {
                withUnsafeCurrentTask {$0?.cancel()}
                return try await CrossAircraftAtlas.stage(frame:view,from:from,hangar:hangar,finishes:HangarFinishes(),optics:true,surface:terrain)
            }
            candidate=try? await work.value
        } else {
            candidate=try? await CrossAircraftAtlas.stage(frame:view,from:from,hangar:hangar,finishes:HangarFinishes(),optics:true,surface:terrain)
        }
        let held=await terrain.stream.current
        let r=Proof(unchanged:old.mesh.origin==held?.mesh.origin && old.rgba==held?.rgba,
                    isolated:candidate.map {$0.move.staged.stream !== terrain.stream} ?? true,
                    target:candidate.map {HangarFinishes.id($0.aircraft.choice.aircraft)},
                    frame:candidate?.move.destination.report(view))
        FileHandle.standardOutput.write(try JSONEncoder().encode(r));exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)
    }
}

if CommandLine.arguments.count==6 && CommandLine.arguments[1]=="--check-hangar-switch" {
    do {
        let a=CommandLine.arguments
        guard let from=FlightAirframe(rawValue:a[3]),let to=FlightAirframe(rawValue:a[4]) else {throw LocalHangar.Issue.unavailable}
        let root=try LocalHangar(root:URL(fileURLWithPath:a[2],isDirectory:true))
        let proof=try HangarSwitchAudit.run(root,from:from,to:to,id:a[5],optics:true)
        FileHandle.standardOutput.write(try JSONEncoder().encode(proof));exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)
    }
}

if [4,5].contains(CommandLine.arguments.count) && CommandLine.arguments[1]=="--inspect-aircraft-finish" {
    struct Report:Encodable {let finish:AircraftFinish;let accents:Int?;let colors:[[Float]]?}
    do {
        let a=CommandLine.arguments
        guard let profile=FlightAirframe(rawValue:a[2]) else {throw AircraftFinish.Issue.input}
        let finish=try AircraftFinish.read(URL(fileURLWithPath:a[3]),aircraft:profile)
        let model=a.count==5 ? try AirframeMesh.read(file:URL(fileURLWithPath:a[4]),finish:finish) : nil
        let colors=model?.surfaces.map { s -> [Float] in
            guard let model,model.vertices.indices.contains(s.start) else {return []}
            let color=model.vertices[s.start].color
            return [color.x,color.y,color.z,color.w]
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(Report(finish:finish,accents:model?.appliedFinishAccents,colors:colors)))
        print("");exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)
    }
}

if ["--landmark-flyby-plan","--landmark-flyby-check"].contains(CommandLine.arguments.dropFirst().first ?? "") {
    do {
        let a=CommandLine.arguments,checking=a[1]=="--landmark-flyby-check"
        guard a.count==(checking ? 6 : 5),let aircraft=FlightAirframe(rawValue:a[4]) else {throw LocalAtlas.Issue.invalid}
        let atlas=try LocalAtlas(file:URL(fileURLWithPath:a[2]))
        let flyby=try LocalLandmarkFlyby(a[3],atlas:atlas,aircraft:aircraft)
        let report:LocalLandmarkFlyby.Report
        if checking {
            let input=try LocalSurfaceInput.open(URL(fileURLWithPath:a[5],isDirectory:true))
            let result=try await input.initial(SIMD2(flyby.frame.lat,flyby.frame.lon))
            report=flyby.report(try flyby.prepare(anchor:input.anchor,mesh:result.surface.mesh),coverage:"paired-local")
        } else {report=flyby.report()}
        FileHandle.standardOutput.write(try JSONEncoder().encode(report));print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-launch-quality" {
    do {
        guard CommandLine.arguments.count==2 else {throw FlightHandling.Issue.invalid}
        FileHandle.standardOutput.write(try FlightHandlingLaunchCheck.quality());exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-handling-launch" {
    do {
        guard CommandLine.arguments.count==2 else {throw FlightHandling.Issue.invalid}
        FileHandle.standardOutput.write(try FlightHandlingLaunchCheck.run());exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if [3,5,6].contains(CommandLine.arguments.count) && CommandLine.arguments[1]=="--handling-local" {
    do {
        let a=CommandLine.arguments,url=URL(fileURLWithPath:a[2])
        var handling=try FlightHandling.load(url)
        if a.count>=5 {
            guard let mode=FlightHandling.Response(rawValue:a[3]),["true","false"].contains(a[4])
            else {throw FlightHandling.Issue.invalid}
            handling.turnResponse=mode;handling.autoLevel=a[4]=="true"
            if a.count==6 {
                switch a[5] {
                case "true":handling.reduceFlashes=true
                case "false":handling.reduceFlashes=false
                case "auto":handling.reduceFlashes=nil
                default:throw FlightHandling.Issue.invalid
                }
            }
            try handling.save(url)
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(handling));print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if [3,4].contains(CommandLine.arguments.count) && CommandLine.arguments[1]=="--flight-language" {
    do {
        let a=CommandLine.arguments,file=URL(fileURLWithPath:a[2])
        var prefs=try FlightHandling.load(file)
        if a.count==4 {
            guard a[3]=="auto" || FlightLanguage.tags.contains(a[3]) else {throw FlightHandling.Issue.invalid}
            prefs.language=a[3]=="auto" ? nil : a[3]
            try prefs.save(file)
        }
        print(prefs.language ?? "auto");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--flight-render-quality" {
    do {
        let a=CommandLine.arguments
        guard [3,4].contains(a.count) else {throw FlightHandling.Issue.invalid}
        let file=URL(fileURLWithPath:a[2])
        var prefs=try FlightHandling.load(file)
        if a.count==4 {
            guard a[3]=="default" || FlightQuality.Preference(rawValue:a[3]) != nil else {throw FlightHandling.Issue.invalid}
            prefs.quality=FlightQuality.Preference(rawValue:a[3]);try prefs.save(file)
        }
        print(prefs.quality?.rawValue ?? "default");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--inspect-livery-draft" {
    do {
        let a=CommandLine.arguments
        guard a.count==5,let aircraft=FlightAirframe(rawValue:a[2]) else {throw AircraftFinish.Issue.input}
        var draft=try JSONDecoder().decode(AircraftFinish.Draft.self,from:HangarFinishes.read(URL(fileURLWithPath:a[3]),cap:16384))
        switch a[4] {
        case "keep":break
        case "hide":draft.hide()
        case "tailfin":draft.preset(creator:false)
        case "creator":draft.preset(creator:true)
        case "factory":draft = .init(.factory(aircraft))
        default:throw AircraftFinish.Issue.input
        }
        let e=JSONEncoder()
        if draft.invalid.isEmpty {FileHandle.standardOutput.write(try e.encode(draft.finish(aircraft)))}
        else {FileHandle.standardOutput.write(try e.encode(draft.invalid.map {["airline","github","x"][$0.rawValue]}))}
        print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if [5,6].contains(CommandLine.arguments.count) && CommandLine.arguments[1]=="--atlas-flyby-input" {
    do {
        let args=CommandLine.arguments,atlas=try LocalAtlas(file:URL(fileURLWithPath:args[2]))
        guard let profile=FlightAirframe(rawValue:args[3]) else {throw LocalAtlas.Issue.invalid}
        if args.count==6,args[5]=="classify" {
            FileHandle.standardOutput.write(try JSONEncoder().encode(AtlasFlyby.sharedInput(args[4])));exit(0)
        }
        let preview=try AtlasFlyby.preview(args[4],atlas:atlas,profile:profile,allowAircraftChange:args.count==6 && args[5]=="launch")
        FileHandle.standardOutput.write(try JSONEncoder().encode(preview));exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)
    }
}

if CommandLine.arguments.count>2 && CommandLine.arguments[1]=="--atlas-coordinate-preview" {
    struct CoordinateRow:Encodable {let fix:AtlasCoordinate?;let destination:LocalAtlas.Destination?}
    let rows=CommandLine.arguments.dropFirst(2).map { input in
        let fix=AtlasCoordinate.parse(input)
        return CoordinateRow(fix:fix,destination:fix?.destination())
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}
if CommandLine.arguments.count==6,CommandLine.arguments[1]=="--check-live-finish" {
    do {
        let a=CommandLine.arguments
        let hangar=try LocalHangar(root:URL(fileURLWithPath:a[2],isDirectory:true))
        guard let craft=FlightAirframe(rawValue:a[3]) else {throw LocalHangar.Issue.unavailable}
        let current=try hangar.board(profile:craft,id:a[4],optics:true)
        let next=try hangar.board(profile:craft,id:a[5],optics:true)
        try AirframeLiveFinish.verify(aircraft:current.aircraft,variant:next.aircraft)
        FileHandle.standardOutput.write(try JSONEncoder().encode(next.choice));exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-cirrus-flight-atlas" {
    struct Slot:Encodable {
        let surface,start,count:Int
        let part:CirrusFlightAtlas.Part
        let color,normal,arm,ao:CirrusFlightAtlas.Role?
        let sampler:[Int]
        let factors:[Float]?
    }
    struct Report:Encodable {
        let modelSHA256:String
        let materials:[Slot]
        let vertices:Int
        let originalGeometry:Bool
        let rendered=false
    }
    do {
        let a=CommandLine.arguments
        guard a.count==4 else {throw AirframeMesh.Issue.format}
        let atlas=try CirrusFlightAtlas(directory:URL(fileURLWithPath:a[3],isDirectory:true))
        let bytes=try HangarFinishes.read(URL(fileURLWithPath:a[2]),cap:32*1024*1024)
        let model=try atlas.prepare(bytes),stock=try AirframeMesh(data:bytes,optics:true)
        let same=model.vertices.count==stock.vertices.count && model.surfaces.count==stock.surfaces.count &&
            zip(model.vertices,stock.vertices).allSatisfy {a,b in a.position==b.position && a.normal==b.normal} &&
            zip(model.surfaces,stock.surfaces).allSatisfy {a,b in a.start==b.start && a.count==b.count &&
                a.optics.prop==b.optics.prop && a.optics.canopy==b.optics.canopy &&
                a.optics.pfd==b.optics.pfd && a.optics.mfd==b.optics.mfd}
        guard same else {throw AirframeMesh.Issue.geometry}
        func role(_ index:Int?)->CirrusFlightAtlas.Role? {index.flatMap {model.paints[$0].authored}}
        let rows=model.cirrusAtlasSurfaces.keys.sorted().map { i in
            let s=model.surfaces[i],maps=s.maps,sm=model.paints[s.paint!].sampler
            return Slot(surface:i,start:s.start,count:s.count,part:model.cirrusAtlasSurfaces[i]!,
                color:role(s.paint),normal:role(maps?.normal),arm:role(maps?.arm),ao:role(maps?.ao),
                sampler:[sm.mag,sm.min,sm.wrapS,sm.wrapT],
                factors:maps.map {[$0.scale,$0.strength,$0.roughness,$0.metalness]})
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(Report(modelSHA256:model.sourceSHA256,materials:rows,vertices:model.vertices.count,originalGeometry:same)))
        print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-hangar-cirrus-draft" {
    struct CirrusDraft: Encodable {
        let modelSHA256,atlasSHA256: String
        let fuselageSurfaces,wheelUVs:Int
        let decalOccurrences:[Int]
        let rendered=false,saved=false
    }
    do {
        let a=CommandLine.arguments
        guard a.count==4 else {throw LocalHangar.Issue.unavailable}
        let root=URL(fileURLWithPath:a[2],isDirectory:true)
        let bytes=try HangarFinishes.read(URL(fileURLWithPath:a[3]),cap:16_384)
        let finish=try JSONDecoder().decode(AircraftFinish.Draft.self,from:bytes).finish(.light)
        let input=try LocalHangar(root:root).inspectCirrusDraft(finish,art:LocalSponsorArt(root.appendingPathComponent("sr22t",isDirectory:true)))
        guard let draft=input.model.cirrusInspection else {throw LocalHangar.Issue.integrity}
        _=try HangarDrawPlan(model:input.model,profile:.light)
        let report=CirrusDraft(modelSHA256:input.model.sourceSHA256,atlasSHA256:LocalDigest.sha256(input.base.bytes),
            fuselageSurfaces:draft.paintSurfaces.count,wheelUVs:draft.rewrittenOccurrences,
            decalOccurrences:draft.decals.map{$0.vertices.count})
        FileHandle.standardOutput.write(try JSONEncoder().encode(report))
        print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-hangar-airliner-draft" {
    struct DraftInspection: Encodable {
        let aircraft,sourceSHA256,livery:String
        let vertices:Int
        let slots:AirlinerPaintAdmission.Slots
        let rendered=false
        let saved=false
    }
    do {
        let a=CommandLine.arguments
        guard a.count==4 else {throw LocalHangar.Issue.unavailable}
        let root=URL(fileURLWithPath:a[2],isDirectory:true),hangar=try LocalHangar(root:root)
        let bytes=try HangarFinishes.read(URL(fileURLWithPath:a[3]),cap:16_384)
        let finish=try JSONDecoder().decode(AircraftFinish.Draft.self,from:bytes).finish(.heavy)
        let art=LocalSponsorArt(root.appendingPathComponent("a350-1000",isDirectory:true))
        let result=try hangar.inspectAirlinerDraft(finish,art:art)
        let plan=try HangarDrawPlan(model:result.model,profile:.heavy)
        let count=plan.exterior.surfaces.reduce(0) {$0+result.model.surfaces[$1].count}
        let receipt=DraftInspection(aircraft:"a350-1000",sourceSHA256:result.model.sourceSHA256,livery:finish.livery,
                                    vertices:count,slots:result.slots)
        FileHandle.standardOutput.write(try JSONEncoder().encode(receipt))
        print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if ["--hangar-inventory","--hangar-board"].contains(CommandLine.arguments.dropFirst().first ?? "") {
    do {
        let a=CommandLine.arguments,boarding=a[1]=="--hangar-board"
        guard (boarding ? [5,6] : [3,4]).contains(a.count) else {throw LocalHangar.Issue.unavailable}
        let hangar=try LocalHangar(root:URL(fileURLWithPath:a[2],isDirectory:true))
        let stateURL=a.count==(boarding ? 6 : 4) ? URL(fileURLWithPath:a.last!) : nil
        var state=try stateURL.map(HangarFinishes.load) ?? HangarFinishes()
        if boarding {
            guard let model=FlightAirframe(rawValue:a[3]) else {throw LocalHangar.Issue.unavailable}
            let board=try hangar.board(profile:model,id:a[4])
            if let stateURL {try state.saveFinish(board.choice.finish,for:model);try state.save(stateURL)}
            FileHandle.standardOutput.write(try JSONEncoder().encode(board.choice))
        } else {
            FileHandle.standardOutput.write(try JSONEncoder().encode(hangar.inventory(state)))
        }
        print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if [3,5].contains(CommandLine.arguments.count),CommandLine.arguments[1]=="--inspect-ocean-surface" {
    do {
        struct Result:Encodable {let water,land,inland,covered:Int;let distantOcean:Bool;let classifiedOceanSegments:Int?;let seaMinimum,seaMaximum,tropical:Double}
        let input=try LocalSurfaceInput.open(URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true))
        let pair=try await input.initial(nil).surface
        let args=CommandLine.arguments
        let latitude=input.anchor.coordinates(at:input.anchor.center)?.x ?? 45
        let tropical:Double
        if args.count==5 {
            guard args[3]=="--ocean-tropical",let t=Double(args[4]),t.isFinite,(0...1).contains(t)
            else {throw SurfaceStream.Issue.invalid}
            tropical=t
        } else {tropical=OceanReef.tropical(latitude:latitude)}
        let heights=pair.mesh.heights
        let pixels=pair.rgba
        func linear(_ k:UInt8)->Double {
            let x=Double(k)/255
            return x<=0.04045 ? x/12.92 : pow((x+0.055)/1.055,2.4)
        }
        var water=0,lake=0,seaMinimum=1.0,seaMaximum=0.0
        for (i,h) in heights.enumerated() {
            let c=SIMD3(linear(pixels[i*4]),linear(pixels[i*4+1]),linear(pixels[i*4+2]))
            let width=pair.mesh.count,spacing=pair.mesh.spacing
            let x=i%width,y=i/width
            let loX=(x==0 ? i : i-1),hiX=(x==width-1 ? i : i+1)
            let loY=(y==0 ? i : i-width),hiY=(y==width-1 ? i : i+width)
            let dx=Double(heights[hiX]-heights[loX])/(spacing*Double(hiX-loX))
            let dz=Double(heights[hiY]-heights[loY])/(spacing*Double((hiY-loY)/width))
            let slope=1/sqrt(1+dx*dx+dz*dz)
            let coast=OceanSurface.classify(height:Double(h),land:OceanSurface.smooth(-1,1,Double(h)),
                photo:c,reference:c,imagery:1,tropical:tropical)
            let luma=c.x*0.2126+c.y*0.7152+c.z*0.0722,maxC=max(c.x,c.y,c.z)
            let chroma=(maxC-min(c.x,c.y,c.z))/max(maxC,0.005)
            let snow=OceanSurface.smooth(0.24,0.52,luma)*(1-OceanSurface.smooth(0.14,0.36,chroma))
                * OceanSurface.smooth(820,1520,Double(h))
            let wet=OceanSurface.partition(sea:coast.x,evidence:coast.y,height:Double(h),slopeUp:slope,photo:c,snow:snow,
                mid:1,tropical:tropical,surveyed:0,trust:0,bridge:0)
            let classified=input.hasWaterCoverage ? 1-Double(pixels[i*4+3])/255 : 0
            let sea=max(wet.x,classified*(1-OceanSurface.smooth(9,38,Double(h))))
            if wet.y>=0.5 {lake+=1}
            seaMinimum=min(seaMinimum,sea);seaMaximum=max(seaMaximum,sea)
            if OceanSurface.visible(mask:sea,land:false,ocean:true) {water+=1}
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(Result(water:water,land:heights.count-water,inland:lake,
            covered:heights.count,distantOcean:OceanHorizon.admits(pair.mesh),
            classifiedOceanSegments:input.hasWaterCoverage ? OceanHorizon.classifiedSegments(pair.mesh,rgba:pixels).count:nil,seaMinimum:seaMinimum,seaMaximum:seaMaximum,tropical:tropical)))
        print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if [3,4].contains(CommandLine.arguments.count),CommandLine.arguments[1]=="--inspect-harbor" {
    do {
        let a=CommandLine.arguments
        let anchor=a.count==4 ? try LocalSurfaceInput.open(URL(fileURLWithPath:a[3],isDirectory:true)).anchor : nil
        let harbor=try LocalHarbor.read(URL(fileURLWithPath:a[2]),anchor:anchor)
        FileHandle.standardOutput.write(try JSONEncoder().encode(harbor.summary));print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if ["--tile-cache-usage","--tile-cache-clear"].contains(CommandLine.arguments.dropFirst().first ?? "") {
    do {
        let a=CommandLine.arguments,clearing=a[1]=="--tile-cache-clear"
        guard a.count==(clearing ? 5 : 4),!clearing || a[4]=="--confirm" else {throw LocalTileDiskCache.Issue.path}
        do {
            let parent=URL(fileURLWithPath:a[3],isDirectory:true)
            let cache=a[2]=="--mapzen" ? try TerrainStreamInput.mapzenCache(parent:parent) :
                try LocalSurfaceInput.existingCache(URL(fileURLWithPath:a[2],isDirectory:true),parent:parent)
            if clearing {guard await cache.clear() else {throw LocalTileDiskCache.Issue.path}}
            guard let usage=await cache.usage() else {throw LocalTileDiskCache.Issue.path}
            FileHandle.standardOutput.write(try JSONEncoder().encode(usage))
        } catch LocalTileDiskCache.Issue.notInitialized {print("{\"count\":0,\"bytes\":0}");exit(0)}
        print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.count==5 && CommandLine.arguments[1]=="--album-export-original" {
    do {
        let a=CommandLine.arguments
        let folder=URL(fileURLWithPath:a[2],isDirectory:true).standardizedFileURL
        guard folder.resolvingSymlinksInPath().path==folder.path,
              (try folder.resourceValues(forKeys:[.isDirectoryKey])).isDirectory==true,let id=UUID(uuidString:a[3]) else {throw PhotoCollage.Issue.input}
        let bytes=try FlightAlbum(directory:folder).image(id)
        try PhotoCollage.atomicExport(bytes,to:URL(fileURLWithPath:a[4]),extensions:["png"])
        print(a[4]);exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if ["--album-collage-layout","--album-collage"].contains(CommandLine.arguments.dropFirst().first ?? "") {
    do {
        let a=CommandLine.arguments,layout=a[1]=="--album-collage-layout"
        guard a.count==(layout ? 8 : 9),let resolution=Int(a[3]) else {throw PhotoCollage.Issue.input}
        let folder=URL(fileURLWithPath:a[2],isDirectory:true).standardizedFileURL
        guard folder.resolvingSymlinksInPath().path==folder.path,
              (try folder.resourceValues(forKeys:[.isDirectoryKey])).isDirectory==true else {throw PhotoCollage.Issue.input}
        let album=try FlightAlbum(directory:folder)
        let ids=try a[(layout ? 4 : 5)...].map { value in
            guard let id=UUID(uuidString:value) else {throw PhotoCollage.Issue.input};return id
        }
        let sizes=try ids.map { id in
            let item=try album.photo(id)
            return SIMD2(item.width,item.height)
        }
        let plan=try PhotoCollage(ids:ids,sizes:sizes,resolution:resolution)
        if layout {
            struct Report:Encodable {let width,height:Int;let tiles:[PhotoCollage.Tile]}
            FileHandle.standardOutput.write(try JSONEncoder().encode(Report(width:plan.width,height:plan.height,tiles:plan.tiles)))
            print("");exit(0)
        }
        #if os(macOS)
        try PhotoCollageMetal.export(plan,album:album,to:URL(fileURLWithPath:a[4]))
        print(a[4]);exit(0)
        #else
        FileHandle.standardError.write(Data("Native JPEG collage encoding requires macOS ImageIO.\n".utf8));exit(1)
        #endif
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--course-replay" {
    struct Replay:Decodable {
        struct Sample:Decodable {let dt:Double;let position:TimedCourse.Position}
        let course:TimedCourse.Configuration
        let start:TimedCourse.Position
        let samples:[Sample]
    }
    do {
        let url=URL(fileURLWithPath:CommandLine.arguments[2])
        let info=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,(1...524288).contains(info.fileSize ?? 0) else {throw TimedCourse.Issue.invalid}
        let reader=try FileHandle(forReadingFrom:url)
        defer {try? reader.close()}
        let data=try reader.read(upToCount:524289) ?? Data()
        guard data.count<=524288 else {throw TimedCourse.Issue.invalid}
        let input=try JSONDecoder().decode(Replay.self,from:data)
        guard input.samples.count<=4096 else {throw TimedCourse.Issue.invalid}
        var course=try TimedCourse(configuration:input.course,start:input.start)
        var report=[course.status]
        for sample in input.samples {
            try course.step(seconds:sample.dt,position:sample.position)
            report.append(course.status)
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(report));print("");exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)
    }
}

if CommandLine.arguments.count==4 && CommandLine.arguments[1]=="--showcase-plan" {
    struct Report:Encodable {let initialShot,fps:Int;let duration:Double;let frames:[ShowcasePlan.Frame]}
    do {
        let url=URL(fileURLWithPath:CommandLine.arguments[2])
        guard let fps=Double(CommandLine.arguments[3]) else {throw ShowcasePlan.Issue.plan}
        let plan=try ShowcasePlan.read(url,fps:fps)
        guard plan.total<=7200 else {throw ShowcasePlan.Issue.plan}
        let report=Report(initialShot:plan.initialShot,fps:plan.fps,duration:plan.duration,frames:try (0..<plan.total).map(plan.frame))
        FileHandle.standardOutput.write(try JSONEncoder().encode(report));print("");exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)
    }
}

if CommandLine.arguments == [CommandLine.arguments[0],"--check-mapped-night"] {
    struct Row:Encodable {let inputs:MappedNightEmission.Inputs;let values:[Double]}
    var rows=[Row]()
    for sun in [-0.3,-0.125,-0.04,0.024,0.025,0.085] {for w in [0.0,0.18,0.72,1.0] {
        for i in 0..<36 {
            func v(_ k:Int)->Double {Double((i*k+7)%37)/36}
            let input=MappedNightEmission.Inputs([v(11)*0.31,v(21)*0.078,v(23)*w,v(29)*w,w,
                     v(9)*0.51,v(13),v(15)*0.18,0.67+v(17)*0.33,sun,v(19),v(22),v(25),v(33)])
            let color=MappedNightEmission.evaluate(input)
            rows.append(.init(inputs:input,values:[color.x,color.y,color.z]))
        }
    }}
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}
if CommandLine.arguments.count==6,CommandLine.arguments[1]=="--bake-surface-mask" {
    do {
        let a=CommandLine.arguments
        guard let meters=Double(a[4]) else {throw VectorSurfaceTile.Issue.invalid}
        let input=try HangarFinishes.read(URL(fileURLWithPath:a[2]).standardizedFileURL,cap:VectorSurfaceTile.limit-1)
        let mask=try SurfaceMaskRaster.bake(input,key:a[3],meters:meters)
        try mask.rgba.write(to:URL(fileURLWithPath:a[5]),options:.withoutOverwriting)
        print(mask.transportation);exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}
if CommandLine.arguments.count==7,CommandLine.arguments[1]=="--plan-surface-stroke" {
    let a=CommandLine.arguments
    guard let w=Double(a[2]),let p=Double(a[3]),let meters=Double(a[6]),meters>0 else {exit(2)}
    let stroke=SurfaceMaskRaster.road(width:w,power:p,bridge:a[4]=="1",oneWay:a[5]=="1",meters:meters)
    FileHandle.standardOutput.write(try JSONEncoder().encode(stroke));exit(0)
}
if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--check-harbor-wet-mask" {
    do {
        let raw=try HangarFinishes.read(URL(fileURLWithPath:CommandLine.arguments[2]),cap:SurfaceMaskRaster.bytes)
        guard let wet=SurfaceMaskRaster.originalHarborWetTile(raw) else {exit(2)}
        FileHandle.standardOutput.write(try JSONEncoder().encode(wet));exit(0)
    } catch {exit(2)}
}

if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--check-city-packed-ground" {
    struct Plan:Decodable {let windows:[[Double]],points:[[Float]]}
    do {
        let file=FileHandle.standardInput
        var bytes=Data()
        while let chunk=try file.read(upToCount:8192),!chunk.isEmpty {
            guard bytes.count+chunk.count<=262144 else {exit(2)}
            bytes.append(chunk)
        }
        let p=try JSONDecoder().decode(Plan.self,from:bytes)
        guard p.windows.count==3,p.windows.allSatisfy({$0.count==3}),!p.points.isEmpty,p.points.count<=4096,
              p.points.allSatisfy({$0.count==2}) else {exit(2)}
        let dir=URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true)
        let tiers=try p.windows.enumerated().map {t,w in
            try TerrainPackedDEM.CityGroundTier(file:dir.appendingPathComponent("\(t).f32"),tier:t,
                window:CaptureTerrainPlan.Window(center:SIMD2(w[0]+w[2]/2,w[1]+w[2]/2),span:w[2]))
        }
        let output=p.points.map {TerrainPackedDEM.cityGround(at:SIMD2($0[0],$0[1]),tiers:tiers)}
        FileHandle.standardOutput.write(try JSONEncoder().encode(output));exit(0)
    } catch {exit(2)}
}

if CommandLine.arguments.dropFirst()==["--check-city-building-height"] {
    struct Row:Decodable {let height,radius,style:Float;let center,focus:[Float]}
    do {
        let file=FileHandle.standardInput
        var bytes=Data()
        while let chunk=try file.read(upToCount:8192),!chunk.isEmpty {
            guard bytes.count+chunk.count<=262144 else {exit(2)}
            bytes.append(chunk)
        }
        let rows=try JSONDecoder().decode([Row].self,from:bytes)
        guard !rows.isEmpty,rows.count<=2048 else {exit(2)}
        let result=try rows.map {row->Float in
            guard row.center.count==2,row.focus.count==2,
                  let scale=VectorBuildingMesh.originalHeightScale(height:row.height,center:SIMD2(row.center[0],row.center[1]),
                      focus:SIMD2(row.focus[0],row.focus[1]),radius:row.radius,style:row.style)
            else {throw ShowcaseRendering.Issue.mappedCityShrink}
            return scale
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(result));exit(0)
    } catch {exit(2)}
}

if CommandLine.arguments.dropFirst()==["--check-live-city-shadow-cadence"] {
    struct Row:Decodable {
        let geometry:UInt64?;let first,count:Int;let t:Double;let sun:[Double];let complete,reset:Int?;let success:Bool?
    }
    struct Result:Encodable {let action:String;let source:Int?;let accepted:Bool}
    do {
        var bytes=Data()
        while let chunk=try FileHandle.standardInput.read(upToCount:8192),!chunk.isEmpty {
            guard bytes.count+chunk.count<=262144 else {exit(2)}
            bytes.append(chunk)
        }
        let rows=try JSONDecoder().decode([Row].self,from:bytes)
        guard !rows.isEmpty,rows.count<=2048 else {exit(2)}
        var history=LiveCityAtlasCadence(),tickets=[Int:LiveCityAtlasCadence.Ticket]()
        let output=try rows.enumerated().map { i,row->Result in
            var accepted=false
            if let from=row.complete {
                guard let ticket=tickets[from],let success=row.success else {throw VectorSurfaceTile.Issue.invalid}
                accepted=history.finish(ticket,success:success)
            } else if row.success != nil {throw VectorSurfaceTile.Issue.invalid}
            guard row.sun.count==3,row.first>=0,row.count>=0,row.first<=240_000,row.count<=240_000-row.first
            else {throw VectorSurfaceTile.Issue.invalid}
            let key=row.geometry.map {LiveCityAtlasCadence.Geometry(buffer:$0,reset:row.reset ?? 0,draw:row.first..<(row.first+row.count))}
            guard let action=history.action(geometry:key,elapsed:row.t,sun:SIMD3(row.sun[0],row.sun[1],row.sun[2]))
            else {throw VectorSurfaceTile.Issue.invalid}
            switch action {
            case .dormant:return Result(action:"dormant",source:nil,accepted:accepted)
            case .reuse(let ticket):return Result(action:"reuse",source:tickets.first{$0.value==ticket}?.key,accepted:accepted)
            case .draw(let ticket):tickets[i]=ticket;return Result(action:"draw",source:i,accepted:accepted)
            }
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(output));exit(0)
    } catch {exit(2)}
}
if CommandLine.arguments.dropFirst()==["--check-city-shadow-cadence"] {
    struct Row:Decodable {let cut:Int;let time:Double;let sun:[Double];let visible,caster,completed:Bool}
    struct Result:Encodable {let action:String;let active:Bool;var atlas:Int?=nil}
    do {
        let file=FileHandle.standardInput
        var bytes=Data()
        while let chunk=try file.read(upToCount:8192),!chunk.isEmpty {
            guard bytes.count+chunk.count<=262144 else {exit(2)}
            bytes.append(chunk)
        }
        let rows=try JSONDecoder().decode([Row].self,from:bytes)
        guard !rows.isEmpty,rows.count<=2048 else {exit(2)}
        var completed:(CityShadowCadence.Stamp,Int)?
        let output=try rows.enumerated().map { idx,row->Result in
            guard row.sun.count==3,
                  let step=CityShadowCadence.action(previous:completed?.0,cut:row.cut,elapsed:row.time,
                      sun:SIMD3(row.sun[0],row.sun[1],row.sun[2]),terrainVisible:row.visible,hasCaster:row.caster)
            else {throw ShowcaseRendering.Issue.mappedCityShadowCadence}
            switch step {
            case .dormant:return Result(action:"dormant",active:false)
            case .reuse:return Result(action:"reuse",active:true,atlas:completed?.1)
            case .draw(let stamp,let active):
                if row.completed {completed=(stamp,idx)}
                return Result(action:"draw",active:active,atlas:idx)
            }
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(output));exit(0)
    } catch {exit(2)}
}

if [10,11].contains(CommandLine.arguments.count),CommandLine.arguments[1]=="--plan-capture-ancillary" {
    do {
        let args=CommandLine.arguments,n=args[2..<10].compactMap(Double.init)
        guard n.count==8,let anchor=GeoAnchor(latitude:n[0],longitude:n[1]) else {throw ShowcasePlan.Issue.detail}
        let focus=SIMD2(n[2],n[3]),city=SIMD2(n[4],n[5])
        let a=try CaptureAncillaryPlan(anchor:anchor,focus:focus,cityFocus:city,altitude:n[6],sunY:n[7],transportation:[:])
        if args.count==11 {
            let prepared=try LocalCaptureAncillary.prepare(URL(fileURLWithPath:args[10],isDirectory:true),
                anchor:anchor,focus:focus,cityFocus:city,altitude:n[6],sunY:n[7],height:{_ in 0})
            FileHandle.standardOutput.write(try JSONEncoder().encode(prepared.counts+[prepared.city.count]))
        } else {
            struct Report:Encodable {let surface:[CaptureAncillaryPlan.Slot];let city:[CaptureAncillaryPlan.City];let night:[CaptureAncillaryPlan.Slot]}
            let urban=Dictionary(uniqueKeysWithValues:a.surface.map{($0.key,69)})
            let b=try CaptureAncillaryPlan(anchor:anchor,focus:focus,cityFocus:city,altitude:n[6],sunY:n[7],transportation:urban)
            FileHandle.standardOutput.write(try JSONEncoder().encode(Report(surface:b.surface,city:b.cities,night:b.night)))
        }
        exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--showcase-cloud-phase-plan" {
    do {
        let a=CommandLine.arguments
        guard a.count==5,let fps=Double(a[4]) else {throw ShowcasePlan.Issue.plan}
        let plan=try ShowcasePlan.read(URL(fileURLWithPath:a[2]),fps:fps)
        let atlas=try LocalAtlas(file:URL(fileURLWithPath:a[3]))
        let sequence=try ShowcaseDirector.compile(plan,sourceAtmosphere:true)
        struct Proof:Encodable {let rendered=false;let frames:[ShowcaseCloudPhase.Frame]}
        let frames=try DirectedShowcase.cloudPhase(plan:plan,catalog:atlas,sequence:sequence)
        FileHandle.standardOutput.write(try JSONEncoder().encode(Proof(frames:frames)))
        exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if ["--showcase-director-plan","--showcase-director-preflight"].contains(CommandLine.arguments.dropFirst().first ?? "") {
    do {
        let a=CommandLine.arguments,plansOnly=a[1]=="--showcase-director-plan"
        guard (plansOnly ? a.count==4 : a.count>=6),let fps=Double(a[plansOnly ? 3:4])
        else {throw ShowcasePlan.Issue.plan}
        let plan=try ShowcasePlan.read(URL(fileURLWithPath:a[2]),fps:fps)
        if plansOnly {
            let frames=try ShowcaseDirector.compile(plan).map(\.frame)
            FileHandle.standardOutput.write(try JSONEncoder().encode(frames))
        } else {
            let extras=Array(a.dropFirst(6)),archive=URL(fileURLWithPath:a[5],isDirectory:true)
            // The dry route admits only the covered scenic graph options,
            // using the same gating and values as the real export.
            let flags:Set<String>=["--director-cloud-phase","--director-camera-cloud","--video-raster",
                                   "--director-display","--director-bloom","--director-sky","--director-terrain-aerial",
                                   "--director-terrain-sun","--director-land-climate","--director-ground-light",
                                   "--director-cloud-shadow","--director-geometric-bump","--director-thermal-basin","--director-night-lights","--director-exterior-precipitation","--director-spectral-water","--director-city-aerial","--director-city-curvature","--director-city-shadow-focus","--director-city-shadow-cadence","--director-city-shrink","--director-city-ground","--director-city-priority","--director-city-roof-plant","--director-city-manhattan","--director-city-manhattan-material","--director-city-brooklyn","--director-city-bridges","--director-city-monuments","--director-city-authored-material","--director-city-irradiance","--director-city-roof-photo","--director-city-street-reflection","--director-harbor-wet-gate","--director-harbor-irradiance","--director-harbor-photo","--director-harbor-solar","--director-harbor-aerial","--director-harbor-cloud-shadow"]
            guard !a[5].isEmpty,extras.count.isMultiple(of:2),
                  stride(from:0,to:extras.count,by:2).allSatisfy({flags.contains(extras[$0])})
            else {throw ShowcasePlan.Issue.plan}
            let rendering=try ShowcaseRendering(options:([archive.path]+extras)[...],director:true)
            guard rendering.raster != .originalUltra || rendering.sourceDisplay || rendering.sourceSky ||
                    rendering.sourceAerial || rendering.sourceTerrainSun || rendering.sourceLandClimate ||
                    rendering.sourceGroundLight || rendering.sourceCloudShadow || rendering.sourceGeometricBump || rendering.sourceThermalBasin || rendering.sourceNightLights || rendering.sourceExteriorPrecipitation || rendering.sourceSpectralWater || rendering.sourceCityAerial || rendering.sourceCityCurvature || rendering.sourceCityShadowFocus || rendering.sourceCityShadowCadence || rendering.sourceCityShrink || rendering.sourceCityGround || rendering.sourceCityPriority || rendering.sourceCityRoofPlant || rendering.sourceCityManhattan || rendering.sourceCityManhattanMaterial || rendering.sourceCityBrooklyn || rendering.sourceCityBridges || rendering.sourceCityMonuments || rendering.sourceCityAuthoredMaterial || rendering.sourceCityIrradiance || rendering.sourceCityRoofPhoto || rendering.sourceCityStreet || rendering.sourceHarborWetGate || rendering.sourceHarborIrradiance || rendering.sourceHarborPhotography || rendering.sourceHarborSolar || rendering.sourceHarborAerial || rendering.sourceHarborCloud
            else {throw ShowcaseRendering.Issue.options}
            let atlas=try LocalAtlas(file:URL(fileURLWithPath:a[3]))
            let take=try await DirectedShowcase.prepare(plan:plan,catalog:atlas,archives:archive,sourcePhase:rendering.sourcePhase,sourceNightLights:rendering.sourceNightLights,sourceCityShadowFocus:rendering.sourceCityShadowFocus,sourceCityShrink:rendering.sourceCityShrink,sourceCityGround:rendering.sourceCityGround,sourceHarborWetGate:rendering.sourceHarborWetGate,sourceCityPriority:rendering.sourceCityPriority,sourceCityRoofPlant:rendering.sourceCityRoofPlant,sourceCityManhattan:rendering.sourceCityManhattan,sourceCityManhattanMaterial:rendering.sourceCityManhattanMaterial,sourceCityBrooklyn:rendering.sourceCityBrooklyn,sourceCityBridges:rendering.sourceCityBridges,sourceCityMonuments:rendering.sourceCityMonuments,sourceCityAuthoredMaterial:rendering.sourceCityAuthoredMaterial)
            var report=take.report
            if rendering.sourceCamera {try take.validateCameraStartup();report.cameraStartupAdmitted=true}
            if rendering.sourceExteriorPrecipitation {report.plannedExteriorPrecipitation=true}
            if rendering.sourceSpectralWater {try take.validateSpectralWater();report.plannedPackedSpectralWater=true}
            if rendering.sourceCityAerial {report.plannedCityAerialVertices=try take.cityAerialVertices()}
            if rendering.sourceCityCurvature {report.plannedCityCurvatureVertices=try take.cityCurvatureVertices()}
            if rendering.sourceCityShadowFocus {report.plannedCityShadowFocus=try take.cityShadowFocus().mapValues {[$0.x,$0.y,$0.z]}}
            if rendering.sourceCityShadowCadence {try take.validateCityShadowCadence();report.plannedCityShadowCadence=true}
            if rendering.sourceCityShrink {report.plannedShrunkCityVertices=try take.cityShrink();report.plannedCityRestY=try take.cityRestY()}
            if rendering.sourceCityGround {report.plannedPackedCityGround=try take.cityGrounding()}
            if rendering.sourceCityPriority {report.plannedCityPriority=try take.cityPriority()}
            if rendering.sourceCityRoofPlant {report.plannedCityRoofPlant=try take.cityRoofPlant()}
            if rendering.sourceCityManhattan {report.plannedCityManhattan=try take.cityManhattan()}
            if rendering.sourceCityManhattanMaterial {report.plannedCityManhattanMaterials=try take.cityManhattanMaterials()}
            if rendering.sourceCityBrooklyn {report.plannedCoveredBrooklyn=try take.cityBrooklyn()}
            if rendering.sourceCityBridges {report.plannedCoveredBridges=try take.cityBridges()}
            if rendering.sourceCityMonuments {report.plannedCoveredMonuments=try take.cityMonuments()}
            if rendering.sourceCityAuthoredMaterial {report.plannedCoveredAuthoredMaterials=try take.cityAuthoredMaterials()}
            if rendering.sourceCityIrradiance {report.plannedCityIrradianceVertices=try take.cityIrradianceVertices()}
            if rendering.sourceCityRoofPhoto {report.plannedCityRoofVertices=try take.cityRoofVertices()}
            if rendering.sourceCityStreet {report.plannedCityStreetVertices=try take.cityStreetVertices()}
            if rendering.sourceHarborWetGate {report.plannedHarborWetTiles=try take.harborWetTiles()}
            if rendering.sourceHarborIrradiance {report.plannedHarborIrradianceVertices=try take.harborIrradianceVertices()}
            if rendering.sourceHarborPhotography {report.plannedHarborPhotoVertices=try take.harborPhotoVertices()}
            if rendering.sourceHarborSolar {report.plannedHarborSolarVertices=try take.harborSolarVertices()}
            if rendering.sourceHarborAerial {report.plannedHarborAerialVertices=try take.harborAerialVertices()}
            if rendering.sourceHarborCloud {report.plannedHarborCloudVertices=try take.harborCloudVertices()}
            if rendering.sourceDisplay {report.plannedDisplayTransform = .originalBrowser}
            if rendering.sourceBloom {report.plannedSourceBloom=true}
            if rendering.sourceSky {report.plannedSourceSky=true}
            if rendering.sourceAerial {report.plannedTerrainAerial=true}
            if rendering.sourceTerrainSun {report.plannedPackedTerrainSun=true}
            if rendering.sourceLandClimate {report.plannedGeographicLandClimate=true}
            if rendering.sourceGroundLight {report.plannedGroundIlluminant=true}
            if rendering.sourceGeometricBump {
                try take.validatePackedGeometricBump();report.plannedPackedGeometricBump=true
            }
            if let cloudShadow=rendering.cloudShadow {
                try take.validateCloudShadow(cloudShadow)
                if cloudShadow == .daylight {report.plannedDaylightCloudShadow=true}
                else {
                    report.plannedLunarCloudKey=true
                    if !take.ancillary.isEmpty {report.plannedMappedLunarReflection=true}
                }
            }
            if rendering.sourceThermalBasin {report.plannedThermalBasinCuts=try take.packedThermalBasin().keys.sorted()}
            FileHandle.standardOutput.write(try JSONEncoder().encode(report))
        }
        exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.count==11,CommandLine.arguments[1]=="--plan-capture-archive" {
    struct Plan:Encodable {let elevation,imagery:[[Int]];let files:[String];let centers:[[Double]]}
    let a=CommandLine.arguments.dropFirst(2).compactMap(Double.init)
    guard a.count==9,let anchor=GeoAnchor(latitude:a[0],longitude:a[1]) else {exit(2)}
    let plan=try CaptureTerrainPlan(anchor:anchor,span:a[2],far:SIMD2(a[3],a[4]),mid:SIMD2(a[5],a[6]),target:SIMD2(a[7],a[8]))
    var files=[String]()
    for i in plan.windows.indices {
        let key=try RollingAtlasSource.Key(captureTier:i,window:plan.windows[i],level:plan.levels[i])
        files += [key.filename,key.demFilename]
    }
    let address:(TerrainStream.Address)->[Int] = {[$0.zoom,$0.x,$0.y]}
    FileHandle.standardOutput.write(try JSONEncoder().encode(Plan(elevation:plan.dem.map(address),imagery:plan.imagery.map(address),
                                                                  files:files,centers:plan.windows.map {[$0.center.x,$0.center.y]})))
    exit(0)
}

if [5,6,7].contains(CommandLine.arguments.count),CommandLine.arguments[1]=="--check-capture-terrain" {
    let args=CommandLine.arguments
    guard let latitude=Double(args[2]),let longitude=Double(args[3]),let width=Double(args[4]),
          let anchor=GeoAnchor(latitude:latitude,longitude:longitude) else {exit(2)}
    let plan=try CaptureTerrainPlan(anchor:anchor,span:width,far:SIMD2(-200,0),mid:SIMD2(900,1100),target:SIMD2(2050.49,-1600.5))
    let epoch=CaptureTerrainEpoch(),old=await epoch.begin(),ticket=await epoch.begin()
    let stale:Bool
    do {try await epoch.ensure(old);stale=false} catch {stale=true}
    guard stale else {exit(2)}
    if args.count==7 {
        let root=URL(fileURLWithPath:args[5],isDirectory:true)
        let prepared=try await LocalCaptureTerrain.prepare(root,anchor:anchor,span:width,subject:SIMD2(2050.49,-1600.5),
                                                           epoch:epoch,token:ticket)
        let h=prepared.rings.height(at:SIMD2(2050,-1600))
        guard h==0 else {exit(2)}
        guard let touched=prepared.stamps.first(where:{$0.url.lastPathComponent==args[6]})?.url else {exit(2)}
        try FileManager.default.setAttributes([.modificationDate:Date(timeIntervalSince1970:1)],ofItemAtPath:touched.path)
        do {try await prepared.ensure();exit(2)} catch {print("prepared-and-rejected-stale-source")}
    } else if args.count==6 {
        do {
            try await LocalCaptureTerrain.checkTiles(URL(fileURLWithPath:args[5],isDirectory:true),plan:plan,epoch:epoch,token:ticket)
            print("complete")
        } catch {print("missing-or-invalid")}
    } else {
        let addresses:(TerrainStream.Address)->[Int] = {[$0.zoom,$0.x,$0.y]}
        struct Report:Encodable {let width,bias,recenter:Double;let zoom:Int;let layout:AdaptiveTerrainLayout;let dem,imagery:[[Int]]}
        let r=Report(width:plan.profile.window,bias:plan.profile.bias,recenter:plan.profile.recenter,zoom:plan.profile.zoom,
                     layout:plan.layout,dem:plan.dem.map(addresses),imagery:plan.imagery.map(addresses))
        FileHandle.standardOutput.write(try JSONEncoder().encode(r))
    }
    exit(0)
}

if [6,7].contains(CommandLine.arguments.count) && CommandLine.arguments[1]=="--showcase-preflight" {
    do {
        let a=CommandLine.arguments
        guard let fps=Double(a[5]) else {throw ShowcasePlan.Issue.plan}
        let plan=try ShowcasePlan.read(URL(fileURLWithPath:a[2]),fps:fps)
        let catalog=try LocalAtlas(file:URL(fileURLWithPath:a[3]))
        let input=try LocalSurfaceInput.open(URL(fileURLWithPath:a[4],isDirectory:true))
        let archive=a.count==7 ? URL(fileURLWithPath:a[6],isDirectory:true):nil
        let report=try await ShowcasePreflight.make(plan:plan,catalog:catalog,input:input,archive:archive)
        FileHandle.standardOutput.write(try JSONEncoder().encode(report));print("");exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)
    }
}

if CommandLine.arguments.count==4 && CommandLine.arguments[1]=="--atlas-preferences" {
    do {
        let url=URL(fileURLWithPath:CommandLine.arguments[2])
        var state=try AtlasPreferences.load(url)
        if CommandLine.arguments[3]=="clear-recent" {state.clearRecent();try state.write(url)}
        else if CommandLine.arguments[3] != "show" {throw LocalAtlas.Issue.invalid}
        FileHandle.standardOutput.write(try JSONEncoder().encode(state))
        print("")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

if CommandLine.arguments.count==7 && CommandLine.arguments[1]=="--atlas-language-search" {
    let a=CommandLine.arguments
    do {
        let base=try LocalAtlas(file:URL(fileURLWithPath:a[2]))
        let available=try AtlasLocaleCatalogs(base:base,directory:URL(fileURLWithPath:a[3],isDirectory:true))
        guard LocalAtlas.locales.contains(a[4]) else {throw LocalAtlas.Issue.invalid}
        let selected=available.catalog(for:a[4])
        struct Result:Encodable {let locale:String;let filters:[LocalAtlas.Filter];let results:[LocalAtlas.Destination]}
        let data=try JSONEncoder().encode(Result(locale:selected.locale,filters:selected.filters,results:selected.search(a[5],filter:a[6])))
        FileHandle.standardOutput.write(data);exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(2)}
}
if CommandLine.arguments.count==5 && CommandLine.arguments[1]=="--atlas-search" {
    do {
        let a=try LocalAtlas(file:URL(fileURLWithPath:CommandLine.arguments[2]))
        let rows=a.search(CommandLine.arguments[3],filter:CommandLine.arguments[4])
        FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
        print("")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

if [6,7].contains(CommandLine.arguments.count) && ["--atlas-check","--atlas-world-check"].contains(CommandLine.arguments[1]) {
    do {
        let a=try LocalAtlas(file:URL(fileURLWithPath:CommandLine.arguments[2]))
        let selection=CommandLine.arguments[4]
        guard let place=a.destinations.first(where:{$0.id==selection}) ?? AtlasCoordinate.parse(selection)?.destination(),
              let profile=FlightAirframe(rawValue:CommandLine.arguments[5]) else {throw LocalAtlas.Issue.invalid}
        let rawMode=CommandLine.arguments.count==7 ? CommandLine.arguments[6] : "formation"
        guard let mode=LocalAtlas.Mode(rawValue:rawMode) else {throw LocalAtlas.Issue.invalid}
        let frame=try place.frame(profile,mode:mode)
        let directory=URL(fileURLWithPath:CommandLine.arguments[3],isDirectory:true)
        let prepared=CommandLine.arguments[1]=="--atlas-world-check" ? try await AtlasDeck.preflight(frame,surface:directory)
            : try await AtlasDeck.preflight(frame,terrain:directory)
        FileHandle.standardOutput.write(try JSONEncoder().encode(prepared.report(frame)))
        print("")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--flight-hub-inventory" {
    do {
        let root=URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true)
        let items=LocalFlightHub.inventory(root)
        FileHandle.standardOutput.write(try JSONEncoder().encode(items))
        print("")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

if CommandLine.arguments.count==4 && CommandLine.arguments[1]=="--plan-world-surface" {
    struct Plan:Encodable {let base:[String];let detail:[String]?;let water:[String]?}
    do {
        let input=try LocalSurfaceInput.open(URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true))
        guard let coordinates=TerrainStart.parse(CommandLine.arguments[3]) else {throw SurfaceStream.Issue.invalid}
        let point=try input.origin(coordinates)
        func files(_ level:SurfaceStream.Level) async throws -> [String] {
            try await input.stream.plan(at:point,level:level).map { key in
                "\(key.layer.rawValue)/\(key.address.zoom)/\(key.address.x)-\(key.address.y).rgb"
            }
        }
        let base=try await files(input.base),detail:[String]?
        if let tier=input.detail {detail=try? await files(tier)} else {detail=nil}
        let water:[String]?
        if let zoom=input.waterCoverageZoom {
            let pair=try await input.stream.plan(at:point,level:.init(dem:zoom,color:zoom))
            water=pair.filter {$0.layer == .elevation}.map {
                "water/\(zoom)/\($0.address.x)-\($0.address.y).r8"
            }
        } else {water=nil}
        FileHandle.standardOutput.write(try JSONEncoder().encode(Plan(base:base,detail:detail,water:water)));print("");exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)
    }
}

if CommandLine.arguments.count>2 && CommandLine.arguments[1]=="--check-vector-facade-styles" {
    let result=CommandLine.arguments.dropFirst(2).map {VectorFacade.style($0,seed:0.273)}
    do {FileHandle.standardOutput.write(try JSONEncoder().encode(result));exit(0)}
    catch {exit(1)}
}
if CommandLine.arguments.count>2 && CommandLine.arguments[1]=="--check-bridge-deck-points" {
    guard CommandLine.arguments.count<=1024 else {exit(1)}
    let result=CommandLine.arguments.dropFirst(2).map { value -> Bool in
        let fields=value.split(separator:",")
        guard fields.count==2,let x=Double(fields[0]),let z=Double(fields[1]),x.isFinite,z.isFinite
        else {return false}
        return BridgeLandmark.gate.coversDeck(SIMD2(x,z))
    }
    do {FileHandle.standardOutput.write(try JSONEncoder().encode(result));exit(0)}
    catch {exit(1)}
}
if CommandLine.arguments.dropFirst()==["--check-authored-landmark-catalog"] {
    let city=CityLandmark.allCases.map {[$0.rawValue,String($0.coordinates.x),String($0.coordinates.y),String($0.exclusionRadius)]}
    let bridge=BridgeLandmark.allCases.map {[$0.rawValue,String($0.placement.coordinates.x),String($0.placement.coordinates.y)]}
    do {FileHandle.standardOutput.write(try JSONEncoder().encode(city+bridge));exit(0)}
    catch {exit(1)}
}
if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--check-city-landmark" {
    guard let landmark=CityLandmark(rawValue:CommandLine.arguments[2]) else {exit(1)}
    let data=landmark.localMesh().flatMap { v in
        [v.position.x,v.position.y,v.position.z,v.normal.x,v.normal.y,v.normal.z,v.site.x,v.site.y,v.material.y,v.material.x]
    }
    do {FileHandle.standardOutput.write(try JSONEncoder().encode(data));exit(0)}
    catch {exit(1)}
}
if CommandLine.arguments.dropFirst()==["--check-brooklyn-bridge"] ||
    (CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--check-bridge-landmark") {
    guard let bridge=BridgeLandmark(rawValue:CommandLine.arguments.count==2 ? "brooklyn":CommandLine.arguments[2])
    else {exit(1)}
    let state=bridge.mesh()
    let data=state.flatMap { v in
        [v.position.x,v.position.y,v.position.z,v.normal.x,v.normal.y,v.normal.z,v.material.x,v.material.y]
    }
    do {FileHandle.standardOutput.write(try JSONEncoder().encode(data));exit(0)}
    catch {exit(1)}
}
if CommandLine.arguments.dropFirst().first=="--check-world-city-focus" {
    struct Row:Decodable {let aircraft,eye,direction,sun:[Double];let lens:Double?}
    struct Result:Encodable {let point:[Double];let origin:[Double]?;let active:Bool}
    do {
        let args=CommandLine.arguments
        guard args.count==4,let location=TerrainStart.parse(args[3]) else {throw VectorSurfaceTile.Issue.invalid}
        let input=try LocalSurfaceInput.open(URL(fileURLWithPath:args[2],isDirectory:true))
        let surface=try await input.initial(location).surface
        guard input.originalCityShadowFocus,!surface.buildings.isEmpty else {throw VectorSurfaceTile.Issue.invalid}
        let file=FileHandle.standardInput
        var bytes=Data()
        while let chunk=try file.read(upToCount:8192),!chunk.isEmpty {
            guard bytes.count+chunk.count<=262144 else {throw VectorSurfaceTile.Issue.invalid}
            bytes.append(chunk)
        }
        let rows=try JSONDecoder().decode([Row].self,from:bytes)
        guard !rows.isEmpty,rows.count<=768 else {throw VectorSurfaceTile.Issue.invalid}
        func vector(_ values:[Double])throws->SIMD3<Double> {
            guard values.count==3,values.allSatisfy(\.isFinite) else {throw VectorSurfaceTile.Issue.invalid}
            return SIMD3(values[0],values[1],values[2])
        }
        let output=try rows.map { row->Result in
            let body=try vector(row.aircraft),eye=try vector(row.eye),direction=try vector(row.direction),sun=try vector(row.sun)
            let aim=row.lens.map {SIMD2(eye.x,eye.z)+SIMD2(direction.x,direction.z)*$0}
            guard let point=LiveCityShadowFocus.point(aircraft:body,direction:direction,opticalAim:aim)
            else {throw VectorSurfaceTile.Issue.invalid}
            let projection=LiveCityShadowFocus.admit(point,mesh:surface.mesh).flatMap {
                CityShadowProjection(focus:$0,sun:sun,terrainVisible:true,hasCaster:true)
            }
            return Result(point:[point.x,point.y],origin:projection.map {[$0.origin.x,$0.origin.y,$0.origin.z]},
                          active:projection?.active==true)
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(output));exit(0)
    } catch {FileHandle.standardError.write(Data("Local original city focus unavailable.\n".utf8));exit(1)}
}
if CommandLine.arguments.dropFirst().first=="--check-world-city-altitude" {
    struct Row:Encodable {let altitude:Double;let first,count:Int}
    struct Report:Encodable {let enabled:Bool;let ordinary,authored:Int;let rows:[Row]}
    do {
        let a=CommandLine.arguments
        guard (5...31).contains(a.count),let location=TerrainStart.parse(a[3]) else {throw VectorSurfaceTile.Issue.invalid}
        let input=try LocalSurfaceInput.open(URL(fileURLWithPath:a[2],isDirectory:true))
        let surface=try await input.initial(location).surface
        guard let staged=LiveCityDrawWindow(vertices:surface.buildings) else {throw VectorSurfaceTile.Issue.invalid}
        let rows=try a.dropFirst(4).map { raw in
            guard let altitude=Double(raw),let draw=staged.range(altitude:altitude,stock:input.originalCityAltitude)
            else {throw VectorSurfaceTile.Issue.invalid}
            return Row(altitude:altitude,first:draw.lowerBound,count:draw.count)
        }
        let result=Report(enabled:input.originalCityAltitude,ordinary:staged.ordinaryCount,
            authored:staged.totalCount-staged.ordinaryCount,rows:rows)
        FileHandle.standardOutput.write(try JSONEncoder().encode(result));exit(0)
    } catch {FileHandle.standardError.write(Data("Local city draw range unavailable.\n".utf8));exit(1)}
}
if CommandLine.arguments.count==4 && ["--check-vector-building-geometry","--check-vector-building-materials"].contains(CommandLine.arguments[1]) {
    do {
        let input=try LocalSurfaceInput.open(URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true))
        guard let location=TerrainStart.parse(CommandLine.arguments[3]) else {throw VectorSurfaceTile.Issue.invalid}
        let vertices=try await input.initial(location).surface.buildings
        let positions=vertices.flatMap {[$0.position.x,$0.position.y,$0.position.z]}
        let normals=vertices.flatMap {[$0.normal.x,$0.normal.y,$0.normal.z]}
        var result=["positions":positions,"normals":normals]
        if CommandLine.arguments[1]=="--check-vector-building-materials" {
            result=["materials":vertices.flatMap {[$0.material.x,$0.material.y,$0.material.z,$0.material.w]},
                    "sites":vertices.flatMap {[$0.site.x,$0.site.y,$0.site.z,$0.site.w]}]
        }
        let output=try JSONEncoder().encode(result)
        FileHandle.standardOutput.write(output);exit(0)
    } catch {FileHandle.standardError.write(Data("Building geometry unavailable.\n".utf8));exit(1)}
}
if CommandLine.arguments.dropFirst().first=="--check-cirrus-map" {
    struct Report:Encodable {
        let source:String
        let width,height:Int
        let imageSHA256:String
        let surface:FlightCapture.Surface
        let pixels:[[UInt8]]
        let renderedOnGPU=false
    }
    do {
        let args=CommandLine.arguments
        guard args.count==5,let coordinate=TerrainStart.parse(args[3]),
              let heading=Double(args[4]),(0..<360).contains(heading) else {throw SurfaceStream.Issue.invalid}
        let input=try LocalSurfaceInput.open(URL(fileURLWithPath:args[2],isDirectory:true))
        let result=try await input.initial(coordinate,checkDetail:true)
        let pair=result.surface,point=try input.origin(coordinate)
        let flight=FlightInstruments(positionY:6_000,groundY:pair.mesh.height(at:point) ?? 0,
            speedMPS:80,climbMPS:0,yaw:heading*Double.pi/180,pitch:0,roll:0,
            throttle:0.76,rpm:2300,baseLoad:1,load:1,flaps:0)
        guard let satellite=CirrusMFD.Satellite(pair),
              let pixels=CirrusMFD.render(flight,map:.init(position:point,heading:heading),satellite:satellite,
                  coordinates:coordinate,elevation:{ pair.mesh.height(at:$0) }) else {throw SurfaceStream.Issue.invalid}
        let w=CirrusPFD.width,h=CirrusPFD.height
        let samples=[(329,175),(329,192),(305,171),(303,190),(155,174)].map { x,y in
            let i=(y*w+x)*4
            return Array(pixels[i..<(i+4)])
        }
        let report=Report(source:"SAT MAP",width:w,height:h,imageSHA256:LocalDigest.sha256(Data(pixels)),
            surface:.init(pair),pixels:samples)
        FileHandle.standardOutput.write(try JSONEncoder().encode(report))
        print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if [4,5].contains(CommandLine.arguments.count) && ["--check-world-surface","--check-world-base","--check-world-detail"].contains(CommandLine.arguments[1]) {
    struct Result:Encodable {
        let status:String
        let elevationZoom,imageryZoom,count:Int
        let elevation:Double
        let rgba:[UInt8]
        let surface:FlightCapture.Surface?
    }
    do {
        let parent=CommandLine.arguments.count==5 ? URL(fileURLWithPath:CommandLine.arguments[4],isDirectory:true) : nil
        let input=try LocalSurfaceInput.open(URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true),cache:parent)
        guard let coordinates=TerrainStart.parse(CommandLine.arguments[3]),
              let point=input.anchor.world(latitude:coordinates.x,longitude:coordinates.y)
        else {throw SurfaceStream.Issue.invalid}
        let mode=CommandLine.arguments[1]
        let run=try await input.stream.request(at:point,base:input.base,detail:mode=="--check-world-base" ? nil : input.detail)
        let grid=run.surface.mesh
        guard let altitude=grid.height(at:point) else {throw SurfaceStream.Issue.uncovered}
        let report=Result(status:run.status.rawValue,elevationZoom:run.surface.level.dem,imageryZoom:run.surface.level.color,
                          count:grid.count,elevation:altitude,rgba:Array(run.surface.rgba.prefix(4)),
                          surface:mode=="--check-world-surface" ? nil : FlightCapture.Surface(run.surface))
        FileHandle.standardOutput.write(try JSONEncoder().encode(report));print("");exit(0)
    } catch {
        FileHandle.standardError.write(Data(("Local world surface unavailable: "+error.localizedDescription+"\n").utf8));exit(1)
    }
}

if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--check-nasa-night-tile" {
    do {
        guard let coord=TerrainStart.parse(CommandLine.arguments[2]),
              let plan=NightLightMosaic(latitude:coord.x,longitude:coord.y),let tile=plan.tiles.first
        else {throw MapzenTerrain.Issue.invalid}
        let alpha=try await NightLightMosaic.read(tile)
        print("NASA VIIRS \(plan.key): \(alpha.count) alpha samples, \(alpha.filter{$0>0}.count) nonzero")
        exit(0)
    } catch {FileHandle.standardError.write(Data((String(describing:error)+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst()==["--check-authorized-daylight-diagnostics"] {
    do {
        struct Leak:LocalizedError {
            var errorDescription:String? {"untrusted-RANDOM-body-and-URL"}
        }
        let synthetic=try EsriImagery(authorization:["TAILFIN_ESRI_AUTHORIZED":"1","TAILFIN_ESRI_TOKEN":"synthetic-authorization-only","TAILFIN_ESRI_ATTRIBUTION":"Esri fixture"])
        let address=TerrainStream.Address(zoom:0,x:0,y:0)
        let png=Data([137,80,78,71,13,10,26,10,0x7f]),rgb=Data(repeating:110,count:256*256*3)
        typealias Transport=@Sendable (URLRequest) async throws->Data
        typealias Decoder=@Sendable (Data)throws->Data
        let cases:[(Transport,Decoder,EsriImagery.Diagnostic)]=[
            ({_ in throw MapzenTerrain.Issue.response(403,"text/html",78)},{_ in rgb},.init(.authorization,status:403,media:.html,bytes:78)),
            ({_ in throw MapzenTerrain.Issue.response(503,"untrusted-RANDOM-body-and-URL",-1)},{_ in rgb},.init(.response,status:503,media:.other)),
            ({_ in throw MapzenTerrain.Issue.response(200,"application/json",31)},{_ in rgb},.init(.contentType,status:200,media:.json,bytes:31)),
            ({_ in throw MapzenTerrain.Issue.response(200,"image/png",600_000)},{_ in rgb},.init(.size,status:200,media:.png,bytes:600_000)),
            ({_ in throw MapzenTerrain.Issue.tooLarge},{_ in rgb},.init(.size)),
            ({_ in throw Leak()},{_ in rgb},.init(.transport)),
            ({_ in Data(repeating:7,count:9)},{_ in rgb},.init(.signature,bytes:9)),
            ({_ in png},{_ in throw EsriImagery.Diagnostic(.dimensions,width:512,height:128)},.init(.dimensions,bytes:9,width:512,height:128)),
            ({_ in png},{_ in throw Leak()},.init(.decode,bytes:9)),
            ({_ in png},{_ in Data()},.init(.decode,bytes:9))
        ]
        var observed=[EsriImagery.Diagnostic]()
        for (transport,decode,expected) in cases {
            do {_=try await synthetic.read(address,transport:transport,decode:decode);throw EsriImagery.Issue.invalid}
            catch let safe as EsriImagery.Diagnostic {
                guard safe==expected,!safe.localizedDescription.contains("untrusted-RANDOM"),
                      !safe.localizedDescription.contains("synthetic-authorization") else {throw EsriImagery.Issue.invalid}
                observed.append(safe)
            }
        }
        do {
            _=try await synthetic.read(address,transport:{_ in throw CancellationError()},decode:{_ in rgb})
            throw EsriImagery.Issue.invalid
        } catch is CancellationError {}
        let collector=EsriImagery.Diagnostics()
        let local=try AuthorizedDaylight.open(.zero,esri:synthetic,elevation:{_ in rgb},
            transport:{_ in throw MapzenTerrain.Issue.response(401,"text/html",12)},decode:{_ in rgb},diagnostics:collector)
        do {_=try await AuthorizedDaylight.initial(local,at:nil,diagnostics:collector);throw EsriImagery.Issue.invalid}
        catch let safe as EsriImagery.Diagnostic {
            guard safe == .init(.authorization,status:401,media:.html,bytes:12) else {throw EsriImagery.Issue.invalid}
            observed.append(safe)
        }
        guard try await synthetic.read(address,transport:{_ in png},decode:{_ in rgb})==rgb else {throw EsriImagery.Issue.invalid}
        FileHandle.standardOutput.write(try JSONEncoder().encode(observed));exit(0)
    } catch {FileHandle.standardError.write(Data("Injected daylight diagnostics failed.\n".utf8));exit(1)}
}

if CommandLine.arguments.dropFirst()==["--check-authorized-daylight-budget"] {
    struct Evidence:Encodable {let latitude:Double;let requested,used,dem,color:Int;let status:String}
    actor Seen {
        var keys=[Int]()
        func add(_ z:Int) {keys.append(z)}
    }
    do {
        var result=[Evidence]()
        for point in [SIMD2(46.58,7.98),SIMD2(78.2232,15.6469),SIMD2(84.0,15.0)] {
            let auth=try EsriImagery(authorization:["TAILFIN_ESRI_AUTHORIZED":"1","TAILFIN_ESRI_TOKEN":"synthetic-admission-only","TAILFIN_ESRI_ATTRIBUTION":"Esri fixture"])
            let seen=Seen()
            var elevation=Data(repeating:0,count:256*256*3)
            for i in stride(from:0,to:elevation.count,by:3) {elevation[i]=128;elevation[i+1]=123}
            let height=elevation,body=Data([137,80,78,71,13,10,26,10,0x7f]),picture=Data(repeating:137,count:256*256*3)
            let input=try AuthorizedDaylight.open(point,esri:auth,elevation:{_ in height},transport:{ request in
                let parts=request.url?.path.split(separator:"/") ?? []
                guard parts.count>=3,let zoom=Int(parts[parts.count-3]) else {throw EsriImagery.Issue.invalid}
                await seen.add(zoom);return body
            },decode:{_ in picture})
            let span=SIMD2<Double>(repeating:8000),keys=try TerrainStream.addresses(anchor:input.anchor,zoom:11,min: -span,max:span,limit:128)
            let report=try await input.initial(nil),used=report.surface.level,seenKeys=await seen.keys
            guard report.surface.mesh.height(at:.zero)==123,
                  report.surface.rgba.enumerated().allSatisfy({$0.element==($0.offset%4==3 ? 255:137)}),
                  seenKeys.count<=24,seenKeys.allSatisfy({$0==used.color}),
                  used.color<=11,report.status == .base
            else {throw EsriImagery.Issue.invalid}
            result.append(Evidence(latitude:point.x,requested:keys.count,used:seenKeys.count,dem:used.dem,color:used.color,status:report.status.rawValue))
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(result));exit(0)
    } catch {FileHandle.standardError.write(Data("Authorized imagery budget fixture failed.\n".utf8));exit(1)}
}
if CommandLine.arguments.dropFirst()==["--check-authorized-daylight-fixture"] {
    do {
        let key="synthetic-token-not-a-credential"
        let environment=["TAILFIN_ESRI_AUTHORIZED":"1","TAILFIN_ESRI_TOKEN":key,"TAILFIN_ESRI_ATTRIBUTION":"Esri synthetic fixture"]
        guard (try? EsriImagery(authorization:[:]))==nil else {throw EsriImagery.Issue.invalid}
        let provider=try EsriImagery(authorization:environment)
        let png=Data([137,80,78,71,13,10,26,10,0x7f]) // injected nonproduction marker, never sent
        let input=try AuthorizedDaylight.open(SIMD2(46.58,7.98),esri:provider,
            elevation:{_ in
                var rgb=Data(repeating:0,count:256*256*3)
                for i in stride(from:0,to:rgb.count,by:3) {rgb[i]=128;rgb[i+1]=123}
                return rgb
            },transport:{request in
                guard let url=request.url,url.host=="ibasemaps-api.arcgis.com",
                    url.path.hasPrefix("/arcgis/rest/services/World_Imagery/MapServer/tile/11/"),
                    url.query=="blankTile=false",!url.absoluteString.contains(key),
                    request.value(forHTTPHeaderField:"X-Esri-Authorization")=="Bearer "+key,
                    !request.httpShouldHandleCookies else {throw EsriImagery.Issue.invalid}
                return png
            },decode:{body in
                guard body==png else {throw EsriImagery.Issue.invalid}
                return Data(repeating:137,count:256*256*3)
            })
        let result=try await input.initial(nil),pixels=result.surface.rgba
        guard result.surface.mesh.height(at:.zero)==123,pixels.count==129*129*4,
              pixels.enumerated().allSatisfy({ $0.element==($0.offset%4==3 ? 255:137) })
        else {throw EsriImagery.Issue.invalid}
        print("Authorized daylight fixture: 129 × 129 complete paired elevation and imagery")
        exit(0)
    } catch {FileHandle.standardError.write(Data("Authorized daylight fixture failed.\n".utf8));exit(1)}
}
if CommandLine.arguments.count==5,CommandLine.arguments[1]=="--preview-vector-surface" {
    do {
        let args=CommandLine.arguments,path=URL(fileURLWithPath:args[2])
        let info=try path.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,
              let count=info.fileSize,(1..<VectorSurfaceTile.limit).contains(count),
              let meters=Double(args[3]) else {throw VectorSurfaceTile.Issue.invalid}
        let file=try FileHandle(forReadingFrom:path)
        defer {try? file.close()}
        let data=try file.read(upToCount:count+1) ?? Data()
        guard data.count==count else {throw VectorSurfaceTile.Issue.invalid}
        let result=try VectorSurfaceTile.preview(data,meters:meters)
        try result.write(to:URL(fileURLWithPath:args[4]),options:[.withoutOverwriting])
        print("Wrote offline vector surface preview")
        exit(0)
    } catch {FileHandle.standardError.write(Data("Vector surface preview unavailable.\n".utf8));exit(1)}
}
if CommandLine.arguments.count==5,CommandLine.arguments[1]=="--check-mapzen-tile" {
    let a=CommandLine.arguments
    do {
        guard let z=Int(a[2]),let x=Int(a[3]),let y=Int(a[4]) else {throw MapzenTerrain.Issue.invalid}
        let tile=TerrainStream.Address(zoom:z,x:x,y:y)
        let (url,_)=try MapzenTerrain.endpoints(tile)
        let data=try await MapzenTerrain.download(url,MapzenTerrain.requestBudgetMS)
        let rgb=try TerrariumPNG.decode(data)
        print("Mapzen tile \(z)/\(x)/\(y): \(data.count) PNG bytes; \(rgb.count) decoded RGB bytes")
        exit(0)
    } catch {FileHandle.standardError.write(Data((String(describing:error)+"\n").utf8));exit(1)}
}

if CommandLine.arguments.dropFirst().first=="--check-mapzen-terrain" {
    struct Report:Encodable {
        let height:Double,tiles:Int;let source,attribution:String;let proceduralPolarSamples:Int?
        let entirelyAnalytic:Bool?,position:[Double]?
        let handoff:HandoffProof?
        let arcticWater,terrainCacheOnly:Bool?
    }
    struct HandoffProof:Encodable {
        let chart:[Double],shift:[Double],aircraft:[Double],ground:Double,heightSHA256:String,rgbaSHA256:String
        let wideFar,wideMid:FlightCapture.Surface?
    }
    do {
        let a=CommandLine.arguments
        guard (3...17).contains(a.count),a.count%2==1,let point=TerrainStart.parse(a[2]) else {throw TerrainStream.Issue.configuration}
        var cache:URL?,start:SIMD2<Double>?,boundary=TerrainStream.PolarBoundary.refuse,handoff=false,wide=false,capWater=false,cacheModeExplicit=false
        for i in stride(from:3,to:a.count,by:2) {
            switch a[i] {
            case "--from-cache" where cache==nil: cache=URL(fileURLWithPath:a[i+1],isDirectory:true)
            case "--start-at" where start==nil:
                guard let coordinates=TerrainStart.parse(a[i+1],allowPolar:true) else {throw TerrainStream.Issue.configuration}
                start=coordinates
            case "--mapzen-polar-edge" where !boundary.enabled:
                guard let mode=TerrainStream.PolarBoundary(rawValue:a[i+1]),mode.enabled else {throw TerrainStream.Issue.configuration}
                boundary=mode
            case "--mapzen-polar-chart" where !handoff && a[i+1]=="original-browser":
                handoff=true
            case "--mapzen-polar-wide" where !wide && a[i+1]=="original-browser":
                wide=true
            case "--mapzen-polar-water" where !capWater && a[i+1]=="original-browser":
                capWater=true
            case TerrainStreamInput.MapzenCacheMode.option where !cacheModeExplicit &&
                    a[i+1]==TerrainStreamInput.MapzenCacheMode.cacheOnly.rawValue:
                cacheModeExplicit=true
            default:throw TerrainStream.Issue.configuration
            }
        }
        let continuation=boundary == .originalBrowserContinuation
        guard (start==nil || continuation),(!handoff || (continuation && cache != nil)),(!wide || handoff),(!capWater || wide)
        else {throw TerrainStream.Issue.configuration}
        let mode:TerrainStreamInput.MapzenCacheMode=(cache != nil || cacheModeExplicit) ? .cacheOnly:.mayFetch
        let input=try TerrainStreamInput.mapzenFlight(center:point,start:start,cache:cache,mode:mode,polarBoundary:boundary)
        let backed=try await input.stream.update(around:input.start)
        guard let height=backed.mesh.height(at:input.start) else {throw TerrainStream.Issue.coverage}
        let allAnalytic=backed.addresses.isEmpty && backed.proceduralPolarSamples==backed.mesh.heights.count
        let location=continuation ? input.anchor.originalPolarContinuation(at:input.start):nil
        var witness:HandoffProof?
        var eligibleArctic=false
        if handoff,allAnalytic,let location {
            let kind:PolarSurface=location.x>0 ? .arctic:.antarctic
            let aircraft=FixedWing(tuning:FlightAirframe.light.tuning,
                position:SIMD3(input.start.x,7_000,input.start.y),yaw:0,altitude:7_000)
            let coverage=wide && hypot(input.start.x,input.start.y)>30_000
                ? try kind.expanded(point:.zero,direction:SIMD2(0,-1)):nil
            let seed=try (coverage?.rings.detail?.surface ?? kind.generate(at:.zero,generation:0))
            if let staged=try kind.handoff(anchor:input.anchor,flight:aircraft,holding:backed.mesh,
                                           proceduralSamples:backed.proceduralPolarSamples,seed:seed),
               let ground=staged.surface.mesh.height(at:.zero) {
                let proof=FlightCapture.Surface(staged.surface)
                if capWater {eligibleArctic=MapzenCapWaterMetal.admits(kind:kind,rings:coverage?.rings)}
                witness=HandoffProof(chart:[staged.chart.origin.x,staged.chart.origin.y],
                    shift:[staged.origin.x,staged.origin.y],
                    aircraft:[staged.flight.position.x,staged.flight.position.y,staged.flight.position.z],
                    ground:ground,heightSHA256:proof.heightSHA256,rgbaSHA256:proof.rgbaSHA256,
                    wideFar:coverage.map {FlightCapture.Surface($0.rings.far.surface)},
                    wideMid:coverage?.rings.mid.map {FlightCapture.Surface($0.surface)})
            }
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(Report(height:height,tiles:backed.addresses.count,
            source:allAnalytic ? "tailfin-analytic-polar-elevation":MapzenTerrain.source.absoluteString,
            attribution:allAnalytic ? "Tailfin original procedural polar terrain":MapzenTerrain.attribution,
            proceduralPolarSamples:boundary.enabled ? backed.proceduralPolarSamples:nil,
            entirelyAnalytic:continuation ? allAnalytic:nil,position:location.map {[$0.x,$0.y]},handoff:witness,
            arcticWater:capWater ? eligibleArctic:nil,terrainCacheOnly:cacheModeExplicit ? true:nil)));exit(0)
    } catch {FileHandle.standardError.write(Data(("Mapzen elevation unavailable: "+String(describing:error)+"\n").utf8));exit(1)}
}

if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--check-cirrus-base" {
    if let (_,size)=try? LocalCirrusBase.read(URL(fileURLWithPath:CommandLine.arguments[2])) {
        FileHandle.standardOutput.write(try JSONEncoder().encode(size));exit(0)
    }
    exit(1)
}
if CommandLine.arguments.count==5,CommandLine.arguments[1]=="--check-cirrus-native-wing" {
    let a=CommandLine.arguments
    var d=AircraftFinish.Draft(.factory(.light));d.livery=a[2]
    if let service=SponsorPaint.Service(rawValue:a[3]) {
        d[service == .github ? .github:.x] = .init(a[4] != "-",a[4])
        if let finish=try? d.finish(.light),let commands=CirrusPaint.wing(service,finish:finish) {
            FileHandle.standardOutput.write(try JSONEncoder().encode(commands));exit(0)
        }
    }
    exit(1)
}
if CommandLine.arguments.count==4,CommandLine.arguments[1]=="--check-cirrus-native-recipe" {
    let a=CommandLine.arguments
    var d=AircraftFinish.Draft(.factory(.light));d.livery=a[2]
    d.airline = .init(a[3] != "-",a[3]);d.github = .init(true,"pilot");d.x = .init(true,"pilot")
    if let finish=try? d.finish(.light),let commands=CirrusPaint.draw(finish) {
        FileHandle.standardOutput.write(try JSONEncoder().encode(commands));exit(0)
    }
    exit(1)
}
if CommandLine.arguments.count==6,CommandLine.arguments[1]=="--check-sponsor-layout" {
    let a=CommandLine.arguments
    if let service=SponsorPaint.Service(rawValue:a[2]),let surface=SponsorPaint.Surface(rawValue:a[3]),
       let advance=Double(a[5]),let result=SponsorPaint.layout(service,surface,text:a[4],advance:advance) {
        FileHandle.standardOutput.write(try JSONEncoder().encode(result));exit(0)
    }
    exit(1)
}
if CommandLine.arguments.count==4,CommandLine.arguments[1]=="--check-sponsor-art" {
    let a=CommandLine.arguments
    if let kind=SponsorPaint.Service(rawValue:a[2]),
       let bytes=try? HangarFinishes.read(URL(fileURLWithPath:a[3]),cap:1024),
       let segments=SponsorPaint.artwork(bytes,service:kind) {
        FileHandle.standardOutput.write(try JSONEncoder().encode(segments));exit(0)
    }
    exit(1)
}
if CommandLine.arguments == [CommandLine.arguments[0],"--check-terrain-imagery-taps"] {
    struct Row:Encodable {
        let uv,dx,dy:SIMD2<Double>
        let side:Double
        let footprint:TerrainImageTaps.Footprint,sampled:[SIMD2<Double>],result:TerrainImageTaps.Result
        var control=0
    }
    var rows=[Row]()
    for u in [0.001,0.233,0.427,0.611,0.821,0.998] {for v in [0.009,0.213,0.849,0.999] {
        for side in [129.0,257,1024] {for size in [0.0001,0.003,0.06] {
            let uv=SIMD2(u,v),dx=SIMD2(size,-size*0.38),dy=SIMD2(size*0.47,size*0.91)
            let footprint=TerrainImageTaps.Footprint(dx:dx,dy:dy,side:side)
            var sampled=[SIMD2<Double>]()
            let result=TerrainImageTaps.sample(uv:uv,footprint:footprint,read:{p in
                sampled.append(p)
                return SIMD3(0.5+0.45*sin(p.x*42),0.4+0.36*cos(p.y*31),0.4+0.36*sin((p.x+p.y)*28))
            })
            rows.append(Row(uv:uv,dx:dx,dy:dy,side:side,footprint:footprint,sampled:sampled,result:result))
        }}
    }}
    for control in [-1,1] {
        let uv=SIMD2(repeating:0.5),dx=SIMD2(0.02,0.0),dy=SIMD2(0.0,0.02)
        let footprint=TerrainImageTaps.Footprint(dx:dx,dy:dy,side:129)
        var taps=[SIMD2<Double>]()
        let result=TerrainImageTaps.sample(uv:uv,footprint:footprint,read:{p in
            taps.append(p)
            return SIMD3(repeating:(p==uv)==(control>0) ? 0.95:0.012)
        })
        rows.append(Row(uv:uv,dx:dx,dy:dy,side:129,footprint:footprint,sampled:taps,result:result,control:control))
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}
if CommandLine.arguments.count==6,CommandLine.arguments[1]=="--check-fine-atlases" {
    let files=CommandLine.arguments.dropFirst(2).map {URL(fileURLWithPath:$0)}
    guard let pair=try? TerrainFineAtlas.read(mid:files[0],detail:files[1]),
          pair.mid.count==67_108_864,pair.detail.count==67_108_864,pair.mid.first==11,pair.detail.first==19,
          (try? TerrainFineAtlas.read(mid:files[0],detail:files[0]))==nil,
          (try? TerrainFineAtlas.read(mid:files[0],detail:files[2]))==nil,
          (try? TerrainFineAtlas.read(mid:files[3],detail:files[1]))==nil
    else {exit(2)}
    var rows=[[Double]]()
    for m in [64000.0,63999,0] {for d in [9200.0,14000,28000,27000,0] {for moving in [false,true] {
        rows.append([m,d,moving ? 1:0,TerrainFineAtlas.matches(mid:m,detail:d,moving:moving) ? 1:0])
    }}}
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}
if CommandLine.arguments.count==5,CommandLine.arguments[1]=="--check-outer-skirt" {
    let files=CommandLine.arguments.dropFirst(2).map {URL(fileURLWithPath:$0)}
    guard let dem=try? TerrainOuterSkirt.load(files[0]),dem.count==1024*1024,dem[0] == -20,dem[1]==115,
          files.dropFirst().allSatisfy({(try? TerrainOuterSkirt.load($0))==nil}) else {exit(2)}
    var rows=[[Double]]()
    let axes=[-1.3,-0.6,-0.2,0.0,0.09,0.2,0.5,0.83,1.0,1.25,1.9]
    for x in axes {for y in axes {for q in [-20.0,-5,8,150] {
        let p=SIMD2(x*220000-78135,y*220000-21310)
        for valid in [true,false] {
            let result=TerrainOuterSkirt.height(uv:SIMD2(x,y),world:p,baseHeight:115,
                                               quadrants:SIMD4(40,33,q,55),admitted:valid)
            rows.append([x,y,p.x,p.y,q,valid ? 1:0,result])
        }
    }}}
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}
if CommandLine.arguments.count==6,CommandLine.arguments[1]=="--check-base-atlas" {
    let files=CommandLine.arguments.dropFirst(2).map {URL(fileURLWithPath:$0)}
    guard let image=try? TerrainBaseAtlas.read(files[0]),image.count==16_777_216,image.first==17,image.last==197,
          files.dropFirst().allSatisfy({(try? TerrainBaseAtlas.read($0))==nil}),
          TerrainBaseAtlas.matches(span:220_000,moving:false),
          !TerrainBaseAtlas.matches(span:220_000,moving:true),
          !TerrainBaseAtlas.matches(span:219_999,moving:false),
          !TerrainBaseAtlas.matches(span:.infinity,moving:false)
    else {exit(2)}
    let axes=[-0.1,0.0,0.014,0.03,0.06,0.13,0.18,0.27,0.5,0.74,0.88,0.97,1,1.1]
    let rows=axes.flatMap {x in axes.map {y in [x,y,TerrainBaseAtlas.baseWeight(uv:SIMD2(x,y))]}}
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}
if CommandLine.arguments == [CommandLine.arguments[0],"--check-thermal-basin"] {
    struct Row:Encodable {
        let local:[Double],photo:[Double],lit:[Double],view:[Double],sky:[Double],sun:[Double]
        let sunY,transmission,footprint,elapsed,wind:Double
        let result:[Double]
    }
    func a(_ x:SIMD3<Double>)->[Double] {[x.x,x.y,x.z]}
    let lit=SIMD3(0.21,0.22,0.26),sky=SIMD3(0.29,0.38,0.57),sun=SIMD3(1.1,0.66,0.45)
    var rows=[Row]()
    for p in [SIMD2(0.0,0.0),SIMD2(42,12),SIMD2(-67,30),SIMD2(115,88),SIMD2(114,-127),SIMD2(279,0),SIMD2(280,0),SIMD2(400,20)] {
        for (j,photo) in [SIMD3(0.05,0.28,0.32),SIMD3(0.53,0.21,0.06),SIMD3(0.82,0.71,0.54),SIMD3(0.0,0,0)].enumerated() {
            for (k,footprint) in [0.4,3.0,9.8,17.0,45.0].enumerated() {
                for (v,elapsed) in [0.0,1.3,29.0].enumerated() {
                    let view=SIMD3(0.21,[0.09,0.41,0.91][j%3],-0.32)
                    let sunY=[0.67,-0.17,0.08][v],transmission=[1.0,0.1,0.6][k%3],wind=[0.1,1.13,3.4][v]
                    let result=HydrothermalBasin.shade(local:p,photo:photo,lit:lit,view:view,sky:sky,sunColor:sun,
                        sunY:sunY,transmission:transmission,footprint:footprint,elapsed:elapsed,wind:wind)
                    rows.append(Row(local:[p.x,p.y],photo:a(photo),lit:a(lit),view:a(view),sky:a(sky),sun:a(sun),
                        sunY:sunY,transmission:transmission,footprint:footprint,elapsed:elapsed,wind:wind,result:a(result)))
                }
            }
        }
    }
    guard let anchor=GeoAnchor(latitude:44.5,longitude:-110.85),let p=HydrothermalBasin.origin(in:anchor),
          let latLon=anchor.coordinates(at:p),abs(latLon.x-44.525075)<1e-9,abs(latLon.y+110.83818)<1e-9
    else {exit(2)}
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}
if CommandLine.arguments == [CommandLine.arguments[0],"--check-terrain-biome"] {
    struct Sample:Encodable {
        let colors:[Double],pos:[Double],noise:[Double]
        let height,slope,distance,rain,inland,micro,bridge,dry:Double
        let result:TerrainBiome.Surface
    }
    var rows=[Sample]()
    for (i,c) in [SIMD3(0.61,0.67,0.72),SIMD3(0.08,0.22,0.06),SIMD3(0.26,0.22,0.18),SIMD3(0.05,0.08,0.10)].enumerated() {
        for (j,h) in [-0.2,2.7,450,1240,3350].enumerated() {for (k,slope) in [0.34,0.63,0.9989].enumerated() {
            for (v,range) in [230.0,29_000,60_000,110_000].enumerated() {
                let p=SIMD2(Double(i*5217+j*127-k*20000),Double(v*5187-k*1362))
                let f=TerrainBiome.Features(at:p)
                let rain=v%2==0 ? 0.0:0.78,inland=v==3 ? 0.94:0.0,micro=Double(k)*0.16+0.72
                let bridge=i==3 ? 0.6:0.0,dry=j==0 ? 1.0:0.22
                let result=TerrainBiome.shade(photo:c,height:h,slope:slope,distance:range,rain:rain,inland:inland,
                    microShade:micro,bridge:bridge,dryDeck:dry,features:f)
                rows.append(Sample(colors:[c.x,c.y,c.z],pos:[p.x,p.y],noise:[f.a,f.b,f.c,f.macro,f.med,f.fine,f.canopyA,f.canopyB],
                    height:h,slope:slope,distance:range,rain:rain,inland:inland,micro:micro,bridge:bridge,dry:dry,result:result))
            }
        }}
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}
if CommandLine.arguments == [CommandLine.arguments[0],"--check-terrain-horizon-shadow"] {
    struct Sample:Encodable {let x,y,inv,sx,sy,sz,weight,light:Double,calls:Int}
    var samples=[Sample]()
    for x in [0.01,0.25,0.5,0.76,0.99] {for y in [0.01,0.37,0.5,0.99] {
        for elev in [-0.13,0.03,0.19,0.65] {for weight in [0.0,0.35,1.0] {
            let sun=SIMD3(0.6,elev,0.8),inverse=1/64_000.0,n=257.0
            let p=(SIMD2(x,y)*(n-1)+0.5)/n
            var calls=0
            let light=TerrainHorizonShadow.sampled(receiver:p,worldUVScale:inverse,sun:sun,midWeight:weight,height:{ q in
                calls+=1
                return q.x*1460+q.y*240+950*sin(q.x*24)*cos(q.y*14)-250
            })
            samples.append(Sample(x:x,y:y,inv:inverse,sx:sun.x,sy:sun.y,sz:sun.z,weight:weight,light:light,calls:calls))
        }}
    }}
    FileHandle.standardOutput.write(try JSONEncoder().encode(samples));exit(0)
}
if CommandLine.arguments == [CommandLine.arguments[0],"--check-harbor-cloud-read"] {
    let states=(0..<8).map { bits in
        CloudSurfaceShadowMetal.admitsHarborRead(due:bits&1 != 0,cloudy:bits&2 != 0,completedPrior:bits&4 != 0)
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(states));exit(0)
}
if CommandLine.arguments == [CommandLine.arguments[0],"--check-cloud-shadow-schedule"] {
    struct Row:Encodable {let flags:Int,order:[String],preflight,refusedEarlyScene:Bool}
    let rows=(0..<32).map { bits -> Row in
        let cloudy=bits&1 != 0,water=bits&2 != 0,shadow=bits&4 != 0,flash=bits&8 != 0,wet=bits&16 != 0
        let order=LiveHDRPolicy.stages(cloudy:cloudy,lightning:flash,waterReflection:water,cloudSurfaceShadow:shadow,windshield:wet)
        var cursor=LiveHDRPolicy.PassCursor(cloudy:cloudy,lightning:flash,waterReflection:water,cloudSurfaceShadow:shadow,windshield:wet)
        let earlyScene=order.first == .scene ? true:!cursor.append(.scene)
        let complete=order.allSatisfy {cursor.append($0)} && cursor.complete
        return Row(flags:bits,order:order.map(\.rawValue),preflight:complete,refusedEarlyScene:earlyScene)
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}
if CommandLine.arguments.dropFirst().first=="--check-cloud-surface-transmission",
   CommandLine.arguments.count==2 || CommandLine.arguments.last=="original-volume-key" && CommandLine.arguments.count==3 {
    let sourceVolume=CommandLine.arguments.count==3
    struct Probe:Encodable {
        let p,wind,eye,sun,n,f:[Double]
        let base:Double,enabled:Bool,light:Double,nearCalls,farCalls:Int
        let solarElevation:Double?
    }
    var probes=[Probe]()
    let eye=SIMD2(1100.0,-1500),wind=SIMD2(620.0,-300),base=1500.0
    let near=CloudCascade(layout:.near,focus:eye+wind,cloudBase:base,cloudTop:4300)
    let far=CloudCascade(layout:.far,focus:eye+wind,cloudBase:base,cloudTop:4300)
    func map(_ c:CloudCascade)->[Double] {[c.center.x,c.center.y,c.layout.span,c.base,c.height]}
    for x in [-124_000.0,-106_000,-18_600,-13_900,-11_500,10,11_500,13_900,18_600,106_000,124_000] {
        let cases:[Double]=sourceVolume ? [-22,-11,-6,-4.001,-4,-0.1,0,7,14]:[-0.05,0,0.01,0.038,0.6]
        for angle in cases {for y in [0.0,700,1590,3200] {for enabled in [true,false] {
            let p=SIMD3(x,y,1100)
            let sun=sourceVolume
                ? (CloudVolumeKey.originalNight(elevation:angle)?.direction ?? Daylight.direction(for:SIMD2(angle,238)))
                : SIMD3(0.38,angle,-0.51)
            var nc=0,fc=0,light=1.0
            func sample(_ v:SIMD3<Double>)->SIMD4<Double> {
                func clamp(_ u:Double)->Double {min(1,max(0,u))}
                return SIMD4(clamp(0.14+0.65*v.x),clamp(0.18+0.5*v.y),0.33,clamp(0.2+0.7*v.z))
            }
            if enabled,let q=CloudSurfaceTransmission.projection(surface:p,eye:eye,wind:wind,base:base,sun:sun,near:near,far:far) {
                light=CloudSurfaceTransmission.blend(q,near:{nc+=1;return sample($0)},far:{fc+=1;return sample($0)})
            }
            probes.append(Probe(p:[x,y,1100],wind:[wind.x,wind.y],eye:[eye.x,eye.y],sun:[sun.x,sun.y,sun.z],
                n:map(near),f:map(far),base:base,enabled:enabled,light:light,nearCalls:nc,farCalls:fc,
                solarElevation:sourceVolume ? angle:nil))
        }}}
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(probes));exit(0)
}
if CommandLine.arguments.count==6,CommandLine.arguments[1]=="--check-cirrus-generated-paint" {
    do {
        let a=CommandLine.arguments
        let model=try AirframeMesh.read(file:URL(fileURLWithPath:a[2]))
        let finish=try AircraftFinish.read(URL(fileURLWithPath:a[3]),aircraft:.light)
        _=try LocalCirrusBase.read(URL(fileURLWithPath:a[4]))
        let art=LocalSponsorArt(URL(fileURLWithPath:a[5]))
        FileHandle.standardOutput.write(try JSONEncoder().encode(AirframeLiveFinish.generatedCirrusSlots(model,finish:finish,artwork:art.available)));exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}
if [5,6].contains(CommandLine.arguments.count),CommandLine.arguments[1]=="--check-a350-generated-paint" {
    do {
        let a=CommandLine.arguments
        let model=try AirframeMesh.read(file:URL(fileURLWithPath:a[2]))
        let finish=try AircraftFinish.read(URL(fileURLWithPath:a[3]),aircraft:a[4]=="a350" ? .heavy:.light)
        FileHandle.standardOutput.write(try JSONEncoder().encode(AirframeLiveFinish.generatedSlots(model,finish:finish,artwork:a.count==6 ? LocalSponsorArt(URL(fileURLWithPath:a[5])).available:[])));exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}
if CommandLine.arguments.count==8,CommandLine.arguments[1]=="--check-paint-lettering" {
    let a=CommandLine.arguments.dropFirst(2).compactMap(Double.init)
    if a.count==6,let f=PaintLettering.fit(.init(left:a[0],right:a[1],above:a[2],below:a[3],advance:a[4]),
                                          width:a[5],height:1.166,italic:true) {
        FileHandle.standardOutput.write(try JSONEncoder().encode(f));exit(0)
    }
    exit(1)
}
if CommandLine.arguments.count==4,CommandLine.arguments[1]=="--check-airliner-body-recipe",
   let scheme=AircraftFinish.Scheme(rawValue:CommandLine.arguments[2]) {
    var draft=AircraftFinish.Draft(.factory(.heavy));draft.livery=scheme.rawValue
    draft.airline = .init(CommandLine.arguments[3] != "-",CommandLine.arguments[3])
    draft.github = .init(false,"");draft.x = .init(false,"")
    let tape=(try? draft.finish(.heavy)).flatMap(AirlinerBodyPaint.draw)
    if let tape,tape.contains(where:{$0.kind=="glyph" && $0.text.flatMap(PaintGlyph.polygons)==nil}) {exit(1)}
    FileHandle.standardOutput.write(try JSONEncoder().encode(tape));exit(0)
}
if CommandLine.arguments.count==4,CommandLine.arguments[1]=="--check-airliner-fin-recipe",
   let scheme=AircraftFinish.Scheme(rawValue:CommandLine.arguments[2]) {
    var draft=AircraftFinish.Draft(.factory(.heavy));draft.livery=scheme.rawValue
    draft.airline = .init(CommandLine.arguments[3] != "-",CommandLine.arguments[3])
    let tape=(try? draft.finish(.heavy)).flatMap(AirlinerFinPaint.draw)
    FileHandle.standardOutput.write(try JSONEncoder().encode(tape));exit(0)
}
if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--check-airliner-wing-recipe",
   let scheme=AircraftFinish.Scheme(rawValue:CommandLine.arguments[2]) {
    FileHandle.standardOutput.write(try JSONEncoder().encode(AirlinerWingPaint.draw(scheme)));exit(0)
}
if CommandLine.arguments == [CommandLine.arguments[0],"--check-terrain-flight-dem"] {
    func ring(_ span:Double,_ base:Double)->TerrainCascade.Ring {
        let origin=SIMD2(repeating:-span/2),spacing=span/8
        let mesh=GroundMesh(count:9,spacing:spacing,origin:origin,sample:{p in
            let o=(p-origin)/spacing
            return base+o.x*o.y+o.x*2-o.y
        })!
        return TerrainCascade.Ring(.init(mesh:mesh,rgba:Array(repeating:255,count:324),level:.init(dem:0,color:0),generation:0))!
    }
    let cascades=try TerrainCascade(far:ring(7200,110),mid:ring(3600,400),detail:ring(1800,800))
    let coordinates=[-3700.0,-1800,-1693,-1691,-900,-829,-827,-530,-52,0,39,317,827,829,1691,1693,3600]
    let samples=coordinates.flatMap {x in coordinates.map {y -> [Double?] in
        let p=SIMD2(x,y)
        return [x,y,cascades.flightHeight(at:p),cascades.flightMaximum(at:p,radius:380)]
    }}
    FileHandle.standardOutput.write(try JSONEncoder().encode(samples));exit(0)
}
if CommandLine.arguments == [CommandLine.arguments[0],"--check-cached-terrain"] {
    do {
        let anchor=GeoAnchor(latitude:0,longitude:0)!
        let span=40_075_016.685_578_49/4096
        let origin=SIMD2<Double>(repeating:-span*0.49),end=SIMD2<Double>(repeating:span*0.49)
        func rgb(_ r:UInt8,_ g:UInt8,_ b:UInt8)->Data {
            Data(Array(repeating:[r,g,b],count:65_536).flatMap {$0})
        }
        let parentColor=rgb(32,44,60),childColor=rgb(232,164,120)
        let parentDEM=rgb(128,80,0),childDEM=rgb(129,140,0)
        let fine=TerrainStream.Address(zoom:12,x:2048,y:2048)
        let fineDEM=TerrainStream.Address(zoom:12,x:2047,y:2048)
        var dem=[TerrainStream.Address:TerrariumTile](),color=[TerrainStream.Address:Data]()
        for y in 1023...1024 {for x in 1023...1024 {
            let key=TerrainStream.Address(zoom:11,x:x,y:y)
            dem[key]=TerrariumTile(rgb:Array(parentDEM),stride:3);color[key]=parentColor
        }}
        dem[fineDEM]=TerrariumTile(rgb:Array(childDEM),stride:3);color[fine]=childColor
        let scene=CachedTerrainSamples(anchor:anchor,origin:origin,end:end,dem:dem,color:color,demOrder:[12,11],colorOrder:[11,12])
        let positions=[-80.0,-1,-0.25,0.25,1,14,20,36,80]
        let rows=try positions.flatMap {v in try positions.map {u -> [Double] in
            let p=SIMD2(u,v)*(span/256)
            guard let h=scene.height(p),let c=scene.imagery(p) else {throw SurfaceStream.Issue.uncovered}
            return [u,v,h.metres,Double(h.zoom),Double(c.rgb.x),Double(c.rgb.y),Double(c.rgb.z),Double(c.top)]
        }}
        let local=try SurfaceStream(anchor:anchor,spacing:75,count:129,budget:48,source:{key in
            let a=key.address
            if a.zoom==11 && (1023...1024).contains(a.x) && (1023...1024).contains(a.y) {return key.layer == .elevation ? parentDEM:parentColor}
            if key.layer == .elevation && a==fineDEM {return childDEM}
            if key.layer == .imagery && a==fine {return childColor}
            return nil
        })
        guard let verified=try await local.adaptive(at:.zero,snap:500,window:span*0.98,
            levels:[.init(dem:12,color:12),.init(dem:11,color:11)]),
              verified.level == .init(dem:11,color:11),verified.mixedLevels == .init(dem:12,color:12),
              verified.mesh.height(at:SIMD2(-span/4,span/4))==396,
              verified.mesh.height(at:SIMD2(span/4,span/4))==80,
              try await local.adaptive(at:SIMD2(repeating:10*span),snap:500,window:span*0.98,
                  levels:[.init(dem:12,color:12),.init(dem:11,color:11)])==nil,
              await local.current?.generation==verified.generation else {throw SurfaceStream.Issue.uncovered}
        FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
    } catch {FileHandle.standardError.write(Data("Cached terrain fixture: \(error)\n".utf8));exit(1)}
}
if CommandLine.arguments == [CommandLine.arguments[0],"--check-adaptive-terrain-stream"] {
    do {
        guard let anchor=GeoAnchor(latitude:78.22,longitude:15.65) else {throw TerrainCascade.Issue.invalid}
        let rgb=Data(Array(repeating:[UInt8(128),120,0],count:65_536).flatMap {$0})
        let stream=try SurfaceStream(anchor:anchor,spacing:100,count:33,budget:48,source:{ key in
            key.address.zoom<=10 ? rgb:nil
        })
        let local=SurfaceStream.Level(dem:4,color:4)
        let farStream=try SurfaceStream(anchor:anchor,spacing:859.375,count:257,source:{_ in rgb})
        let origin=SIMD2<Double>.zero
        let loaded=try await farStream.request(at:origin,base:local)
        guard let far=TerrainCascade.Ring(loaded.surface) else {throw TerrainCascade.Issue.invalid}
        let starting=try TerrainCascade(far:far,mid:nil,detail:nil)
        let actor=RollingTerrainCascade(initial:starting,adaptive:{i,center,snap,span,levels in
            guard i>0 else {return nil}
            return try await stream.adaptive(at:center,snap:snap,window:span,levels:levels).flatMap {TerrainCascade.Ring($0)}
        },read:{_,_,_ in nil})
        let demo=RollingTerrainCascade.Movement(position:origin,forward:SIMD2(1,0),altitude:800,width:520,
            latitude:78.22,survey:SIMD2(860,0))
        guard let mid=try await actor.prepare(demo,now:2.0),mid.rings.mid?.span==64_000,
              mid.rings.mid?.surface.level.color ?? 99 <= 10,
              await actor.snapshot().mid==nil,
              await actor.admit(mid,at:origin),
              let macro=try await actor.prepare(demo,now:2.2),macro.rings.detail?.span==920,
              macro.rings.detail?.surface.level.color ?? 99 <= 10,
              await actor.snapshot().detail==nil,await actor.admit(macro,at:origin),
              let color=macro.rings.detail?.surface.rgba.prefix(4),Array(color)==[128,120,0,255],
              macro.rings.height(at:SIMD2(832,0))==120 else {throw TerrainCascade.Issue.invalid}
        let wide=RollingTerrainCascade.Movement(position:origin,forward:SIMD2(1,0),altitude:18_000,
            latitude:78.22)
        guard try await actor.prepare(wide,now:2.3)==nil,
              await actor.snapshot().detail?.span==920,
              let larger=try await actor.prepare(wide,now:3.2),larger.rings.detail?.span==28_000,
              await actor.admit(larger,at:origin) else {throw TerrainCascade.Issue.invalid}
        print("Paired high-latitude offline sources; mid first, macro then wide with actual coarse levels, previous admitted coverage held between cadence gates")
        exit(0)
    } catch {FileHandle.standardError.write(Data("Adaptive fixture: \(error)\n".utf8));exit(1)}
}
if CommandLine.arguments.count==5,CommandLine.arguments[1]=="--check-adaptive-terrain-layout" {
    let args=CommandLine.arguments
    if let latitude=Double(args[2]),let altitude=Double(args[3]),let width=Double(args[4]),
       let layout=AdaptiveTerrainLayout(latitude:latitude,profile:SurfaceDetail.profile(altitude:altitude,frameWidth:width)),
       let bytes=try? JSONEncoder().encode(layout) {FileHandle.standardOutput.write(bytes);exit(0)}
    exit(1)
}
if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--check-local-terrain-rebase" {
    do {
        let source=try await LocalTerrainCascade.load(URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true))
        let old=source.rings,basis=source.anchor
        guard basis.rebase(at:SIMD2(30_000,0))==nil,
              let rebase=basis.rebase(at:SIMD2(35_000,12_000)) else {throw TerrainCascade.Issue.invalid}
        let next=try rebase.stage(old)
        let altitude=4321.0
        var flight=FixedWing(tuning:Fleet.lightCruise,position:SIMD3(35_000,altitude,12_000),yaw:1.3,altitude:altitude)
        flight.setRoute([ScenicRoute.Waypoint("FRAME",37_000,15_000)])
        let velocity=flight.velocity,yaw=flight.yaw
        flight.shiftOrigin(rebase)
        guard flight.position==SIMD3(0,altitude,0),flight.velocity==velocity,flight.yaw==yaw,
              flight.route==nil else {throw TerrainCascade.Issue.invalid}
        var render=TerrainRenderBasis()
        render.shift(rebase)
        guard let second=rebase.anchor.rebase(at:SIMD2(36_000,-4300)) else {throw TerrainCascade.Issue.invalid}
        render.shift(second)
        for p in [SIMD2<Double>.zero,SIMD2(33_300,-400),SIMD2(83_000,43_300)] {
            let q=second.point(rebase.point(p)),inverse=render.source(q)
            let difference=p-inverse
            guard hypot(difference.x,difference.y)<1e-7 else {throw TerrainCascade.Issue.invalid}
        }
        let combined=try render.convert(old),stepped=try second.stage(next)
        let difference=combined.far.mesh.origin-stepped.far.mesh.origin
        guard hypot(difference.x,difference.y)<1e-7,combined.far.surface.rgba==stepped.far.surface.rgba
        else {throw TerrainCascade.Issue.invalid}
        for (a,b) in zip([old.far,old.mid,old.detail],[next.far,next.mid,next.detail]) {
            guard let a,let b,a.mesh.heights==b.mesh.heights,a.surface.rgba==b.surface.rgba else {throw TerrainCascade.Issue.invalid}
        }
        let probes:[SIMD2<Double>]=[.zero,SIMD2(35_000,12_000),SIMD2(-9000,5500),SIMD2(23000,-18000)]
        let result=try probes.map { p -> [Double] in
            let new=rebase.point(p)
            guard let h=old.height(at:p),let q=next.height(at:new),
                  abs(h-q)<1e-7,hypot(rebase.previous(new).x-p.x,rebase.previous(new).y-p.y)<1e-7 else {throw TerrainCascade.Issue.invalid}
            return [p.x,p.y,new.x,new.y,h,q]
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(result));exit(0)
    } catch {FileHandle.standardError.write(Data("Local reframe fixture failed.\n".utf8));exit(1)}
}
if [2,3].contains(CommandLine.arguments.count),CommandLine.arguments[1]=="--check-adaptive-hd-atlas" {
    @Sendable func ring(_ tier:Int,_ center:SIMD2<Double>,_ span:Double,_ level:SurfaceStream.Level,
                        _ generation:UInt64)->TerrainCascade.Ring? {
        let n=tier==0 ? 221:tier==1 ? 129:(span<2000 ? 47:71)
        guard let mesh=GroundMesh(count:n,spacing:span/Double(n-1),origin:center-SIMD2(repeating:span/2),sample:{_ in 90})
        else {return nil}
        let snapshot=SurfaceStream.Snapshot(mesh:mesh,rgba:[UInt8](repeating:255,count:n*n*4),
                                           level:level,generation:generation)
        return TerrainCascade.Ring(snapshot)
    }
    let alt=12_000.0,wide=SurfaceDetail.profile(altitude:alt)
    let layout=AdaptiveTerrainLayout(latitude:0,profile:wide)!
    let old=try TerrainCascade(far:ring(0,.zero,220000,layout.levels(0)[0],1)!,
                               mid:ring(1,.zero,64000,layout.levels(1)[0],1),
                               detail:ring(2,.zero,28000,layout.levels(2)[0],1))
    let mover=RollingTerrainCascade(initial:old,adaptive:{i,center,_,span,levels in ring(i,center,span,levels[0],2)},read:{_,_,_ in nil})
    let macro=RollingTerrainCascade.Movement(position:.zero,forward:.zero,altitude:alt,width:300,latitude:0,survey:.zero)
    let tele=RollingTerrainCascade.Movement(position:.zero,forward:.zero,altitude:alt,width:800,latitude:0,survey:.zero)
    guard let first=try await mover.prepare(macro,now:1),let next=try await mover.prepare(macro,now:2),
          first.rings.detail.map({abs($0.span-920)<0.01})==true,
          !(await mover.admit(first,at:.zero,completedAt:5)) else {exit(2)}
    let keys=try RollingAtlasSource.keys(next.rings,adaptive:true)
    if CommandLine.arguments.count==2 {
        FileHandle.standardOutput.write(try JSONEncoder().encode([keys[2].filename,keys[2].demFilename]));exit(0)
    }
    let source=try RollingAtlasSource(URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true))
    let oldStage=try await RollingAtlasSource.stage(old,adaptive:true) {key in key.tier}
    let candidate=try? await RollingAtlasSource.stage(next.rings,adaptive:true,reusing:oldStage) {key in
        guard key.tier==2,try source.read(key).count==TerrainFineAtlas.bytes else {throw RollingAtlasSource.Issue.incomplete}
        let packed=try TerrainPackedDEM.load(source.root.appendingPathComponent(key.demFilename),tier:key.tier,span:key.span)
        guard packed.count==1536*1536*4 else {throw RollingAtlasSource.Issue.incomplete}
        return 42
    }
    let heldBefore=(await mover.snapshot()).detail?.surface.generation==1
    let matched=candidate?.values==[0,1,42] && candidate?.matches(next.rings,adaptive:true)==true
    var cadence=false
    if matched,await mover.admit(next,at:.zero,completedAt:5) {
        let early=try await mover.prepare(tele,now:5.75)
        let eligible=try await mover.prepare(tele,now:5.77)
        cadence=early==nil && eligible?.rings.detail.map({abs($0.span-1860)<0.01})==true
    } else {
        cadence=(await mover.snapshot()).detail?.surface.generation==1
    }
    let rejectedFixed=(try? RollingAtlasSource.keys(next.rings))==nil
    FileHandle.standardOutput.write(try JSONEncoder().encode([heldBefore,matched,cadence,rejectedFixed]));exit(0)
}
if CommandLine.arguments.count==5,CommandLine.arguments[1]=="--check-packed-dem" {
    let a=CommandLine.arguments
    guard let tier=Int(a[2]),let span=Double(a[3]) else {exit(2)}
    let output=try TerrainPackedDEM.load(URL(fileURLWithPath:a[4]),tier:tier,span:span)
    output.withUnsafeBytes {FileHandle.standardOutput.write(Data($0))}
    exit(0)
}
if [3,4].contains(CommandLine.arguments.count),CommandLine.arguments[1]=="--plan-rolling-atlases" {
    let args=CommandLine.arguments
    let p=args.count==4 ? TerrainStart.parse(args[3]):nil
    guard args.count==3 || p != nil else {throw TerrainCascade.Issue.invalid}
    let stage=try await LocalTerrainCascade.load(URL(fileURLWithPath:args[2],isDirectory:true),start:p)
    for key in try RollingAtlasSource.keys(stage.rings,adaptive:true) {
        print(key.filename, "origin",key.origin.x,key.origin.y,"span",key.span)
    }
    exit(0)
}
if [2,3].contains(CommandLine.arguments.count),CommandLine.arguments[1]=="--check-rolling-atlas-fixture" {
    @Sendable func ring(_ i:Int,_ center:SIMD2<Double>,_ generation:UInt64)->TerrainCascade.Ring? {
        let span=[220000.0,64000,14000][i],n=[221,129,71][i]
        guard let grid=GroundMesh(count:n,spacing:span/Double(n-1),origin:center-SIMD2(repeating:span*0.5),sample:{_ in 120})
        else {return nil}
        return TerrainCascade.Ring(.init(mesh:grid,rgba:[UInt8](repeating:255,count:n*n*4),
                                         level:.init(dem:10+i,color:10+i),generation:generation))
    }
    let original=try TerrainCascade(far:ring(0,.zero,7)!,mid:ring(1,.zero,7),detail:ring(2,.zero,7))
    let movement=RollingTerrainCascade.Movement(position:SIMD2(29_000,0),forward:SIMD2(1,0),altitude:1500)
    let actor=RollingTerrainCascade(initial:original,read:{i,center,_ in ring(i,center,8)})
    guard let first=try await actor.prepare(movement),let latest=try await actor.prepare(movement) else {exit(2)}
    let names=try (RollingAtlasSource.keys(original)+RollingAtlasSource.keys(latest.rings)).map(\.filename)
    if CommandLine.arguments.count==2 {
        FileHandle.standardOutput.write(try JSONEncoder().encode(names));exit(0)
    }
    let input=try RollingAtlasSource(URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true))
    func prepare(_ rings:TerrainCascade)async throws -> RollingAtlasSource.Staged<Int> {
        try await RollingAtlasSource.stage(rings) { key in try input.read(key).count }
    }
    let initial=try await prepare(original)
    guard initial.matches(original),!initial.matches(latest.rings),initial.values==[16_777_216,67_108_864,67_108_864]
    else {exit(2)}
    let cancel=await Task {
        let value=try? await RollingAtlasSource.stage(latest.rings) { key in
            withUnsafeCurrentTask {$0?.cancel()}
            return key.tier
        }
        return value==nil
    }.value
    guard cancel else {exit(2)}
    let staged=try? await prepare(latest.rings)
    let stale=await actor.admit(first,at:movement.position)
    let before=await actor.snapshot()
    let held=before.far.surface.generation==7
    var committed=false
    if let staged,staged.matches(latest.rings) {
        committed=await actor.admit(latest,at:movement.position)
        let next=await actor.snapshot()
        guard staged.matches(next),next.far.surface.generation==8 else {exit(2)}
    }
    let captured=[committed,stale,false,held]
    FileHandle.standardOutput.write(try JSONEncoder().encode(captured));exit(0)
}
if CommandLine.arguments.count==4,["--check-rolling-cascade","--check-cohesive-cascade"].contains(CommandLine.arguments[1]) {
    do {
        let args=CommandLine.arguments
        let cohesive=args[1]=="--check-cohesive-cascade"
        let start=try await LocalTerrainCascade.load(URL(fileURLWithPath:args[2],isDirectory:true),cohesive:cohesive)
        let rolling=try LocalTerrainCascade.rolling(URL(fileURLWithPath:args[3],isDirectory:true),initial:start,cohesive:cohesive)
        let movement=RollingTerrainCascade.Movement(position:SIMD2(30_100,0),forward:SIMD2(1,0),altitude:1000)
        let plan=RollingTerrainCascade.Plan(movement)
        let first=try await rolling.prepare(movement)
        let before=await rolling.snapshot()
        guard before.far.mesh.origin==start.rings.far.mesh.origin else {throw TerrainCascade.Issue.invalid}
        let staged:[Double]
        if let first {
            let cancelled=await Task {
                withUnsafeCurrentTask {$0?.cancel()}
                return await rolling.admit(first,at:movement.position)
            }.value
            let held=await rolling.snapshot()
            guard !cancelled,held.far.mesh.origin==before.far.mesh.origin,
                  let newest=try await rolling.prepare(movement),
                  !(await rolling.admit(first,at:movement.position)),
                  await rolling.admit(newest,at:movement.position) else {throw TerrainCascade.Issue.invalid}
            staged=[newest.rings.far.mesh.origin.x,newest.rings.mid?.mesh.origin.x ?? -1,
                    newest.rings.detail?.mesh.origin.x ?? -1,newest.rings.height(at:movement.position) ?? -1]
        } else {staged=[]}
        let after=await rolling.snapshot()
        let values:[String:[Double]]=["plan":(0..<3).flatMap{[plan.centers[$0].x,plan.snapped($0).x,plan.snaps[$0],plan.thresholds[$0]]},
            "before":[before.far.mesh.origin.x,before.height(at:.zero) ?? -1],
            "staged":staged,"after":[after.far.mesh.origin.x,after.height(at:movement.position) ?? -1]]
        FileHandle.standardOutput.write(try JSONEncoder().encode(values));exit(0)
    } catch {FileHandle.standardError.write(Data("Rolling cascade fixture failed.\n".utf8));exit(1)}
}
if [3,4].contains(CommandLine.arguments.count),CommandLine.arguments[1]=="--plan-local-far-supply" {
    do {
        let args=CommandLine.arguments
        let start=args.count==4 ? TerrainStart.parse(args[3]):nil
        if args.count==4 && start==nil {throw TerrainCascade.Issue.invalid}
        let layout=try await LocalTerrainCascade.planFarSupply(URL(fileURLWithPath:args[2],isDirectory:true),at:start)
        FileHandle.standardOutput.write(try JSONEncoder().encode(layout));print("");exit(0)
    } catch {
        FileHandle.standardError.write(Data("Wide far supply requires a complete read-only 220 km paired-source plan.\n".utf8))
        exit(1)
    }
}
if [3,4].contains(CommandLine.arguments.count),CommandLine.arguments[1]=="--check-terrain-cascades" {
    struct Report:Encodable {let loaded:[Bool];let center:SIMD3<Double>?;let height:Double?;let offEdge:Double?;let spans:[Double?]}
    do {
        let args=CommandLine.arguments
        let start=args.count==4 ? TerrainStart.parse(args[3]) : nil
        if args.count==4 && start==nil {throw TerrainCascade.Issue.invalid}
        let stage=try await LocalTerrainCascade.load(URL(fileURLWithPath:args[2],isDirectory:true),start:start)
        let r=stage.rings
        let report=Report(loaded:stage.loaded,center:r.weights(at:stage.origin),height:r.height(at:stage.origin),
            offEdge:r.height(at:r.far.mesh.origin-SIMD2(repeating:0.01)),spans:[r.far.span,r.mid?.span,r.detail?.span])
        FileHandle.standardOutput.write(try JSONEncoder().encode(report));exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments.count==6,CommandLine.arguments[1]=="--check-live-atlas" {
    do {
        let a=CommandLine.arguments
        let input=try LocalSurfaceInput.open(URL(fileURLWithPath:a[2],isDirectory:true))
        guard let start=TerrainStart.parse(a[3]),let frame=FlightPlaceCode.decodeFrame(a[4]),
              let profile=FlightAirframe(rawValue:a[5]) else {throw LocalAtlas.Issue.invalid}
        let snapshot=try await input.initial(start).surface
        let prepared=try LiveAtlasPreflight.prepare(frame,profile:profile,anchor:input.anchor,mesh:snapshot.mesh)
        FileHandle.standardOutput.write(try JSONEncoder().encode(prepared.report(frame)));print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if [6,7].contains(CommandLine.arguments.count),CommandLine.arguments[1]=="--check-atlas-handoff" {
    struct Report:Encodable {
        let oldRemained:Bool,isolated:Bool,replaced:Bool
        let beforeHeight,afterHeight:Double?
        let destination:PreparedFlyby.Report?
        let heldWhileMoving,releasedBeyondWindow:Bool?
    }
    do {
        let a=CommandLine.arguments,input=try LocalSurfaceInput.open(URL(fileURLWithPath:a[2],isDirectory:true))
        guard let start=TerrainStart.parse(a[3]),let frame=FlightPlaceCode.decodeFrame(a[4]),
              let profile=FlightAirframe(rawValue:a[5]) else {throw LocalAtlas.Issue.invalid}
        let old=try await input.initial(start).surface,point=try input.origin(start)
        let staged:LiveAtlasPreflight.Move?
        if a.last=="--cancelled" {
            let check=Task {
                withUnsafeCurrentTask {$0?.cancel()}
                return try await LiveAtlasPreflight.stage(frame,profile:profile,from:input)
            }
            staged=try? await check.value
        } else {staged=try? await LiveAtlasPreflight.stage(frame,profile:profile,from:input)}
        let still=await input.stream.current
        let unchanged=still?.mesh.origin==old.mesh.origin && still?.rgba==old.rgba
        let destinationPoint=try input.origin(SIMD2(frame.lat,frame.lon))
        var held:Bool?,released:Bool?
        if a.last=="--framing-check",let staged,let subject=staged.destination.subject {
            let delta=subject.point-destinationPoint,distance=hypot(delta.x,delta.y)
            guard distance>0 else {throw LocalAtlas.Issue.terrain}
            let direction=delta/distance,view=staged.staged
            let moving=destinationPoint+direction*300
            let span=Double(staged.terrain.surface.mesh.count-1)*staged.terrain.surface.mesh.spacing
            let next=try await view.framingWindow(around:moving,subject:subject.point,lead:moving+direction*200,detail:view.detail)
            held=next?.surface.mesh.height(at:subject.point) != nil && next?.surface.mesh.height(at:moving) != nil
            let far=try await view.framingWindow(around:destinationPoint,subject:subject.point,
                lead:destinationPoint-direction*(span+1),detail:view.detail)
            released=far==nil
        }
        let report=Report(oldRemained:unchanged,isolated:staged.map {$0.staged.stream !== input.stream} ?? true,
            replaced:staged != nil,beforeHeight:old.mesh.height(at:point),afterHeight:staged?.terrain.surface.mesh.height(at:destinationPoint),
            destination:staged?.destination.report(frame),heldWhileMoving:held,releasedBeyondWindow:released)
        FileHandle.standardOutput.write(try JSONEncoder().encode(report));exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if CommandLine.arguments == [CommandLine.arguments[0],"--inspect-airbus-cabin"] {
    let rows=(-40...40).map { angle in
        let light=AirframeOptics.airbusCabin(sun:Double(angle))
        let visible:[Float]=[false,true].flatMap { inside in
            (0...2).map {AirframeOptics.airbusDraw(group:$0,inside:inside) ? Float(1):0}
        }
        let roles:[AirframeOptics.AirbusSpecial]=[.backlit,.lamps,.glass,.skylight]
        let colors=roles.map {$0.emission ?? .zero}.flatMap {[$0.x,$0.y,$0.z]}
        let lamps=AirframeOptics.AirbusSpecial.lamps.glow(sun:Double(angle),inside:true,base:1)
        let glass=AirframeOptics.AirbusSpecial.glass.glow(sun:Double(angle),inside:false,base:1)
        let wet=Double(angle+40)/80
        let t:Double
        switch (angle+40)%6 {
        case 0:t=0.104999
        case 1:t=0.105
        case 2:t=1.28
        case 3:t=1.384999
        case 4:t=1.385001
        default:t=Double(angle+40)*0.073
        }
        let beacon=AirframeOptics.AirbusSpecial.beacon
        let surface:[Float]=[Float(t),Float(wet),
            beacon.glow(sun:0,inside:false,base:1,elapsed:t),
            beacon.glow(sun:0,inside:false,base:1,elapsed:t,allowFlashes:false),
            AirframeOptics.AirbusSpecial.skin.wetRoughness(wet) ?? -1,
            AirframeOptics.AirbusSpecial.wing.wetRoughness(wet) ?? -1]
        return [light.x,light.y]+visible+[lamps,glass]+colors+surface
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.count==5 && CommandLine.arguments[1]=="--inspect-airframe-data-maps" {
    do {
        let args=CommandLine.arguments
        guard let wet=Float(args[3]),(0...1).contains(wet),["standard","cirrus"].contains(args[4]) else {throw AirframeMesh.Issue.format}
        let model=try AirframeMesh.read(file:URL(fileURLWithPath:args[2]),optics:true)
        struct Entry:Encodable {let color:Int?, maps:AirframeOptics.SurfaceMaps?, factors:SIMD4<Float>?, cockpit:AirframeMesh.CockpitSurface?, metric:SIMD4<Float>?,tangent:SIMD4<Float>?;let cirrusLayer,airbusGroup,airbusCoating:Int;let airbusSpecial:AirframeOptics.AirbusSpecial;let airbusBlend,airbusCarrier:Bool;let airbusClearcoat:SIMD2<Float>?}
        let entries=model.surfaces.map {Entry(color:$0.paint,maps:$0.maps,factors:$0.maps?.factors(cirrus:args[4]=="cirrus",wet:wet),cockpit:$0.cockpit,metric:$0.cockpit == nil ? nil:model.vertices[$0.start].cockpitLocal,tangent:$0.cockpit?.role == .metal ? model.vertices[$0.start].cockpitTangent:nil,cirrusLayer:$0.cirrusLayer,airbusGroup:$0.airbusGroup,airbusCoating:$0.airbusCoating,airbusSpecial:$0.airbusSpecial,airbusBlend:$0.airbusBlend,airbusCarrier:$0.airbusCarrier,airbusClearcoat:$0.airbusClearcoat)}
        FileHandle.standardOutput.write(try JSONEncoder().encode(entries));print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if [3,4].contains(CommandLine.arguments.count),CommandLine.arguments[1]=="--inspect-airframe-optics" {
    do {
        let a=CommandLine.arguments
        guard a.count==3 || a[3]=="--experimental" else {throw AirframeMesh.Issue.format}
        let model=try AirframeMesh.read(file:URL(fileURLWithPath:a[2]),optics:a.count==4)
        struct Entry:Encodable {
            let prop:AirframeOptics.Prop,lamp:AirframeOptics.Lamp
            let emission:SIMD3<Float>,base:Float
            let propImage,emissiveImage,canopy,backlight,pfd,mfd,airbusReadout,airbusPanes:Bool
        }
        let entries=model.surfaces.map {s in Entry(prop:s.optics.prop,lamp:s.optics.lamp,emission:s.optics.emission,
            base:s.optics.baseIntensity,propImage:s.paint != nil,emissiveImage:s.optics.emissionMap != nil,canopy:s.optics.canopy,backlight:s.optics.backlight,pfd:s.optics.pfd,mfd:s.optics.mfd,airbusReadout:s.optics.airbusReadout,airbusPanes:s.optics.airbusPanes)}
        FileHandle.standardOutput.write(try JSONEncoder().encode(entries));print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

// Portable model/option admission only. This never opens the archive or renders.
if CommandLine.arguments.dropFirst().first=="--inspect-showcase-rendering" {
    do {
        let args=CommandLine.arguments
        guard (4...16).contains(args.count),let profile=FlightAirframe(rawValue:args[3])
        else {throw ShowcaseRendering.Issue.options}
        let rendering=try ShowcaseRendering(options:args.dropFirst(4),director:false)
        let model=try AirframeMesh.read(file:URL(fileURLWithPath:args[2]),optics:rendering.optics)
        try rendering.validateBindings(model:model,profile:profile)
        struct Admission:Encodable {
            let requestedPath:String,rig:Bool,optics:Bool,coverage:AirframeMesh.RigCoverage
            let sourceFrame:String?
            let archiveChecked=false,rendered=false
        }
        let result=Admission(requestedPath:rendering.hdr ? "archive/experimental-hdr":"paired/legacy",
                             rig:rendering.rig,optics:rendering.optics,coverage:model.rigCoverage(profile),
                             sourceFrame:rendering.sourceEncoder == nil ? nil:rendering.sourceFrame.report)
        FileHandle.standardOutput.write(try JSONEncoder().encode(result));print("");exit(0)
    } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}

if [4,5].contains(CommandLine.arguments.count) && CommandLine.arguments[1]=="--inspect-airframe-rig" {
    do {
        let args=CommandLine.arguments
        guard args.count==4 || args[4]=="--experimental",
              let profile=FlightAirframe(rawValue:args[3]) else {throw AirframeMesh.Issue.geometry}
        let model=try AirframeMesh.read(file:URL(fileURLWithPath:args[2]),optics:args.count==5)
        FileHandle.standardOutput.write(try JSONEncoder().encode(model.rigCoverage(profile)))
        print("")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--list-airframe-clips" {
    struct ClipInfo:Encodable {let name:String;let duration:Double}
    do {
        let model=try AirframeMesh.read(file:URL(fileURLWithPath:CommandLine.arguments[2]))
        let listed=model.clips.map { ClipInfo(name:$0.name,duration:$0.duration) }
        FileHandle.standardOutput.write(try JSONEncoder().encode(listed))
        print("")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

if CommandLine.arguments.count==4 && CommandLine.arguments[1]=="--album-delete" {
    do {
        guard let id=UUID(uuidString:CommandLine.arguments[3]) else {throw FlightAlbum.Issue.badRecord}
        let album=try FlightAlbum(directory:URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true))
        try album.remove(id)
        print(id.uuidString)
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--album-list" {
    do {
        let album=try FlightAlbum(directory:URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true))
        let format=JSONEncoder();format.outputFormatting=[.prettyPrinted,.sortedKeys]
        FileHandle.standardOutput.write(try format.encode(album.list()))
        print("")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

if CommandLine.arguments.dropFirst().elementsEqual(["--list-destinations"]) {
    for region in FlightRegion.allCases {
        print("\(region.rawValue) | \(region.label) | \(region.icao) | \(region.route.count) tour waypoints | local terrain required")
    }
    exit(0)
}

if CommandLine.arguments.count==4 && CommandLine.arguments[1]=="--check-destination" {
    do {
        let root=URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true)
        let selection=try LocalDestinations.select(root:root,identifier:CommandLine.arguments[3])
        let (scene,_)=try await selection.load()
        print("\(selection.region.label) | \(selection.region.icao) | \(selection.rolling ? "rolling" : "fixed") | \(scene.mesh.count)² terrain | \(scene.route.count) points | spawn \(scene.spawn.x),\(scene.spawn.y)")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--check-terrain" {
    do {
        let terrain = try OfflineTerrain.load(directory:URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true))
        let grid=terrain.mesh
        if let r=terrain.region { print("Region: \(r.rawValue), spawn \(terrain.spawn.x),\(terrain.spawn.y), yaw \(terrain.yaw), \(terrain.route.count) route points.") }
        print("Validated \(grid.count) × \(grid.count) mesh; center \(grid.height(at:grid.origin+SIMD2(repeating:Double(grid.count-1)*grid.spacing*0.5)) ?? .nan) m.")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

if CommandLine.arguments.count==4 && ["--check-framed-flyby","--check-world-flyby"].contains(CommandLine.arguments[1]) {
    do {
        guard let frame=FlightPlaceCode.decodeFrame(CommandLine.arguments[3]) else {throw TerrainStream.Issue.configuration}
        let directory=URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true)
        let plan=CommandLine.arguments[1]=="--check-world-flyby" ? try await AtlasDeck.preflight(frame,surface:directory)
            : try await AtlasDeck.preflight(frame,terrain:directory)
        FileHandle.standardOutput.write(try JSONEncoder().encode(plan.report(frame)))
        print("")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--make-flight-place" {
    guard let point=TerrainStart.parse(CommandLine.arguments[2]),let code=FlightPlaceCode.encode(point)
    else {FileHandle.standardError.write(Data("Expected a WGS84 latitude in ±85°, longitude in ±180°.\n".utf8));exit(1)}
    print(code)
    exit(0)
}

if CommandLine.arguments.count==4 && CommandLine.arguments[1]=="--plan-terrain-start" {
    do {
        guard let point=TerrainStart.parse(CommandLine.arguments[3]) else {throw TerrainStream.Issue.configuration}
        let scene=try TerrainStreamInput.open(directory:URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true),
                                              geographicStart:point)
        for tile in try await scene.stream.plan(around:scene.start) {
            print("tiles/\(tile.zoom)/\(tile.x)-\(tile.y).rgb")
        }
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

if CommandLine.arguments.count==4 && ["--check-terrain-start","--check-flight-place"].contains(CommandLine.arguments[1]) {
    do {
        let input=CommandLine.arguments[3]
        let coordinates=CommandLine.arguments[1]=="--check-flight-place" ? FlightPlaceCode.decode(input) : TerrainStart.parse(input)
        guard let point=coordinates else {throw TerrainStream.Issue.configuration}
        print(try await TerrainStreamCommand.run(directory:URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true),
                                                 geographicStart:point))
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--check-terrain-stream" {
    do {
        print(try await TerrainStreamCommand.run(directory:URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true)))
        exit(0)
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
        exit(1)
    }
}

#if os(macOS)
import AppKit
import MetalKit
import simd

if CommandLine.arguments==[CommandLine.arguments[0],"--validate-aircraft-environment-metal"] {
    do {print(try AircraftEnvironmentMetal.smoke());exit(0)}
    catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}


private enum Scene {
    // A first-party offline test landscape, not Tailfin Earth imagery.
    static func height(_ x: Double, _ z: Double) -> Double {
        1900 + 710 * sin(x / 1750) * cos(z / 2400)
            + 310 * cos((x + z) / 880) + 145 * sin((x - z) / 410)
    }
    static func shader(useOriginalClouds:Bool,localOcean:Bool,reflections:Bool,harbor:Bool,cascades:Bool,clipmap:Bool,nasaNight:Bool,cityShadows:Bool=false,cloudShadows:Bool=false,terrainShadows:Bool=false,biome:Bool=false,outerSkirt:Bool=false,packedDEM:Bool=false,alpineDense:Bool=false,alpinePhoto:Bool=false,alpineLand:Bool=false,alpineMappedWater:Bool=false,alpineInferredWater:Bool=false,alpineWaterClouds:Bool=false,alpineNight:Bool=false,alpineNightWater:Bool=false,captureAncillary:Bool=false,aircraftEnvironment:Bool=false,airbusExterior:Bool=false,airbusSelfShadow:Bool=false,sourceTerrainAerial:Bool=false,sourceOceanTerrainSun:Bool=false,pairedPhotoRaster:Bool=false,sceneryFar:Double?=nil,sourceTerrainNormals:Bool=false,sourcePairedLand:Bool=false,sceneryShore:Bool=false,shoreSurvey:Bool=false,livePairedNormals:Bool=false,livePairedLand:Bool=false,originalOceanPhase:Bool=false,livePairedWaterReflection:Bool=false,livePairedWaterSun:Bool=false,livePairedWetTerrainSun:Bool=false,livePhotoMips:Bool=false,livePairedWaterFlash:Bool=false,fixedPhotoMips:Bool=false,livePairedLandFlash:Bool=false,fixedTerrainNormals:Bool=false,tierGeometricBump:Bool=false,ridgeWaterReceiver:Bool=false,sourcePackedTerrainSun:Bool=false,sourcePackedCloudShadow:Bool=false,sourcePackedThermal:Bool=false,sourcePackedSpectralWater:Bool=false,polarLandMaterial:Bool=false,polarWaterClouds:Bool=false,mapzenCapWater:Bool=false,polarPackedMid:Bool=false,polarPackedDetail:Bool=false,polarPackedFar:Bool=false,strictDryMaterial:Bool=false,strictDryAerial:Bool=false,strictDryCloud:Bool=false)->String {
        let aerial=sourceTerrainAerial ? TerrainAerialMetal.enabled : TerrainAerialMetal.disabled
        let dryAerial=strictDryMaterial && strictDryAerial && !sourceTerrainAerial
            ? TerrainAerialMetal.strictDrySource:TerrainAerialMetal.strictDryDisabled
        let waterSun=(sourceOceanTerrainSun || sourcePairedLand || ridgeWaterReceiver || strictDryMaterial) ? PairedWaterSunMetal.source : PairedWaterSunMetal.disabled
        let waterSwitch=(sourcePairedLand || ridgeWaterReceiver || strictDryMaterial) && !sourceOceanTerrainSun ? "\n#undef TAILFIN_PAIRED_WATER_TERRAIN_SUN\n":""
        let photo=pairedPhotoRaster ? PairedPhotoRaster.shader:PairedPhotoRaster.disabled
        let shore=sceneryShore ? PairedShoreRaster.shader+(shoreSurvey ? "\n"+PairedShoreRaster.trustedArithmetic:""):
                                                  PairedShoreRaster.disabled
        let normals:String
        if livePairedNormals || livePairedLand || livePairedWetTerrainSun {
            normals=[PairedTerrainNormalMetal.source,LivePairedTerrainNormalMetal.shader,
                     livePairedNormals ? "" : "#define TAILFIN_LIVE_LAND_WITHOUT_NORMALS 1"].joined(separator:"\n")
        }
        else if sourceTerrainNormals {normals=PairedTerrainNormalMetal.source}
        else if sourcePairedLand || ridgeWaterReceiver {
            normals=PairedTerrainNormalMetal.source+"\n#undef TAILFIN_PAIRED_TERRAIN_NORMALS\n#undef PAIRED_TERRAIN_NORMAL_ARGS\n"+PairedTerrainNormalMetal.disabled
        } else {normals=PairedTerrainNormalMetal.disabled}
        let bound=sceneryFar.map {"#define TAILFIN_SCENERY_FAR "+String($0)+"f\n"} ?? ""
        let oceanChart=originalOceanPhase ? LiveOceanPhaseMetal.shader+"\n":""
        let liveWetSun=livePairedWetTerrainSun ? "#define TAILFIN_LIVE_PAIRED_WET_TERRAIN_SUN 1\n" : ""
        let wetSunProbe=livePairedWetTerrainSun && !livePairedLand ? LivePairedLandLightingMetal.shader+"\n" : ""
        let prefix="#include <metal_stdlib>\nusing namespace metal;\n"+oceanChart+aerial+"\n"+waterSun+"\n"+waterSwitch+photo+"\n"+shore+"\n"+normals+"\n"+liveWetSun+wetSunProbe+bound
        let tierBumpDefine=tierGeometricBump ? "#define TAILFIN_TIER_GEOMETRIC_BUMP 1\n":""
        let biomeSource=tierBumpDefine+TerrainBiomeMetal.source+"\n"+TerrainImageTapsMetal.source
        let groundCode:String
        if alpineLand {
            groundCode=["#define TAILFIN_ALPINE_MATERIAL 1","#define TAILFIN_TIER_GEOMETRIC_BUMP 1",
                        TerrainBiomeMetal.source,"#undef TERRAIN_BIOME_ARGS",TerrainBiomeMetal.disabled].joined(separator:"\n")
        } else if biome {
            groundCode="#define TAILFIN_TERRAIN_BIOME 1\n"+biomeSource+(outerSkirt ? "\n"+TerrainOuterSkirtMetal.source:"")
        } else if strictDryMaterial {
            groundCode=["#define TAILFIN_PAIRED_LAND_LIGHT 1",biomeSource,
                        "#undef TAILFIN_PAIRED_LAND_LIGHT\n#undef TERRAIN_BIOME_ARGS",
                        TerrainBiomeMetal.disabled,PairedTerrainNormalMetal.samplingOnly,
                        PairedLandLightingMetal.source].joined(separator:"\n")
        } else if sourcePairedLand || livePairedLand {
            groundCode=["#define TAILFIN_PAIRED_LAND_LIGHT 1",biomeSource,"#undef TERRAIN_BIOME_ARGS",
                        TerrainBiomeMetal.disabled,PairedLandLightingMetal.source,
                        livePairedLand ? "#define TAILFIN_LIVE_PAIRED_LAND_LIGHT 1\n"+LivePairedLandLightingMetal.shader:""].joined(separator:"\n")
        } else if ridgeWaterReceiver {
            groundCode=[biomeSource,"#undef TERRAIN_BIOME_ARGS",TerrainBiomeMetal.disabled,
                        PairedLandLightingMetal.source,RidgeWaterReceiverMetal.shader,
                        PairedShoreRaster.trustedArithmetic,"#undef TAILFIN_SHORE_SURVEY_TRUST"].joined(separator:"\n")
        } else if polarLandMaterial {
            groundCode=[biomeSource,"#undef TERRAIN_BIOME_ARGS",TerrainBiomeMetal.disabled,
                        PolarLandMaterialMetal.shader].joined(separator:"\n")
        } else {groundCode=TerrainBiomeMetal.disabled}
        let photoMipCode=livePhotoMips ? TerrainImageTapsMetal.pairedMipSource : TerrainImageTapsMetal.pairedMipDisabled
        let shaderParts: [String] = [
            prefix,
            "\n#ifdef TAILFIN_POLAR_NORMALS\n",PolarMacroNormalMetal.shader,"\n#else\n#define POLAR_NORMAL_ARGS\n#endif\n",
            "\n#ifdef TAILFIN_POLAR_TERRAIN_SUN\n",PolarMacroNormalMetal.sunShader,"\n#endif\n",
            "\n#ifdef TAILFIN_MAPZEN_CURVATURE\n",MapzenCurvatureMetal.shader,"\n#endif\n",
            "\n#ifdef TAILFIN_POLAR_WATER\n",PolarWaterMetal.source,"\n#else\n#define POLAR_WATER_INPUTS\n#endif\n",
            (polarPackedMid ? PolarPackedMidShader.source:PolarPackedMidShader.disabled), "\n",
            (polarPackedDetail ? PolarPackedDetailShader.source:PolarPackedDetailShader.disabled), "\n",
            "\n#ifdef TAILFIN_INLET_GRID_VOTE\n",PairedShoreRaster.trustedArithmetic,"\n#endif\n",
            groundCode, "\n", (strictDryMaterial ? StrictOfflineDryMaterial.shader:StrictOfflineDryMaterial.disabled), "\n", dryAerial, "\n",
            (polarPackedFar && !polarLandMaterial ? TerrainBiomeMetal.noise:""), "\n",
            (polarPackedFar ? PolarPackedFarShader.source:PolarPackedFarShader.disabled), "\n",
            (polarLandMaterial ? "" : "#undef POLAR_LAND_ARGS\n"+PolarLandMaterialMetal.disabled), "\n",
            photoMipCode, "\n",
            (fixedPhotoMips ? TerrainImageTapsMetal.fixedMipSource:TerrainImageTapsMetal.fixedMipDisabled), "\n",
            (alpinePhoto ? TerrainImageTapsMetal.taps+"\n"+AlpinePhotoShader.source : AlpinePhotoShader.disabled), "\n",
            (alpineDense ? TerrainPackedDEMMetal.alpineVertexOnly:
                packedDEM && biome ? TerrainPackedDEMMetal.source:TerrainPackedDEMMetal.disabled), "\n",
            (alpineLand ? TerrainPackedDEMMetal.sampling+"\n"+AlpineLandMaterialMetal.source:AlpineLandMaterialMetal.disabled), "\n",
            (alpineMappedWater ? AlpineMappedSurfaceMetal.source:AlpineMappedSurfaceMetal.disabled), "\n",
            (alpineInferredWater ? AlpineMappedSurfaceMetal.inference:""), "\n",
            (alpineMappedWater || alpineInferredWater ? CaptureAncillaryShader.waterClassification:""), "\n",
            (alpineWaterClouds ? AlpineMappedSurfaceMetal.clouds:""),
            (sourcePackedTerrainSun && packedDEM && biome ? "#define TAILFIN_DIRECTOR_PACKED_TERRAIN_SUN 1\n":""),
            (sourcePackedCloudShadow && packedDEM && biome ? "#define TAILFIN_DIRECTOR_PACKED_CLOUD_SHADOW 1\n":""),
            (sourcePackedThermal && packedDEM && biome ? PackedThermalBasinMetal.source+"\n":""),
            (sourcePackedSpectralWater && packedDEM && captureAncillary && biome ? PackedSpectralWaterMetal.source+"\n":""),
            (fixedTerrainNormals ? TerrainPackedDEMMetal.fixedNormalSource:TerrainPackedDEMMetal.fixedNormalDisabled), "\n",
            (terrainShadows ? TerrainHorizonShadowMetal.source:TerrainHorizonShadowMetal.disabled), "\n",
            (strictDryCloud && strictDryMaterial && !cloudShadows ?
                [CloudSurfaceShadowMetal.source,"#undef CLOUD_DIRECT_SUN\n#define CLOUD_DIRECT_SUN(world) 1.f",
                 StrictDryCloudShadow.enabled].joined(separator:"\n") :
                (cloudShadows ? CloudSurfaceShadowMetal.source:CloudSurfaceShadowMetal.disabled)), "\n",
            (cityShadows ? "#define TAILFIN_CITY_SHADOWS 1\n"+CityShadowMetal.receiver : ""),
            (nasaNight ? "#define TAILFIN_NASA_NIGHT 1\n"+NightEmissionMetal.source+"\n" : alpineNight ? NightEmissionMetal.source+"\n" : ""),
            (alpineNight ? AlpineNightMetal.source:AlpineNightMetal.disabled), "\n",
            (alpineNightWater ? AlpineNightMetal.shore:""), "\n",
            (captureAncillary ? CaptureAncillaryShader.source:CaptureAncillaryShader.disabled), "\n",
            (clipmap ? "#define TAILFIN_TERRAIN_CLIPMAP 1\n" : ""),
            (cascades ? "#define TAILFIN_TERRAIN_CASCADES 1\n" : ""),
            (useOriginalClouds ? "#define TAILFIN_ORIGINAL_CLOUD_FIELD 1\n"+CloudFieldMetal.source+"\n"+CloudMoistureMetal.source+"\n" : ""),
            (localOcean ? "#define TAILFIN_LOCAL_OCEAN 1\n"+OceanMetal.source+"\n" : (captureAncillary || mapzenCapWater || alpineMappedWater || alpineInferredWater) ? OceanMetal.source+"\n" : ""),
            (reflections ? "#define TAILFIN_WATER_REFLECTIONS 1\n" : ""),
            ((reflections || captureAncillary || livePairedWaterReflection || polarWaterClouds || alpineWaterClouds) ? CloudWaterReflectionMetal.source+"\n" : ""),
            (polarWaterClouds ? PolarWaterMetal.clouds+"\n":PolarWaterMetal.noClouds),
            ((livePairedWaterReflection || alpineWaterClouds) ? LivePairedWaterReflectionMetal.shader+"\n":LivePairedWaterReflectionMetal.disabled),
            (livePairedWaterSun && cloudShadows ? LivePairedWaterSunMetal.shader+"\n":""),
            (livePairedWaterFlash ? LivePairedWaterFlashMetal.shader+"\n":LivePairedWaterFlashMetal.disabled),
            (livePairedLandFlash ? LivePairedLandFlashMetal.enabled:LivePairedLandFlashMetal.disabled), "\n",
            (harbor ? "#define TAILFIN_LOCAL_HARBOR 1\n" : ""),
            (aircraftEnvironment ? AircraftIBLMetal.enabled:AircraftIBLMetal.disabled), "\n",
            AirbusCabinCoatMetal.source, "\n",
            (airbusExterior ? "#define TAILFIN_AIRBUS_EXTERIOR 1\n"+AirbusExteriorMetal.source+"\n":""),
            (airbusSelfShadow ? AirbusSelfShadowMetal.source+"\n":""),
            renderBody
        ]
        return shaderParts.joined()
    }
    private static let renderBody = """
    #ifdef TAILFIN_ORIGINAL_CLOUD_FIELD
    #define CLOUD_FN_INPUTS , texture3d<float, access::sample> originalBase, texture2d<float, access::sample> originalWeather, texture2d<float, access::sample> rankTexture, texture3d<float, access::sample> detailTexture
    #define CLOUD_FRAG_INPUTS , texture3d<float, access::sample> originalBase [[texture(1)]], texture2d<float, access::sample> originalWeather [[texture(2)]], texture2d<float, access::sample> rankTexture [[texture(3)]], texture3d<float, access::sample> detailTexture [[texture(4)]]
    #define CLOUD_ARGS , originalBase, originalWeather, rankTexture, detailTexture
    #else
    #define CLOUD_FN_INPUTS
    #define CLOUD_FRAG_INPUTS
    #define CLOUD_ARGS
    #endif
    \(StrictSurveyProjection.shader)
    struct Pose { float4 eye; float4 forward; float4 right; float4 up; float4 lens; float4 grid; float4 sun; float4 fog; float4 wind; float4 cloudLayers; float4 cloudStyle; float4 cloudCoverage; float4 surface; float4 ocean; float4 waterSun; float4 waterSky; float4 waterHorizon; float4 waterWarm; float4 cloudOrigin; float4 localOceanChart; };
    struct ModelVertex { float3 position; float3 normal; float4 color; float2 uv; float localY; float4 cockpitLocal,cockpitNormal,cockpitTangent; };
    struct ModelPose { float4 origin; float4 forward; float4 right; float4 up; };
    struct NodePose { float4 x,y,z,t,nx,ny,nz; };
    float3 aircraftPart(ModelVertex v,constant NodePose &node) {
        return node.t.w==0.f ? v.position : node.x.xyz*v.position.x+node.y.xyz*v.position.y+node.z.xyz*v.position.z+node.t.xyz;
    }
    #ifdef TAILFIN_AIRBUS_SELF_SHADOW
    vertex float4 airbusShadowVertex(uint id [[vertex_id]],constant AirbusShadowInputs &shadow [[buffer(0)]],
                                     device const ModelVertex *vertices [[buffer(1)]],constant ModelPose &m [[buffer(2)]],
                                     constant NodePose &node [[buffer(3)]]) {
        const float3 part=aircraftPart(vertices[id],node);
        const float3 delta=(m.origin.xyz-shadow.anchor.xyz)+m.right.xyz*part.x+m.up.xyz*part.y-m.forward.xyz*part.z;
        return float4(airbusShadowProject(delta,shadow),1.f);
    }
    #define TAILFIN_AIRBUS_SHADOW_ARGS ,constant AirbusShadowInputs &airbusShadow [[buffer(3)]],depth2d<float> airbusShadowMap [[texture(7)]]
    #else
    #define TAILFIN_AIRBUS_SHADOW_ARGS
    #endif
    struct ModelSurface { float4 position [[position]]; float3 normal; float4 color; float2 uv; float localY; float3 viewRay; float3 part,partNormal; float4 cockpitLocal; float3 cockpitNormal; float4 cockpitTangent; };
    vertex ModelSurface aircraftVertex(uint id [[vertex_id]], constant Pose &p [[buffer(0)]],
                             device const ModelVertex *vertices [[buffer(1)]],
                             constant ModelPose &m [[buffer(2)]],constant NodePose &node [[buffer(3)]]) {
        const ModelVertex v=vertices[id];
        const float3 part=aircraftPart(v,node);
        const float3 n=node.t.w==0.0f ? v.normal :
            node.nx.xyz*v.normal.x+node.ny.xyz*v.normal.y+node.nz.xyz*v.normal.z;
        float3 world=m.origin.xyz + m.right.xyz*part.x + m.up.xyz*part.y - m.forward.xyz*part.z;
        float3 normal=m.right.xyz*n.x + m.up.xyz*n.y - m.forward.xyz*n.z;
        const float3 tangent=v.cockpitTangent.xyz;
        const float3 partT=node.t.w==0.f ? tangent:node.x.xyz*tangent.x+node.y.xyz*tangent.y+node.z.xyz*tangent.z;
        const float3 worldT=m.right.xyz*partT.x+m.up.xyz*partT.y-m.forward.xyz*partT.z;
        const float hand=dot(cross(m.right.xyz,m.up.xyz),-m.forward.xyz)<0.f ? -1.f:1.f;
        float3 d=world-p.eye.xyz;
        float z=dot(d,p.forward.xyz);
        return {float4(dot(d,p.right.xyz)*p.lens.x,dot(d,p.up.xyz)*p.lens.y,TAILFIN_VIEW_NEAR(p.eye,0.08f),z),normal,v.color,v.uv,v.localY,d,part,n,v.cockpitLocal,v.cockpitNormal.xyz,float4(worldT,v.cockpitTangent.w*hand)};
    }
    struct OpticalMaterial {float4 emission,controls,cabin,pbr,slots,env,coat,coatLight,coatLightDirection,trim,deckCoat,deckCool,deckWarm;};
    float3 airframeSurfaceNormal(float3 world,float2 uv,float3 n,float3 raw,float scale) {
        const float3 dx=dfdx(world),dy=dfdy(world);
        const float2 ux=dfdx(uv),uy=dfdy(uv);
        const float det=ux.x*uy.y-ux.y*uy.x;
        const float3 t0=dx*uy.y-dy*ux.y;
        const float3 t=t0-n*dot(n,t0);
        if(abs(det)<1e-10f || dot(t,t)<1e-14f) return n;
        const float handed=det<0.f ? -1.f:1.f;
        const float3 tangent=normalize(t)*handed;
        const float3 b0=(dy*ux.x-dx*uy.x)*handed;
        const float3 across=cross(n,tangent);
        const float3 bitangent=across*(dot(across,b0)<0.f ? -1.f:1.f);
        const float3 q=raw*2.f-1.f;
        const float3 mapped=tangent*q.x*scale+bitangent*q.y*scale+n*q.z;
        return dot(mapped,mapped)>1e-10f ? normalize(mapped):n;
    }
    float cockpitLightFalloff(float distance,float range) {
        const float q=distance/range,s=q*q,edge=clamp(1.f-s*s,0.f,1.f);
        return edge*edge/max(distance*distance,.01f);
    }
    float3 cirrusCockpitLight(float3 position,float3 normal,float2 intensities) {
        const float3 panel=float3(-.07f,.08f,-.51f)-position;
        const float3 map=float3(-.048f,.776f,-.34f)-position;
        const float dl=length(panel),ml=length(map);
        const float3 ln=panel/max(dl,.00001f),mn=map/max(ml,.00001f);
        const float3 aim=normalize(float3(-.05f,.04f,-.87f)-float3(-.048f,.776f,-.34f));
        const float spot=smoothstep(cos(.92f),cos(.92f*(1.f-.76f)),dot(-mn,aim));
        constexpr float pi=3.14159265f;
        return (float3(.479320f,.679542f,1.f)
                *(intensities.x*max(0.f,dot(normal,ln))*cockpitLightFalloff(dl,.86f))
            +float3(1.f,.723055f,.491021f)
                *(intensities.y*max(0.f,dot(normal,mn))*spot*cockpitLightFalloff(ml,1.48f)))/pi;
    }
    float3 airbusCockpitLight(float3 position,float3 normal,float2 intensity) {
        const float3 a=float3(-.47f,1.13f,-31.42f)-position;
        const float3 b=float3(-.26f,1.547f,-31.148f)-position;
        const float da=length(a),db=length(b);
        const float xa=max(0.f,dot(normal,a/max(da,1e-5f)))*cockpitLightFalloff(da,2.3f);
        const float xb=max(0.f,dot(normal,b/max(db,1e-5f)))*cockpitLightFalloff(db,2.6f);
        return (float3(0.407240212f,0.623960392f,0.930110858f)*(intensity.x*xa)+
                float3(1.000000000f,0.597201788f,0.313988713f)*(intensity.y*xb))/3.14159265359f;
    }
    fragment half4 aircraftFragment(ModelSurface s [[stage_in]],bool front [[front_facing]],constant Pose &p [[buffer(0)]],
                                    constant float2 &paint [[buffer(1)]],
                                    texture2d<float> pattern [[texture(0)]],sampler paintSampler [[sampler(0)]],
                                    constant OpticalMaterial &optics [[buffer(2)]],
                                    texture2d<float> glow [[texture(1)]],sampler glowSampler [[sampler(1)]],
                                    texture2d<float> normalMap [[texture(2)]],sampler normalSampler [[sampler(2)]],
                                    texture2d<float> armMap [[texture(3)]],sampler armSampler [[sampler(3)]],
                                    texture2d<float> aoMap [[texture(4)]],sampler aoSampler [[sampler(4)]] TAILFIN_AIRCRAFT_ENV TAILFIN_AIRBUS_SHADOW_ARGS) {
        if(optics.controls.w>1.5f) {
            const float3 face=(optics.controls.w>2.5f ? float3(.002125f,.003347f,.004391f) : float3(.002428f,.003347f,.005605f))*0.3f;
            return half4(half3(face+glow.sample(glowSampler,s.uv).rgb*optics.emission.w),1);
        }
        if(optics.controls.w!=0.f) {
            const float tint=smoothstep(.59f,.79f,s.localY);
            const float facing=clamp(abs(dot(normalize(s.normal),normalize(s.viewRay))),0.f,1.f);
            const float grazing=pow(1.f-facing,4.f);
            const float alpha=mix(optics.controls.x*(1.f+.54f*tint),.86f,grazing);
            // Linear-sRGB endpoints from the original color nodes.
            const float3 tintRGB=mix(float3(.012983f,.035601f,.057805f),
                                     float3(.003347f,.016807f,.029557f),tint);
            #ifdef TAILFIN_AIRCRAFT_IBL
            if(optics.env.x>.5f) {
                const float3 v=normalize(-s.viewRay),rawN=normalize(s.normal);
                const float3 n=dot(rawN,v)<0.f ? -rawN:rawN;
                return half4(half3(aircraftIbl(n,v,tintRGB,optics.env.z,0.f,1.f,optics.env.w,optics.env.y,aircraftEnv,aircraftDFG)),half(alpha));
            }
            #endif
            return half4(half3(tintRGB),half(alpha));
        }
        const float4 texel=paint.x>0.5f ? pattern.sample(paintSampler,s.uv) : float4(1);
        float4 color=s.color*texel;
        if(optics.controls.y>1.5f) color=float4(float3(.630757f,.686685f,.745404f)*texel.rgb,texel.a);
        if(paint.y>=0 && color.a<paint.y) discard_fragment();
        const float3 sided=normalize(s.normal)*(optics.coat.w>.5f && !front ? -1.f:1.f);
        float light=.3f+.7f*max(0.0f,dot(sided,p.sun.xyz)*p.sun.w);
        const float3 emissive=optics.emission.rgb*optics.emission.w*(optics.controls.z>0.5f ? glow.sample(glowSampler,s.uv).rgb : float3(1));
        const float alpha=optics.controls.y>0.5f ? texel.a*optics.controls.x : paint.y==-2.f ? color.a : 1.f;
        // The original authored cockpit lamps feed opaque diffuse only here.
        // The dependency's full physical material/sky BRDF is not ported.
        const float3 cabin=optics.cabin.z>1.5f ? airbusCockpitLight(s.part,normalize(s.partNormal),optics.cabin.xy) : optics.cabin.z>.5f
            ? cirrusCockpitLight(s.part,normalize(s.partNormal),optics.cabin.xy):float3(0.f);
        #ifdef TAILFIN_AIRCRAFT_IBL
        if(optics.env.x>.5f && optics.trim.z>.5f) {
            const float3 geometry=normalize(s.normal),v=normalize(-s.viewRay);
            const CabinCarbon panel=cabinCarbon(s.cockpitLocal.xyz,s.cockpitNormal,length(fwidth(s.cockpitLocal.xyz)),
                                                optics.trim.y>.5f ? s.cockpitLocal.w:1.f);
            const float3 n=cabinBump(dfdx(s.viewRay),dfdy(s.viewRay),geometry,float2(dfdx(panel.height),dfdy(panel.height)),.00018f,front);
            const float intensity=optics.env.y*.9f;
            const float3 base=aircraftIbl(n,v,panel.rgb,panel.rough,.14f,panel.ao,.04f,intensity,aircraftEnv,aircraftDFG);
            const float3 simple=panel.rgb*(.7f*max(0.f,dot(n,p.sun.xyz))*clamp(p.sun.w,0.f,1.f)*.86f+cabin);
            const float3 result=aircraftClearcoat(base+simple,geometry,v,optics.coatLightDirection.xyz,optics.coatLight.xyz,
                                                 .29f,.37f,panel.ao,intensity,aircraftEnv,aircraftDFG);
            return half4(half3(result+emissive),half(alpha));
        }
        #endif
        #ifdef TAILFIN_AIRCRAFT_IBL
        if(optics.env.x>.5f && optics.trim.w>.5f && optics.trim.w<3.5f) {
            const float3 metric=s.cockpitLocal.xyz;
            const bool eligible=all(isfinite(metric)) && all(abs(metric)<8192.f);
            // Evaluate derivatives before the atlas decision in mixed pixel quads.
            const CabinSoft soft=cabinSoft(clamp(select(float3(0.f),metric,isfinite(metric)),-8192.f,8192.f),s.cockpitNormal.y,
                                            length(fwidth(metric)),int(optics.trim.w));
            const float2 slope=float2(dfdx(soft.height),dfdy(soft.height));
            const float vb=1.f-s.uv.y;
            const bool validUV=all(s.uv>=0.f) && all(s.uv<=1.f);
            const bool atlas=optics.trim.x>.5f && validUV &&
                ((s.uv.x<.5f && vb<.5f) || (s.uv.x>=.5f && vb>=.43f && vb<.5f));
            const float3 n=cabinBump(dfdx(s.viewRay),dfdy(s.viewRay),normalize(s.normal),slope,soft.relief,front);
            if(eligible && !atlas) {
                const float3 v=normalize(-s.viewRay);
                const float ao=optics.trim.y>.5f ? s.cockpitLocal.w:1.f;
                const float intensity=optics.env.y*(optics.trim.w<1.5f ? .45f:.5f);
                const CabinSheen sheen=cabinAtlasSheen(n,v,optics.coatLightDirection.xyz,optics.coatLight.xyz,
                                                      soft.sheen,ao,intensity,aircraftEnv,soft.sheenR);
                const float3 ibl=aircraftIbl(n,v,soft.rgb,soft.rough,0.f,ao,.04f*soft.spec,intensity,
                                            aircraftEnv,aircraftDFG,soft.spec,sheen.iblKeep);
                const float3 key=soft.rgb*(.7f*max(0.f,dot(n,p.sun.xyz))*clamp(p.sun.w,0.f,1.f))*sheen.diffuseKeep;
                return half4(half3(ibl+key+soft.rgb*cabin+sheen.added+emissive),half(alpha));
            }
        }
        #endif
        #ifdef TAILFIN_AIRCRAFT_IBL
        if(optics.env.x>.5f && optics.trim.w>3.5f) {
            const float3 p3=s.cockpitLocal.xyz,geometry=normalize(s.normal);
            const CabinGunmetal metal=cabinGunmetal(clamp(select(float3(0.f),p3,isfinite(p3)),-8192.f,8192.f),
                                                     s.cockpitNormal,length(fwidth(p3)));
            const float3 n=cabinBump(dfdx(s.viewRay),dfdy(s.viewRay),geometry,
                float2(dfdx(metal.height),dfdy(metal.height)),.00008f,front);
            const float3 t0=s.cockpitTangent.xyz-geometry*dot(geometry,s.cockpitTangent.xyz);
            if(all(isfinite(p3)) && all(abs(p3)<8192.f) && dot(t0,t0)>1e-10f && abs(s.cockpitTangent.w)>.99f) {
                const float3 t=normalize(t0),b=normalize(cross(geometry,t))*sign(s.cockpitTangent.w),v=normalize(-s.viewRay);
                const float ao=optics.trim.y>.5f ? s.cockpitLocal.w:1.f;
                const float3 indirect=aircraftIbl(n,v,metal.rgb,metal.rough,.72f,ao,.04f,optics.env.y*.9f,
                    aircraftEnv,aircraftDFG,1.f,1.f,cabinAnisotropicN(n,b,v,metal.rough));
                const float3 direct=cabinAnisotropicDirect(n,t,b,v,optics.coatLightDirection.xyz,optics.coatLight.xyz,metal.rgb,metal.rough);
                return half4(half3(indirect+direct+metal.rgb*.28f*cabin+emissive),half(alpha));
            }
        }
        #endif
        #ifdef TAILFIN_AIRCRAFT_IBL
        if(optics.cabin.w>.5f) {
            const bool fabric=optics.cabin.w<1.5f,leather=optics.cabin.w<2.5f && !fabric;
            const float3 local=s.cockpitLocal.xyz*float3(1.f,1.f,fabric ? 1.6f:1.f);
            const float3 q=clamp(select(float3(0.f),local,isfinite(local)),-8192.f,8192.f);
            const float fp=length(fwidth(local));
            const float micro=cabinNoise(q*(fabric ? 630.f:875.f))*(1.f-smoothstep(.0006f,.0024f,fp));
            const float grain=cabinNoise(q*(fabric ? 145.f:242.f))*(1.f-smoothstep(.002f,.009f,fp));
            const float pattern=micro*.8f+grain*.64f;
            const float dye=cabinNoise(q*41.f)*(fabric ? .11f:.036f);
            const float3 base=s.cockpitNormal*(1.f+pattern*(fabric ? .32f:.134f)+dye);
            const float rough=clamp(optics.coat.z+pattern*.15f,.0525f,1.f);
            const float3 n=cabinBump(dfdx(s.viewRay),dfdy(s.viewRay),normalize(s.normal),
                float2(dfdx(pattern),dfdy(pattern)),fabric ? .00038f:leather ? .00014f:.000054f,front);
            if(all(isfinite(local)) && all(abs(local)<8192.f)) {
                const float3 pigment=fabric ? cabinAtlasSRGB(float3(182,177,171)/255.f)*.6f:
                    leather ? cabinAtlasSRGB(float3(104,113,132)/255.f)*.27f:float3(0.f);
                if(optics.env.x<.5f) {
                    const float localLight=.3f+.7f*max(0.f,dot(n,p.sun.xyz)*p.sun.w);
                    return half4(half3(base*(localLight+cabin)),half(alpha));
                }
                const float3 v=normalize(-s.viewRay);
                const float intensity=optics.env.y*.36f;
                const CabinSheen sheen=cabinAtlasSheen(n,v,optics.coatLightDirection.xyz,optics.coatLight.xyz,
                    pigment,1.f,intensity,aircraftEnv,.74f);
                const float3 ibl=aircraftIbl(n,v,base,rough,0.f,1.f,.04f,intensity,aircraftEnv,aircraftDFG,1.f,sheen.iblKeep);
                const float3 key=base*.7f*max(0.f,dot(n,p.sun.xyz))*clamp(p.sun.w,0.f,1.f)*sheen.diffuseKeep;
                return half4(half3(ibl+key+base*cabin+sheen.added),half(alpha));
            }
        }
        #endif
        if(optics.deckCoat.x>0.f) {
            const float3 v=normalize(-s.viewRay);
            const float3 normalView=float3(dot(sided,p.right.xyz),dot(sided,p.up.xyz),-dot(sided,p.forward.xyz));
            const float3 dx=dfdx(normalView),dy=dfdy(normalView);
            const float r=airbusCoatRoughness(optics.deckCoat.y,dx,dy),m=optics.deckCoat.w;
            const float3 cool=float3(.407240212f,.623960392f,.930110858f),warm=float3(1.f,.597201788f,.313988713f);
            float3 coat=cool*optics.cabin.x*airbusCoatDirect(sided,v,optics.deckCool.xyz-s.viewRay,optics.deckCool.w,r)
                       +warm*optics.cabin.y*airbusCoatDirect(sided,v,optics.deckWarm.xyz-s.viewRay,optics.deckWarm.w,r);
            float3 under=color.rgb*(light+cabin*(1.f-m));
            #ifdef TAILFIN_AIRCRAFT_IBL
            if(optics.env.x>.5f) {
                const float baseRough=airbusCoatRoughness(optics.deckCoat.z,dx,dy);
                under=aircraftIbl(sided,v,color.rgb,baseRough,m,1.f,.04f,optics.env.y,aircraftEnv,aircraftDFG)
                    +color.rgb*(1.f-m)*(max(0.f,dot(sided,p.sun.xyz)*p.sun.w)*.7f+cabin);
                coat+=airbusCoatSky(sided,v,r,optics.env.y,aircraftEnv,aircraftDFG);
            }
            #endif
            // Three layers reflected lighting first, then adds emissive energy.
            return half4(half3(airbusCoatFinish(under,coat,optics.deckCoat.x,clamp(dot(sided,v),0.f,1.f))+emissive),half(alpha));
        }
        if(optics.slots.w<.5f) return half4(half3(color.rgb*light+emissive+color.rgb*cabin),half(alpha));
        const float vb=1.f-s.uv.y;
        const bool validUV=all(s.uv>=0.f) && all(s.uv<=1.f);
        const bool quilt=s.uv.x<.5f && vb<.5f;
        const bool stitch=s.uv.x>=.5f && vb>=.43f && vb<.5f;
        // A warming/missing cube does not authorize stretching the cockpit
        // atlas on the procedural remainder of a seat, hull or trim surface.
        if(optics.trim.x>.5f && optics.env.x<.5f) {
            const float3 base=validUV && (quilt || stitch) ? texel.rgb : s.color.rgb;
            return half4(half3(base*(light+cabin)+emissive),half(alpha));
        }
        const float3 geometric=sided;
        #ifdef TAILFIN_AIRCRAFT_IBL
        if(optics.env.x>.5f && optics.trim.x>.5f && validUV && (quilt || stitch)) {
            const float3 n=airframeSurfaceNormal(s.viewRay,s.uv,geometric,normalMap.sample(normalSampler,s.uv).rgb,.35f);
            const float3 v=normalize(-s.viewRay),base=texel.rgb;
            const float3 packed=armMap.sample(armSampler,s.uv).rgb;
            const float rough=clamp(packed.g,.36f,.78f);
            const float ao=optics.trim.y>.5f ? s.cockpitLocal.w*mix(1.f,packed.r,.55f):1.f;
            const float3 pigment=quilt ? cabinAtlasSRGB(float3(201,154,116)/255.f)*.22f
                                      : cabinAtlasSRGB(float3(136,141,150)/255.f)*.18f;
            const float intensity=optics.env.y*.5f;
            const CabinSheen sheen=cabinAtlasSheen(n,v,optics.coatLightDirection.xyz,optics.coatLight.xyz,pigment,
                                                  ao,intensity,aircraftEnv);
            const float3 ibl=aircraftIbl(n,v,base,rough,0.f,ao,.02f,intensity,aircraftEnv,aircraftDFG,.5f,sheen.iblKeep);
            const float3 key=base*(.7f*max(0.f,dot(n,p.sun.xyz))*clamp(p.sun.w,0.f,1.f))*sheen.diffuseKeep;
            return half4(half3(ibl+key+base*cabin+sheen.added+emissive),half(alpha));
        }
        #endif
        const float3 normal=optics.slots.x>.5f
            ? airframeSurfaceNormal(s.viewRay,s.uv,geometric,normalMap.sample(normalSampler,s.uv).rgb,optics.pbr.x):geometric;
        const float3 arm=optics.slots.y>.5f ? armMap.sample(armSampler,s.uv).rgb:float3(1.f);
        const float ao=optics.slots.z>.5f ? mix(1.f,aoMap.sample(aoSampler,s.uv).r,optics.pbr.y):1.f;
        const float rough=clamp(optics.pbr.z*arm.g,.045f,1.f),metal=clamp(optics.pbr.w*arm.b,0.f,1.f);
        #ifdef TAILFIN_AIRBUS_EXTERIOR
        if(optics.slots.w>1.5f) {
            const float3 n=normal,v=normalize(-s.viewRay),l=optics.coatLightDirection.xyz;
            const float3 viewNormal=float3(dot(geometric,p.right.xyz),dot(geometric,p.up.xyz),-dot(geometric,p.forward.xyz));
            const float3 dx=dfdx(viewNormal),dy=dfdy(viewNormal);
            const float baseRough=airbusCoatRoughness(rough,dx,dy);
            float2 fab=float2(1.f,0.f);
            #ifdef TAILFIN_AIRCRAFT_IBL
            constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
            fab=aircraftDFG.sample(linear,float2(baseRough,clamp(dot(n,v),0.f,1.f)),level(0.f)).rg;
            #endif
            float visibility=1.f;
            #ifdef TAILFIN_AIRBUS_SELF_SHADOW
            visibility=airbusShadowReceive(s.position.xy,s.viewRay+(p.eye.xyz-airbusShadow.anchor.xyz),n,airbusShadow,airbusShadowMap);
            #endif
            const float3 key=optics.coatLight.xyz*visibility;
            float3 outgoing=airbusExtDirect(n,v,l,key,color.rgb,baseRough,metal,fab.x+fab.y)
                           +airbusExtHemi(n,optics.deckCool.xyz,optics.deckWarm.xyz,color.rgb,metal,ao,fab);
            #ifdef TAILFIN_AIRCRAFT_IBL
            if(optics.env.x>.5f) {
                outgoing+=aircraftIbl(n,v,color.rgb,baseRough,metal,ao,.04f,optics.env.y,aircraftEnv,aircraftDFG);
            }
            #endif
            if(optics.coat.x>0.f) {
                const float coatRough=airbusCoatRoughness(optics.coat.y,dx,dy);
                float3 coat=airbusExtGGX(geometric,v,l,coatRough,float3(.04f))*key;
                #ifdef TAILFIN_AIRCRAFT_IBL
                if(optics.env.x>.5f) {
                    coat+=airbusCoatSky(geometric,v,coatRough,optics.env.y,aircraftEnv,aircraftDFG)*ao;
                }
                #endif
                outgoing=airbusCoatFinish(outgoing,coat,optics.coat.x,clamp(dot(geometric,v),0.f,1.f));
            }
            return half4(half3(outgoing+emissive),half(alpha));
        }
        #endif
        // Keep the existing material light budget outside the opt-in exterior pass.
        const float sun=clamp(p.sun.w,0.f,1.f),nl=max(dot(normal,p.sun.xyz),0.f);
        const float3 v=normalize(-s.viewRay),h=normalize(v+p.sun.xyz+float3(0.f,.00001f,0.f));
        const float shine=pow(max(dot(normal,h),0.f),mix(100.f,3.f,rough));
        const float3 spec=mix(float3(.04f),color.rgb,metal)*sun*nl*shine*(1.f-.65f*rough);
        #ifdef TAILFIN_AIRCRAFT_IBL
        if(optics.env.x>.5f) {
            const float3 indirect=aircraftIbl(normal,v,color.rgb,rough,metal,ao,optics.env.w,optics.env.y,aircraftEnv,aircraftDFG);
            float3 sum=indirect+color.rgb*(.7f*nl*sun*(1.f-metal))+spec+color.rgb*cabin*(1.f-metal);
            if(optics.coat.x>0.f) {
                sum=aircraftClearcoat(sum,geometric,v,optics.coatLightDirection.xyz,optics.coatLight.xyz,optics.coat.y,optics.coat.x,
                                      ao,optics.env.y,aircraftEnv,aircraftDFG);
            }
            return half4(half3(sum+emissive),half(alpha));
        }
        #endif
        const float3 reflected=color.rgb*(.3f*ao+.7f*nl*sun*(1.f-metal));
        return half4(half3(reflected+spec+emissive+color.rgb*cabin*(1.f-metal)),half(alpha));
    }
    #ifdef TAILFIN_TERRAIN_CASCADES
    struct TerrainRings { float4 mid, detail; };
    float ringWeight(float2 p,float4 bounds) {
        if (bounds.w < 2.f) return 0.f;
        const float2 q=abs((p-bounds.xy)*bounds.z-.5f)*2.f;
        const float edge=mix(max(q.x,q.y),length(q),.5f);
        return 1.f-smoothstep(.72f,.98f,edge);
    }
    float2 ringUV(float2 p,float4 bounds) {
        return clamp((p-bounds.xy)*bounds.z,.0008f,.9992f);
    }
    float ringHeight(float2 p,float4 bounds,device const float* height) {
        const float2 q=ringUV(p,bounds)*(bounds.w-1.f);
        const uint n=uint(bounds.w);
        const uint2 i=uint2(floor(q)); const float2 f=fract(q);
        const uint k=i.x+i.y*n;
        return mix(mix(height[k],height[k+1],f.x),mix(height[k+n],height[k+n+1],f.x),f.y);
    }
    float3 ringColor(float2 xz,float3 far,constant TerrainRings &r,
                     texture2d<float> midColor,texture2d<float> detailColor) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float m=ringWeight(xz,r.mid),d=ringWeight(xz,r.detail);
        if (m>0.f) {
            const float2 uv=(ringUV(xz,r.mid)*(r.mid.w-1.f)+.5f)/r.mid.w;
            far=mix(far,midColor.sample(linear,uv).rgb,m);
        }
        if (d>0.f) {
            const float2 uv=(ringUV(xz,r.detail)*(r.detail.w-1.f)+.5f)/r.detail.w;
            far=mix(far,detailColor.sample(linear,uv).rgb,d);
        }
        return far;
    }
    #define CASCADE_ARGS , constant TerrainRings &rings [[buffer(5)]], texture2d<float> middleColor [[texture(12)]], texture2d<float> fineColor [[texture(13)]]
    #else
    #define CASCADE_ARGS
    #endif
    #ifdef TAILFIN_TERRAIN_CLIPMAP
    float2 clipmapWorld(float2 grid,float4 meta,float2 focus) {
        const float c=meta.x;
        const float2 ring=floor(focus/(2.f*c))*(2.f*c);
        const float2 shift=clamp(floor((floor(focus/c)*c-ring)/c+.5f),0.f,1.f);
        const float horizontal=step(.5f,meta.z)*step(meta.z,1.5f);
        const float vertical=step(1.5f,meta.z);
        grid.y+=horizontal*mix(54.f,-54.f,shift.y)+vertical*shift.y;
        grid.x+=vertical*mix(54.f,-54.f,shift.x);
        const float e=max(abs(grid.x),abs(grid.y));
        const float morph=smoothstep(108.f*.72f,108.f,e)*meta.y;
        const float2 odd=abs(grid-floor(grid*.5f)*2.f);
        const float skirt=smoothstep(.76f,1.f,e/108.f)*(1.f-meta.y)*step(7.f,meta.w);
        return ring+(grid-odd*morph)*c*mix(1.f,325000.f/(108.f*11.5f*128.f),skirt);
    }
    float clipmapFar(float2 p,constant Pose &pose,device const float* heights) {
        const uint n=uint(pose.grid.w);
        const float2 q=clamp((p-pose.grid.xy)/pose.grid.z,0.f,float(n-1));
        const uint2 i=uint2(min(floor(q),float2(n-2)));
        const float2 f=q-float2(i);
        const uint k=i.x+i.y*n;
        return mix(mix(heights[k],heights[k+1],f.x),mix(heights[k+n],heights[k+n+1],f.x),f.y);
    }
    bool outsideClipmapData(float2 p,constant Pose &pose) {
        const float2 uv=(p-pose.grid.xy)/(pose.grid.z*(pose.grid.w-1.f));
        return any(uv<0.f) || any(uv>1.f);
    }
    #endif
    #ifdef TAILFIN_NASA_NIGHT
    #define NIGHT_ARGS , constant float4 &nightView [[buffer(9)]], texture2d<float> nightMask [[texture(14)]]
    #else
    #define NIGHT_ARGS
    #endif
    struct Surface { float4 position [[position]]; float3 world; float3 coastal; };
    float elevation(float2 p) {
        return 1900 + 710*sin(p.x/1750)*cos(p.y/2400)
            +310*cos((p.x+p.y)/880)+145*sin((p.x-p.y)/410);
    }
    vertex Surface terrain(uint v [[vertex_id]], constant Pose &p [[buffer(0)]],
                           device const float *samples [[buffer(1)]],device const float *previous [[buffer(2)]]
                           #ifdef TAILFIN_TERRAIN_CASCADES
                           ,device const float *midHeight [[buffer(3)]],device const float *detailHeight [[buffer(4)]],
                           constant TerrainRings &rings [[buffer(5)]]
                           #endif
                           #ifdef TAILFIN_TERRAIN_CLIPMAP
                           ,device const float2 *clipGrid [[buffer(6)]],device const float4 *clipMeta [[buffer(7)]],
                           constant float4 &clipFocus [[buffer(8)]]
                           #endif
                           #ifdef TAILFIN_OUTER_SKIRT
                           ,device const float *outerDem [[buffer(9)]]
                           #endif
                           PACKED_VT POLAR_PACKED_MID_VT POLAR_PACKED_DETAIL_VT POLAR_PACKED_FAR_VT
                           #ifdef TAILFIN_LOCAL_OCEAN
                           ,constant ushort *oceanArcs [[buffer(10)]]
                           #endif
                           ) {
        const uint tiles=p.grid.w > 0 ? uint(p.grid.w) - 1 : 160;
        constexpr uint2 corner[6] = {uint2(0,0),uint2(1,0),uint2(1,1),
                                      uint2(0,0),uint2(1,1),uint2(0,1)};
        uint cell=v/6;
        float2 xz=(float2(cell%tiles,cell/tiles)+float2(corner[v%6])-80)*320
                  + floor(p.eye.xz/320)*320;
        uint2 ij=uint2(cell%tiles,cell/tiles)+corner[v%6];
        #ifdef TAILFIN_LOCAL_OCEAN
        if(p.surface.z>.5f) {
            const uint count=uint(p.surface.z),arc=uint(oceanArcs[cell%count]),ring=cell/count;
            const uint side=arc/tiles,t=arc%tiles+corner[v%6].x;
            const float normalized=2.f*float(t)/float(tiles)-1.f;
            const float2 edge=side==0 ? float2(normalized,-1.f):side==1 ? float2(1.f,normalized):
                side==2 ? float2(-normalized,1.f):float2(-1.f,-normalized);
            const uint tier=ring+corner[v%6].y;
            const float inner=p.grid.z*float(tiles)*.5f, fraction=float(tier)/8.f;
            const float extent=inner*pow(325000.f/inner,fraction);
            xz=p.grid.xy+inner+edge*extent;
            const uint2 border=side==0 ? uint2(t,0):side==1 ? uint2(tiles,t):
                side==2 ? uint2(tiles-t,tiles):uint2(0,tiles-t);
            // Use exactly the supplied grid address and height at the weld.
            if(tier==0) xz=p.grid.xy+float2(border)*p.grid.z;
            const float2 offset=xz-p.eye.xz;
            const float contact=tier==0 ? max(0.f,samples[border.y*(tiles+1)+border.x]):0.f;
            const float3 world=float3(xz.x,contact-dot(offset,offset)/(2.f*6371000.f),xz.y);
            const float3 d=world-p.eye.xyz;
            return {float4(dot(d,p.right.xyz)*p.lens.x,dot(d,p.up.xyz)*p.lens.y,TAILFIN_VIEW_NEAR(p.eye,.08f),dot(d,p.forward.xyz)),world,float3(-46.f,0.f,1.f)};
        }
        #endif
        #ifdef TAILFIN_TERRAIN_CLIPMAP
        #ifdef TAILFIN_POLAR_PACKED_FAR
        xz=clipmapWorld(clipGrid[v],clipMeta[v],clipFocus.xy+polarShelfPhase)-polarShelfPhase;
        float h=polarPackedFarHeight(xz,p.grid,polarPackedFarDEM,polarShelfPhase);
        #else
        xz=clipmapWorld(clipGrid[v],clipMeta[v],clipFocus.xy);
        #ifdef TAILFIN_OUTER_SKIRT
        float h=p.cloudOrigin.w>.5f ? skirtHeight(xz,p.grid.xy,outerDem) : clipmapFar(xz,p,samples);
        #else
        float h=clipmapFar(xz,p,samples);
        #endif
        #endif
        #else
        float h=elevation(xz);
        if (p.grid.w > 0) {
            xz = p.grid.xy + float2(ij)*p.grid.z;
            const uint k=ij.y*uint(p.grid.w)+ij.x;
            h = p.surface.x>0.5f ? mix(previous[k],samples[k],p.surface.y) : samples[k];
        }
        #endif
        #ifdef TAILFIN_TERRAIN_CASCADES
        const float m=ringWeight(xz,rings.mid),d=ringWeight(xz,rings.detail);
        #ifdef TAILFIN_POLAR_PACKED_MID
        if(m>0.f) h=mix(h,polarPackedMidHeight(xz,rings.mid,polarPackedMidDEM),m);
        #else
        if(m>0.f) h=mix(h,ringHeight(xz,rings.mid,midHeight),m);
        #endif
        #ifdef TAILFIN_POLAR_PACKED_DETAIL
        if(d>0.f) h=mix(h,polarPackedDetailHeight(xz,rings.detail,polarPackedDetailDEM),d);
        #else
        if(d>0.f) h=mix(h,ringHeight(xz,rings.detail,detailHeight),d);
        #endif
        #endif
        #ifdef TAILFIN_PACKED_DEM
        if(p.cloudOrigin.w>.5f) h=packedTerrain(xz,float4(p.grid.xy,1.f/(p.grid.z*(p.grid.w-1.f)),1.f),
            rings.mid,rings.detail,farDEM,midDEM,detailDEM).x;
        #endif
        float lead=h;
        #ifdef TAILFIN_ALPINE_DENSE_VERTEX
        lead=alpineDenseHeight(h,xz,float4(p.grid.xy,1.f/(p.grid.z*(p.grid.w-1.f)),1.f),
            rings.mid,rings.detail,farDEM,midDEM,detailDEM);
        #endif
        #ifdef TAILFIN_TERRAIN_CLIPMAP
        const float2 offset=xz-p.eye.xz;
        #ifdef TAILFIN_ALPINE_DENSE_VERTEX
        lead=max(lead,0.f)-dot(offset,offset)/(2.f*6371000.f);
        #else
        lead=max(h,0.f)-dot(offset,offset)/(2.f*6371000.f);
        #endif
        #elif defined(TAILFIN_MAPZEN_CURVATURE)
        lead=mapzenCurvedHeight(h,xz,p.eye.xz);
        #endif
        float coast=smoothstep(-1.f,1.f,h);
        #ifdef TAILFIN_LOCAL_OCEAN
        if(p.surface.x>.5f) {
            const float2 d=xz-p.eye.xz;
            lead=max(h,0.f)-dot(d,d)/(2.f*6371000.f);
        }
        #endif
        float3 world=float3(xz.x,lead,xz.y);
        float3 d=world-p.eye.xyz;
        float z=dot(d,p.forward.xyz);
        float4 position=float4(dot(d,p.right.xyz)*p.lens.x, dot(d,p.up.xyz)*p.lens.y,
                              TAILFIN_VIEW_NEAR(p.eye,0.08f),z);
        return {position,world,float3(h,coast,0.f)};
    }

    #ifdef TAILFIN_ORIGINAL_CLOUD_FIELD
    constant float tailfinCurvature = 0.5f / 6371000.0f;
    float2 cloudLayer(float y, float dy, float bottom, float top) {
        const float a=(1.0f-dy*dy)*tailfinCurvature;
        const float hi=dy*dy+a*4.0f*(top-y), lo=dy*dy+a*4.0f*(bottom-y);
        const float upper=sqrt(max(hi,0.0f)), lower=sqrt(max(lo,0.0f));
        constexpr float eps=1.e-9f;
        const bool descending=dy<0, above=y>top, below=y<bottom;
        const float enterTop=(y-top)*2.0f/max(eps,upper-dy);
        const float enterBase=(bottom-y)*2.0f/max(eps,lower+dy);
        const float enter=above ? enterTop : (below ? enterBase : 3.6f);
        const float exitTop=descending ? (upper-dy)/max(eps,a*2.0f) : (top-y)*2.0f/max(eps,upper+dy);
        const float exitBase=(y-bottom)*2.0f/max(eps,lower-dy);
        const float end=descending && y>=bottom && lo>0 ? exitBase : exitTop;
        return float2(min(enter,115000.0f),hi>0 && (!above || descending) ? min(end,115000.0f) : 0.0f);
    }
    #endif
    float3 clouds(float3 ray, float maxDistance, float3 background, float2 pixel, constant Pose &p,
                  texture3d<half, access::sample> noise CLOUD_FN_INPUTS) {
        if (p.fog.z <= 0) return background;
        float lo=0, hi=min(maxDistance,24000.0f);
        #ifdef TAILFIN_ORIGINAL_CLOUD_FIELD
        const float2 interval=cloudLayer(p.eye.y,ray.y,max(100.0f,p.fog.x-360.0f),p.fog.y+160.0f);
        lo=min(interval.x,hi);
        hi=min(hi,interval.y);
        constexpr sampler ranked(coord::normalized,address::repeat,filter::nearest);
        const float phase=rankTexture.sample(ranked,pixel/64.0f,level(0.0f)).r*(255.0f/256.0f)+0.5f/256.0f;
        #else
        const float phase=0.5f;
        const float base=p.fog.x;
        if (abs(ray.y) < 0.0001f) {
            if (p.eye.y < base || p.eye.y > p.fog.y) return background;
        } else {
            float a=(base-p.eye.y)/ray.y, b=(p.fog.y-p.eye.y)/ray.y;
            lo=max(0.0f,min(a,b)); hi=min(hi,max(a,b));
        }
        #endif
        if (hi <= lo) return background;
        constexpr sampler tile(coord::normalized,address::repeat,filter::linear);
        const float step=(hi-lo)/16;
        float3 scattered=float3(0);
        float transmittance=1;
        for (int i=0;i<16 && transmittance>0.015f;++i) {
            float3 q=p.eye.xyz+ray*(lo+(float(i)+phase)*step);
            float height=(q.y-p.fog.x)/(p.fog.y-p.fog.x);
            #ifdef TAILFIN_ORIGINAL_CLOUD_FIELD
            const float2 delta=q.xz-p.eye.xz;
            q.y+=dot(delta,delta)*tailfinCurvature;
            q.xz+=p.wind.xy;
            const CloudFieldUniforms field = {p.cloudLayers,p.cloudStyle,p.cloudCoverage};
            const float4 water=originalCloudField(q,field,originalBase,originalWeather);
            const float tSample=lo+(float(i)+phase)*step;
            const float footprint=tSample*2.0f/p.lens.y*p.cloudCoverage.y;
            const float fineStep=clamp(max(footprint*2.4f,tSample*0.0054f),17.0f,210.0f);
            const float d = water.r < 0.268f ? 0.0f :
                tailfinMoisture(q,max(footprint,fineStep*0.18f),water,p.cloudLayers.w,p.cloudLayers.z,p.cloudCoverage.z,detailTexture);
            const float opacity=1-exp(-d*step*p.cloudCoverage.w);
            #else
            float edge=smoothstep(0.0f,0.15f,height)*(1-smoothstep(0.70f,1.0f,height));
            q.xz+=p.cloudOrigin.xy;
            q.xz-=p.wind.xy*p.wind.z;
            float billow=float(noise.sample(tile,q*0.000077f).r);
            float detail=float(noise.sample(tile,q*0.00024f).r);
            float d=smoothstep(0.34f,0.62f,billow*0.81f+detail*0.19f+p.fog.w*0.22f)*edge;
            const float opacity=1-exp(-d*p.fog.z*step*0.11f);
            #endif
            float illumination=clamp(0.34f+0.55f*height+0.19f*p.sun.w-p.wind.w*0.24f,0.12f,1.0f);
            scattered+=transmittance*opacity*float3(illumination*0.94f,illumination*0.97f,illumination);
            transmittance*=1-opacity;
        }
        return scattered+transmittance*background;
    }
    struct SkyVertex { float4 position [[position]]; float2 ndc; };
    vertex SkyVertex skyVertex(uint id [[vertex_id]]) {
        float2 xy=float2((id<<1)&2,id&2)*2-1;
        return {float4(xy,0,1),xy};
    }
    fragment half4 skyFragment(SkyVertex s [[stage_in]],constant Pose &p [[buffer(0)]],
                               texture3d<half, access::sample> noise [[texture(0)]] CLOUD_FRAG_INPUTS) {
        float3 ray=normalize(p.forward.xyz+p.right.xyz*s.ndc.x/p.lens.x+p.up.xyz*s.ndc.y/p.lens.y);
        float3 sky=mix(float3(.65,.77,.88),float3(.25,.48,.75),smoothstep(0.0f,.8f,ray.y))*p.lens.w;
        return half4(half3(clouds(ray,24000,sky,s.position.xy,p,noise CLOUD_ARGS)),1);
    }
    fragment half4 hdrSky(SkyVertex s [[stage_in]],constant Pose &p [[buffer(0)]],
                          constant float4 &horizon [[buffer(1)]],constant float4 &zenith [[buffer(2)]]) {
        float3 ray=normalize(p.forward.xyz+p.right.xyz*s.ndc.x/p.lens.x+p.up.xyz*s.ndc.y/p.lens.y);
        return half4(half3(mix(horizon.xyz,zenith.xyz,smoothstep(0.0f,0.8f,ray.y))),1);
    }
    float3 terrainImage(float2 xz,constant Pose &p,texture2d<float> current,texture2d<float> previous) {
        constexpr sampler rock(coord::normalized,address::clamp_to_edge,filter::linear);
        const float2 uv=((xz-p.grid.xy)/p.grid.z+0.5f)/p.grid.w;
        return mix(previous.sample(rock,uv).rgb,current.sample(rock,uv).rgb,p.surface.y);
    }
    #if defined(TAILFIN_LOCAL_HARBOR) || defined(TAILFIN_CAPTURE_ANCILLARY)
    struct HarborWaterUniforms {float4x4 projection;float4 state;};
    float3 harborEnvironment(float3 sky,float3 wp,float3 n,float shore,
                              constant HarborWaterUniforms &h,texture2d<float> reflections) {
        if(h.state.x<=.5f || wp.y>=24.f) return sky;
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float2 ripple=n.xz*clamp(shore*1.4f,30.f,250.f);
        const float4 q=h.projection*float4(wp.x+ripple.x,0.f,wp.z+ripple.y,1.f);
        const float2 ndc=q.xy/max(q.w,.01f),edge=abs(ndc);
        const float fade=(1.f-smoothstep(.87f,.995f,max(edge.x,edge.y)))*(1.f-smoothstep(5.f,24.f,wp.y));
        const float4 sight=reflections.sample(linear,ndc*float2(.5f,-.5f)+.5f,level(0.f));
        return mix(sky,sky*(1.f-sight.a)+sight.rgb,fade);
    }
    #endif

    #ifdef TAILFIN_CAPTURE_ANCILLARY
    #define CAPTURE_WATER_REFLECTIONS ,constant WaterCloudUniforms &mappedCloud [[buffer(3)]],constant HarborWaterUniforms &mappedHarbor [[buffer(4)]],texture3d<float> mappedNearField [[texture(7)]],texture3d<float> mappedFarField [[texture(8)]],texture3d<float> mappedNearLight [[texture(9)]],texture3d<float> mappedFarLight [[texture(10)]],texture2d<float> mappedHarborMap [[texture(11)]]
    #else
    #define CAPTURE_WATER_REFLECTIONS
    #endif
    #ifdef TAILFIN_LOCAL_OCEAN
    float3 coastNeighborhood(float2 xz,float span,constant Pose &p,texture2d<float> current,texture2d<float> previous) {
        const float r=span*p.grid.z;
        return .25f*(terrainImage(xz+float2(-r,-r),p,current,previous)+terrainImage(xz+float2(r,r),p,current,previous)
            +terrainImage(xz+float2(-r,r),p,current,previous)+terrainImage(xz+float2(r,-r),p,current,previous));
    }
    float admittedCoastalWet(Surface s,constant Pose &p,texture2d<float> current,texture2d<float> previous) {
        if(p.surface.x<=.5f || p.surface.w<=.5f || s.coastal.z>=.5f) return 0.f;
        constexpr sampler coverage(coord::normalized,address::clamp_to_edge,filter::linear);
        const float2 uv=((s.world.xz-p.grid.xy)/p.grid.z+0.5f)/p.grid.w;
        const float dry=mix(previous.sample(coverage,uv).a,current.sample(coverage,uv).a,p.surface.y);
        return (1.f-dry)*(1.f-smoothstep(9.f,38.f,s.coastal.x));
    }
    OceanOptics coastalOptics(Surface s,constant Pose &p,float3 photo,float slopeUp,
                        texture2d<float> current,texture2d<float> previous,thread float &mask,float sunlight=1.f,float measuredShore=-1.f) {
        const float footprint=max(.001f,max(length(dfdx(s.world.xz)),length(dfdy(s.world.xz))));
        const float tropical=p.waterWarm.w;
        const bool supplied=p.surface.x>.5f && s.coastal.z<.5f;
        const float3 original=supplied ? clamp(photo*float3(1.07f,1.035f,1.02f),0.f,1.f) : float3(.003f,.021f,.045f);
        const float3 reference=(supplied && tropical>0.f) ? coastNeighborhood(s.world.xz,16.f,p,current,previous) : original;
        const float2 evidence=supplied ? oceanCoast(s.coastal.x,s.coastal.y,original,reference,tropical):float2(0);
        float2 partition=s.coastal.z>.5f ? float2(1.f,0.f) : supplied ?
            oceanPartition(s.coastal.x,slopeUp,original,evidence,tropical) : float2(0);
        mask=partition.x;
        // Optional positive water evidence is independent of the spectral
        // test. Fade it above the upstream marine band; do not flood peaks.
        if(supplied && p.surface.w>.5f) {
            #ifdef TAILFIN_SHORE_SURVEY_TRUST
            if(measuredShore>=0.f) {
                partition=pairedShoreSurvey(s.coastal.x,slopeUp,evidence.x,measuredShore);
                mask=partition.x;
            } else
            #endif
            {
                const float admitted=measuredShore>=0.f ? measuredShore*(1.f-smoothstep(9.f,38.f,s.coastal.x))
                    : admittedCoastalWet(s,p,current,previous);
                mask=max(mask,admitted);
            }
        }
        if(mix(p.ocean.x,p.ocean.y,mask)<.5f) discard_fragment();
        if(mask<=.001f) return OceanOptics{};
        const float3 delta=p.eye.xyz-s.world;
        const float3 view=delta/max(length(delta),.001f);
        const float3 nearPhoto=supplied ? coastNeighborhood(s.world.xz,2.f,p,current,previous) : original;
        const float3 survey=supplied ? coastNeighborhood(s.world.xz,16.f,p,current,previous) : original;
        #ifdef TAILFIN_LIVE_OCEAN_PHASE
        const float3 receiver=liveOceanReceiver(s.world.xz,footprint,p.localOceanChart);
        #else
        const float3 receiver=float3(s.world.x,s.world.z,footprint);
        #endif
        // Only the private paired geometry adapter has zero bank and
        // unit weight everywhere in its finite grid. Do not use these
        // constants for the live surface map, exterior or water vote.
        #ifdef TAILFIN_INLET_MAPPED_WATER
        const float2 hi=p.grid.xy+p.grid.z*(p.grid.w-1.f);
        const bool inPair=supplied && p.surface.w>.5f &&
            all(s.world.xz>=p.grid.xy) && all(s.world.xz<=hi);
        #endif
        return oceanColor(receiver.xy,s.coastal.x,view,receiver.z,p.wind.z,p.ocean.z,p.ocean.w,partition.y,original,
                                    reference,nearPhoto,survey,tropical,p.sun.xyz,
                                    p.waterSun.xyz,p.waterHorizon.xyz,p.waterWarm.xyz,p.waterSky.xyz,
                                    #ifdef TAILFIN_INLET_MAPPED_WATER
                                    0.f,inPair ? 1.f:0.f,sunlight,inPair);
                                    #else
                                    0.f,0.f,sunlight);
                                    #endif

    }
    float3 shadeCoastal(Surface s,constant Pose &p,float3 land,float3 photo,float slopeUp,
                        texture2d<float> current,texture2d<float> previous,float sunlight=1.f,float measuredShore=-1.f) {
        float mask=0;
        const OceanOptics water=coastalOptics(s,p,photo,slopeUp,current,previous,mask,sunlight,measuredShore);
        return mask<=.001f ? land : mix(land,oceanComposite(water,water.sky),mask);
    }
    #ifdef TAILFIN_LOCAL_HARBOR
    fragment half4 hdrHarborLandscape(Surface s [[stage_in]],constant Pose &p [[buffer(0)]],
        constant HarborWaterUniforms &harborUniform [[buffer(4)]],
        texture2d<float> current [[texture(5)]],texture2d<float> previous [[texture(6)]],
        texture2d<float> harborMap [[texture(11)]] CLOUD_SURFACE_SHADOW_ARGS TERRAIN_AERIAL_ARGS) {
        float3 normal=normalize(cross(dfdx(s.world),dfdy(s.world)));
        normal*=normal.y<0 ? -1 : 1;
        const float light=.38f+.62f*max(0.f,dot(normal,p.sun.xyz)*p.sun.w)*CLOUD_DIRECT_SUN(float3(s.world.x,max(s.world.y,0.f),s.world.z));
        const float3 grass=mix(float3(.16,.29,.15),float3(.53,.48,.40),smoothstep(1600.f,2800.f,s.world.y));
        const float3 photo=p.surface.x>.5f && s.coastal.z<.5f ? terrainImage(s.world.xz,p,current,previous) : grass;
        float mask=0;
        const OceanOptics water=coastalOptics(s,p,photo,normal.y,current,previous,mask);
        if(mask<=.001f) return half4(half3(TERRAIN_AERIAL(photo*light,s)),1);
        const float3 sky=harborEnvironment(water.sky,s.world,water.normal,0.f,harborUniform,harborMap);
        return half4(half3(TERRAIN_AERIAL(mix(photo*light,oceanComposite(water,sky),mask),s)),1);
    }
    #endif
    #ifdef TAILFIN_WATER_REFLECTIONS
    fragment half4 hdrReflectiveLandscape(Surface s [[stage_in]],constant Pose &p [[buffer(0)]],
        constant WaterCloudUniforms &cloudUniform [[buffer(3)]],
        texture2d<float> current [[texture(5)]],texture2d<float> previous [[texture(6)]],
        texture3d<float> nearField [[texture(7)]],texture3d<float> farField [[texture(8)]],
        texture3d<float> nearLight [[texture(9)]],texture3d<float> farLight [[texture(10)]]
        #ifdef TAILFIN_LOCAL_HARBOR
        ,constant HarborWaterUniforms &harborUniform [[buffer(4)]],texture2d<float> harborMap [[texture(11)]]
        #endif
        CLOUD_SURFACE_SHADOW_ARGS TERRAIN_AERIAL_ARGS) {
        float3 normal=normalize(cross(dfdx(s.world),dfdy(s.world)));
        normal*=normal.y<0 ? -1 : 1;
        const float light=.38f+.62f*max(0.f,dot(normal,p.sun.xyz)*p.sun.w)*CLOUD_DIRECT_SUN(float3(s.world.x,max(s.world.y,0.f),s.world.z));
        const float3 grass=mix(float3(.16,.29,.15),float3(.53,.48,.40),smoothstep(1600.f,2800.f,s.world.y));
        const float3 photo=p.surface.x>.5f && s.coastal.z<.5f ? terrainImage(s.world.xz,p,current,previous) : grass;
        float mask=0;
        const OceanOptics water=coastalOptics(s,p,photo,normal.y,current,previous,mask);
        if(mask<=.001f) return half4(half3(TERRAIN_AERIAL(photo*light,s)),1);
        float3 sky=waterCloudReflection(s.world,water.ray,water.sky,cloudUniform,nearField,farField,nearLight,farLight);
        #ifdef TAILFIN_LOCAL_HARBOR
        sky=harborEnvironment(sky,s.world,water.normal,0.f,harborUniform,harborMap);
        #endif
        return half4(half3(TERRAIN_AERIAL(mix(photo*light,oceanComposite(water,sky),mask),s)),1);
    }
    #endif
    #endif
    #ifdef TAILFIN_CITY_SHADOWS
    #define CITY_SHADOW_ARGS ,constant CityShadowParams &cityAtlasState [[buffer(10)]],texture2d<float> cityAtlas [[texture(15)]]
    #define CITY_SUN cityShadowAmount(s.world,cityAtlasState,cityAtlas)
    #else
    #define CITY_SHADOW_ARGS
    #define CITY_SUN 1.f
    #endif
    #ifdef TAILFIN_DIRECTOR_PACKED_THERMAL
    #define PACKED_THERMAL_SHADING(col) resolvedThermalBasin(col,packedThermalPhoto,s.world,p.eye.xyz,p.sun.y,shadow,packedThermalFootprint,p.wind.z,biomeSky)
    #else
    #define PACKED_THERMAL_SHADING(col) (col)
    #endif
    fragment half4 hdrLandscape(Surface s [[stage_in]],constant Pose &p [[buffer(0)]],
                                texture2d<float> current [[texture(5)]],texture2d<float> previous [[texture(6)]] CASCADE_ARGS NIGHT_ARGS CITY_SHADOW_ARGS CLOUD_SURFACE_SHADOW_ARGS TERRAIN_HORIZON_ARGS TERRAIN_BIOME_ARGS PACKED_FT CAPTURE_ANCILLARY CAPTURE_WATER_REFLECTIONS LIVE_PAIRED_REFLECTION_ARGS TERRAIN_AERIAL_ARGS PAIRED_WATER_SUN_ARGS PAIRED_PHOTO_ARGS PAIRED_TERRAIN_NORMAL_ARGS PAIRED_SHORE_ARGS LIVE_PHOTO_MIP_ARGS LIVE_WATER_FLASH_ARGS FIXED_PHOTO_MIP_ARGS PAIRED_LAND_FLASH_ARGS FIXED_NORMAL_ARGS POLAR_WATER_INPUTS POLAR_NORMAL_ARGS POLAR_LAND_ARGS POLAR_WATER_CLOUD_ARGS POLAR_PACKED_FAR_PHASE ALPINE_PHOTO_ARGS ALPINE_MATERIAL_ARGS ALPINE_WATER_ARGS ALPINE_NIGHT_ARGS STRICT_DRY_ARGS STRICT_DRY_AERIAL_ARGS
    #ifdef TAILFIN_STRICT_DRY_PHOTO
                                ,texture2d<float> strictDryPhoto [[texture(29)]]
    #endif
                                ) {
        #ifdef TAILFIN_SCENERY_FAR
        // The existing 0.08 m reversed-Z near depth remains compatible with
        // cloud depth reconstruction. Only physical ground uses the far clip.
        if(dot(s.world-p.eye.xyz,p.forward.xyz)>TAILFIN_SCENERY_FAR) discard_fragment();
        #endif
        #if defined(TAILFIN_TERRAIN_CLIPMAP) && !defined(TAILFIN_OUTER_SKIRT)
        if(outsideClipmapData(s.world.xz,p)) discard_fragment();
        #endif
        float3 normal=normalize(cross(dfdx(s.world),dfdy(s.world)));
        normal*=normal.y<0 ? -1 : 1;
        #ifdef TAILFIN_TIER_GEOMETRIC_BUMP
        const float3 tierGeometryNormal=normal;
        #endif
        float materialHeight=s.world.y;
        #ifdef TAILFIN_PACKED_DEM
        const float4 packed=packedTerrain(s.world.xz,float4(p.grid.xy,1.f/(p.grid.z*(p.grid.w-1.f)),1.f),
            rings.mid,rings.detail,farDEM,midDEM,detailDEM);
        normal=normalize(float3(packed.y,sqrt(max(1.f-packed.y*packed.y-packed.z*packed.z,.02f)),packed.z));
        materialHeight=packed.x;
        #endif
        #ifdef TAILFIN_FIXED_MACRO_NORMALS
        // Blend the quantized X/Z channels in the source order, not
        // triangle derivative slopes or gradients of the feather weights.
        const float4 fixedSlope=packedTerrain(s.world.xz,float4(p.grid.xy,1.f/(p.grid.z*(p.grid.w-1.f)),1.f),
            rings.mid,rings.detail,fixedNormalFar,fixedNormalMid,fixedNormalDetail);
        normal=normalize(float3(fixedSlope.y,sqrt(max(1.f-fixedSlope.y*fixedSlope.y-fixedSlope.z*fixedSlope.z,.02f)),fixedSlope.z));
        // Material height and all vertices remain the admitted original grid.
        #endif

        #if defined(TAILFIN_PACKED_DEM) && (defined(TAILFIN_CAPTURE_ANCILLARY) || defined(TAILFIN_DIRECTOR_PACKED_TERRAIN_SUN))
        const float terrainSun=packedMidTerrainSun(s.world.xz,p.sun.xyz,rings.mid,midDEM);
        #else
        const float terrainSun=TERRAIN_DIRECT_SUN(s.world.xz,p.sun.xyz);
        #endif
        #if defined(TAILFIN_PACKED_DEM) && (defined(TAILFIN_CAPTURE_ANCILLARY) || defined(TAILFIN_DIRECTOR_PACKED_TERRAIN_SUN) || defined(TAILFIN_DIRECTOR_PACKED_CLOUD_SHADOW))
        const float shadow=clamp(CLOUD_DIRECT_SUN(float3(s.world.x,max(materialHeight,0.f),s.world.z)),.24f,1.f)
            *terrainSun*CITY_SUN;
        #else
        const float shadow=CITY_SUN*CLOUD_DIRECT_SUN(float3(s.world.x,max(s.world.y,0.f),s.world.z))*terrainSun;
        #endif
        // Only diffuse land light uses the source macro normal. Preserve
        // geometric slope, water partition/sun, and actual geometry.
        #if defined(TAILFIN_POLAR_NORMALS)
        const float2 mapXZ=s.world.xz;
        const float4 polarBounds=float4(p.grid.xy,1.f/(p.grid.z*(p.grid.w-1.f)),p.grid.w);
        const float2 centered=abs((mapXZ-polarBounds.xy)*polarBounds.z-.5f)*2.f;
        const float baseWeight=1.f-smoothstep(.76f,.96f,mix(max(centered.x,centered.y),length(centered),.65f));
        const float2 farSlope=polarPackedSlope(polarNormalFar,mapXZ,polarBounds,.0005f)*baseWeight;
        const float2 midSlope=polarPackedSlope(polarNormalMid,mapXZ,rings.mid,.0008f);
        const float2 nearSlope=polarPackedSlope(polarNormalNear,mapXZ,rings.detail,.0008f);
        const float2 polarSlope=mix(mix(farSlope,midSlope,ringWeight(mapXZ,rings.mid)),
                                    nearSlope,ringWeight(mapXZ,rings.detail));
        const float3 landNormal=polarMacroNormal(polarSlope);
        #elif defined(TAILFIN_LIVE_PAIRED_TERRAIN_NORMALS) && !defined(TAILFIN_LIVE_LAND_WITHOUT_NORMALS)
        const float3 landNormal=p.surface.x>.5f && p.ocean.x>.5f && s.coastal.z<.5f ?
            livePairedMacroNormal(s.world.xz,p.grid,pairedNormalElevations,previousPairedNormalElevations,p.surface.y):normal;
        #elif defined(TAILFIN_PAIRED_TERRAIN_NORMALS) && !defined(TAILFIN_LIVE_LAND_WITHOUT_NORMALS)
        const float3 landNormal=pairedTerrainMacroNormal(s.world.xz,p.grid,pairedNormalElevations);
        #else
        const float3 landNormal=normal;
        #endif
        #ifdef TAILFIN_POLAR_TERRAIN_SUN
        const float polarLandSun=polarPackedTerrainSun(s.world.xz,p.sun.xyz,rings.mid,
                                                     ringWeight(s.world.xz,rings.mid),polarNormalMid);
        float light=.38f+.62f*max(0.0f,dot(landNormal,p.sun.xyz)*p.sun.w)*shadow*polarLandSun;
        #else
        float light=.38f+.62f*max(0.0f,dot(landNormal,p.sun.xyz)*p.sun.w)*shadow;
        #endif
        float3 grass=mix(float3(.16,.29,.15),float3(.53,.48,.40),smoothstep(1600.0f,2800.0f,s.world.y));
        float3 photo=p.surface.x>0.5f && s.coastal.z<.5f ? terrainImage(s.world.xz,p,current,previous) : grass;
        #ifdef TAILFIN_TERRAIN_CASCADES
        photo=ringColor(s.world.xz,photo,rings,middleColor,fineColor);
        #endif
        // Water classification and its color keep their original paired RGB/alpha.
        const float3 lowLandPhoto=RESOLVE_PAIRED_PHOTO(photo,s.world.xz,p.grid);
        #if defined(TAILFIN_ALPINE_PHOTO) && !defined(TAILFIN_ALPINE_MATERIAL)
        const float3 resolvedPhoto=alpineLandPhoto(lowLandPhoto,s.world.xz,length(p.eye.xyz-s.world),
            float4(p.grid.xy,1.f/(p.grid.z*(p.grid.w-1.f)),1.f),rings.mid,rings.detail,
            alpineFarPhoto,alpineMidPhoto,alpineNearPhoto);
        const float3 landPhoto=p.surface.x>.5f && s.coastal.z<.5f ? resolvedPhoto:lowLandPhoto;
        #else
        const float3 landPhoto=lowLandPhoto;
        #endif
        float3 land=landPhoto*light;
        #ifdef TAILFIN_STRICT_DRY_MATERIAL
        // Evaluate all derivative-based terms coherently before per-fragment admission.
        const float2 dryUV=((s.world.xz-p.grid.xy)/p.grid.z+.5f)/p.grid.w;
        #ifdef TAILFIN_STRICT_DRY_OPENING_PHOTO
        const float2 openingPhotoUV=(s.world.xz-p.grid.xy)/(p.grid.z*(p.grid.w-1.f));
        const TerrainImageTaps dryTap=terrainAtlasTaps(openingPhotoUV,320.f,strictDryPhoto);
        #else
        #ifdef TAILFIN_STRICT_DRY_PHOTO
        const TerrainImageTaps dryTap=terrainAtlasTaps(dryUV,p.grid.w,strictDryPhoto);
        #else
        const TerrainImageTaps dryTap=terrainTaps(dryUV,p.grid.w,current,current,1.f);
        #endif
        #endif
        const float dryDistance=length(s.world-p.eye.xyz);
        const float3 dryReflectance=dryTap.center*(1.f+dryTap.detail*pairedLandSharpWeight(dryDistance));
        const float dryHeight=pairedWetHeight(s.world.xz,p.grid,pairedWetElevations);
        const float3 dryMacro=pairedTerrainMacroNormal(s.world.xz,p.grid,pairedWetElevations);
        const float drySun=pairedWetTerrainSun(s.world.xz,p.sun.xyz,p.grid,pairedWetElevations);
        // Height only limits the existing elevated material. It never proves land.
        const bool dryAdmitted=p.surface.x>.5f && p.ocean.x>.5f && s.coastal.z<.5f && dryHeight>=38.f
            && strictDryPositive(s.world.xz,p.grid,strictDryMask);
        #ifdef TAILFIN_STRICT_DRY_CLOUD
        const float directDrySun=dryAdmitted ? drySun*cloudSurfaceSun(float3(s.world.x,max(dryHeight,0.f),s.world.z),
            cloudReceiver,receiverNear,receiverFar):drySun;
        #else
        const float directDrySun=drySun;
        #endif
        const float3 dryLand=biomeLand(s.world,dryHeight,dryReflectance,dryMacro,p.eye.xyz,p.up.xyz,p.sun.xyz,
            strictDrySky.horizon.w,p.ocean.w,directDrySun,clamp(dryTap.grad,-.26f,.26f),float4(0.f),strictDrySky,normal);
        if(dryAdmitted) {
            land=dryLand;
            #ifdef TAILFIN_STRICT_DRY_AERIAL
            // The broad aerial macro is disabled in this specialization.
            // Transport the admitted material once; never haze wet or unknown.
            land=terrainAerial(land,s.world,strictDryAir,s.coastal.z);
            #endif
        }
        #endif
        #ifdef TAILFIN_ALPINE_MATERIAL
        const float2 site=s.world.xz;
        const float4 base=float4(p.grid.xy,1.f/(p.grid.z*(p.grid.w-1.f)),1.f);
        const AlpinePhotoInputs inputs=alpineRawPhoto(site,length(p.eye.xyz-s.world),base,rings.mid,rings.detail,
            alpineFarPhoto,alpineMidPhoto,alpineNearPhoto);
        const float4 authored=alpineOriginalLandDEM(site,base,rings.mid,rings.detail,alpineFarDEM,alpineMidDEM,alpineNearDEM);
        const float3 macro=alpineOriginalMacroNormal(authored);
        const float direct=clamp(CLOUD_DIRECT_SUN(float3(site.x,max(authored.x,0.f),site.y)),.24f,1.f)*
            packedMidTerrainSun(site,p.sun.xyz,rings.mid,alpineMidDEM);
        float4 alpineWet=float4(0.f);
        #if defined(TAILFIN_ALPINE_MAPPED_WATER) || defined(TAILFIN_ALPINE_INFERRED_WATER) || defined(TAILFIN_ALPINE_UNMAPPED_NIGHT)
        const float distance=length(p.eye.xyz-s.world);
        const float footprint=max(length(dfdx(site)),length(dfdy(site)));
        const float3 raw=clamp(inputs.sharpened*float3(1.07f,1.035f,1.02f),0.f,1.f);
        const float3 rgb=mix(raw,float3(dot(raw,float3(.2126f,.7152f,.0722f))),.26f);
        const float slope=clamp(macro.y,0.f,1.f);
        const bool actualPair=p.surface.x>.5f && s.coastal.z<.5f;
        #ifdef TAILFIN_ALPINE_MAPPED_WATER
        float bank;
        const float4 mapped=alpineMapSample(site,alpineMap,alpineMasks,-1.f,bank);
        #else
        // No surveyed tile: exact zero trust and no bridge/bank features.
        const float bank=0.f;
        const float4 mapped=float4(0.f);
        #endif
        #if defined(TAILFIN_ALPINE_MAPPED_WATER) || defined(TAILFIN_ALPINE_INFERRED_WATER)
        const float luma=dot(rgb,float3(.2126f,.7152f,.0722f));
        const float hi=max(rgb.x,max(rgb.y,rgb.z)),lo=min(rgb.x,min(rgb.y,rgb.z));
        const float ridge=1.f-abs(2.f*tbNoise(site*.026f+float2(-7.3f,5.9f))-1.f);
        const float snow=smoothstep(.24f,.52f,luma)*(1.f-smoothstep(.14f,.36f,(hi-lo)/max(hi,.005f)))
            *smoothstep(820.f,1520.f,authored.x)*(1.f-(1.f-smoothstep(.42f,.68f,slope))
            *smoothstep(.42f,.76f,ridge)*(1.f-smoothstep(22000.f,88000.f,distance))*.62f);
        const bool mappedPair=actualPair && inputs.farMask>.999f && mapped.a>.001f;
        #ifdef TAILFIN_ALPINE_INFERRED_WATER
        const bool inferredPair=actualPair && alpineInferredSupport(inputs.farMask,inputs.midMask,p.ocean.x,
            (site-base.xy)*base.z,(site-rings.mid.xy)*rings.mid.z);
        #else
        const bool inferredPair=false;
        #endif
        const bool alpineOpticalPair=mappedPair || inferredPair;
        if(alpineOpticalPair) alpineWet=captureWaterClass(authored,raw,inputs.reference,inputs.farMask,0.f,
            slope,snow,mapped,inputs.midMask);
        #else
        const bool mappedPair=false;
        #endif
        #endif
        const float3 styled=biomeLand(s.world,authored.x,inputs.sharpened,macro,p.eye.xyz,p.up.xyz,p.sun.xyz,
            0.f,p.ocean.w,direct,inputs.gradient,alpineWet,alpineLandSky,tierGeometryNormal);
        if(p.surface.x>.5f && s.coastal.z<.5f) land=mix(land,styled,inputs.farMask);
        #ifdef TAILFIN_ALPINE_NIGHT_EMISSION
        const float2 nightUV=site*alpineNightView.z+alpineNightView.xy;
        #ifdef TAILFIN_ALPINE_UNMAPPED_NIGHT
        const bool alphaPair=actualPair && alpineNightAtlasSupport(inputs.farMask,inputs.midMask,p.ocean.x,
            (site-base.xy)*base.z,(site-rings.mid.xy)*rings.mid.z);
        #else
        const bool alphaPair=false;
        #endif
        if((mappedPair || alphaPair) && alpineNightView.w>.5f && p.sun.y<.025f && all(nightUV>=0.f) && all(nightUV<=1.f)) {
            float4 receiver=float4(0.f),network=float4(0.f);
            #ifdef TAILFIN_ALPINE_MAPPED_WATER
            if(mappedPair) {
                float unusedBank;
                receiver=mapped;
                network=alpineMapSampleLevel(site,alpineMap,alpineMasks,5.2f,unusedBank);
            }
            #endif
            constexpr sampler radianceTap(coord::normalized,address::clamp_to_edge,filter::linear);
            const float radiance=alpineNightAlpha.sample(radianceTap,nightUV,level(0.f)).r;
            land+=alpineGroundLamps(site,rgb,inputs.gradient,slope,p.sun.y,footprint,receiver,network,radiance);
        }
        #endif
        #if defined(TAILFIN_ALPINE_MAPPED_WATER) || defined(TAILFIN_ALPINE_INFERRED_WATER)
        if(alpineOpticalPair) {
            if(mix(p.ocean.x,p.ocean.y,alpineWet.z)<.5f) discard_fragment();
            if(alpineWet.z>.001f) {
                constexpr sampler waterTap(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
                const float2 uv=clamp((site-rings.mid.xy)*rings.mid.z,.0008f,.9992f);
                const float3 ref=inputs.reference;
                const float3 nearRef=mix(ref,alpineMidPhoto.sample(waterTap,uv,level(1.8f)).rgb,inputs.midMask);
                const float3 survey=mix(ref,alpineMidPhoto.sample(waterTap,uv,level(5.05f)).rgb,inputs.midMask);
                const float3 view=(p.eye.xyz-s.world)/max(distance,.001f);
                const OceanOptics water=oceanColor(site+p.cloudOrigin.xy,authored.x,view,max(.001f,footprint),p.wind.z,p.ocean.z,p.ocean.w,
                    alpineWet.x,raw,ref,nearRef,survey,0.f,p.sun.xyz,alpineLandSky.sun.xyz,alpineLandSky.horizon.xyz,
                    p.waterWarm.xyz,alpineLandSky.sky.xyz,bank,mapped.a,direct,true);
                const float3 bolt=s.world-alpineLandSky.flash.xyz;
                const float flash=alpineLandSky.flash.w/(1.f+dot(bolt,bolt)/40000000.f);
                #ifdef TAILFIN_ALPINE_WATER_CLOUDS
                const float3 alpineReflectance=waterCloudReflection(s.world,water.ray,water.sky,liveWaterCloud,
                    liveNearField,liveFarField,liveNearLight,liveFarLight);
                #else
                const float3 alpineReflectance=water.sky;
                #endif
                float3 waterColor=oceanComposite(water,alpineReflectance)+oceanSRGB(float3(182,214,255)/255.f)*flash*(water.fresnel*.65f+.04f);
                #ifdef TAILFIN_ALPINE_MAPPED_WATER
                if(mappedPair && p.sun.y>.08f) {
                    float unused;
                    const float4 cast=alpineMapSampleLevel(site+p.sun.xz*(41.f/p.sun.y),alpineMap,alpineMasks,.68f,unused);
                    waterColor*=1.f-cast.b*cast.a*cast.r*direct*.38f;
                }
                #endif
                #ifdef TAILFIN_ALPINE_NIGHT_SHORE
                if(mappedPair) waterColor+=alpineNightWater(site,view,p.sun.y,uv,rings.mid.z,inputs.midMask,
                    alpineNightView,alpineNightAlpha,alpineMidPhoto ALPINE_SHORE_VECTOR_ARGS);
                #if defined(TAILFIN_ALPINE_UNMAPPED_NIGHT) && defined(TAILFIN_ALPINE_INFERRED_WATER)
                else if(alphaPair && inferredPair) waterColor+=alpineNightWater(site,view,p.sun.y,uv,rings.mid.z,inputs.midMask,
                    alpineNightView,alpineNightAlpha,alpineMidPhoto ALPINE_SHORE_VECTOR_ARGS);
                #endif
                #endif
                land=mix(land,waterColor,alpineWet.z);
            }
        } else if(p.ocean.x<.5f) {
            // Unclassified fragments cannot write apparent wet-only color or depth.
            discard_fragment();
        }
        #endif
        #endif
        #ifdef TAILFIN_POLAR_LAND_MATERIAL
        const float polarMidWeight=ringWeight(mapXZ,rings.mid),polarNearWeight=ringWeight(mapXZ,rings.detail);
        const float3 blendWeight=float3(baseWeight,polarMidWeight,polarNearWeight);
        const float2 farUV=clamp((mapXZ-polarBounds.xy)*polarBounds.z,.0005f,.9995f);
        const float2 midUV=ringUV(mapXZ,rings.mid),nearUV=ringUV(mapXZ,rings.detail);
        const TerrainImageTaps farTap=terrainTaps(farUV,float(current.get_width()),current,current,1.f);
        const TerrainImageTaps midTap=terrainTaps(midUV,float(middleColor.get_width()),middleColor,middleColor,1.f);
        const TerrainImageTaps nearTap=terrainTaps(nearUV,float(fineColor.get_width()),fineColor,fineColor,1.f);
        const PolarLandInput polar=polarLandInput(farTap,midTap,nearTap,blendWeight,length(p.eye.xyz-s.world));
        #ifdef TAILFIN_POLAR_PACKED_FAR
        // Same original far shelf and bounds as the admitted vertex tuple.
        const float farH=polarPackedFarHeight(mapXZ,p.grid,polarNormalFar,polarShelfPhase);
        #else
        const float farH=polarLandHeight(polarNormalFar,farUV);
        #endif
        const float midH=polarLandHeight(polarNormalMid,midUV);
        const float nearH=polarLandHeight(polarNormalNear,nearUV);
        const float polarHeight=mix(mix(farH,midH,polarMidWeight),nearH,polarNearWeight);
        const float polarTransmission=clamp(CLOUD_DIRECT_SUN(float3(mapXZ.x,max(polarHeight,0.f),mapXZ.y)),.24f,1.f)*polarLandSun;
        // No mapped class or wet proxy is admitted in this interior-only factor.
        const float3 originalLand=biomeLand(s.world,polarHeight,polar.photo,landNormal,p.eye.xyz,p.up.xyz,
            p.sun.xyz,0.f,p.ocean.w,polarTransmission,polar.gradient,float4(0.f),polarLandSky,tierGeometryNormal);
        land=mix(land,originalLand,baseWeight);
        #endif
        #ifdef TAILFIN_PAIRED_LAND_LIGHT
        const float2 photoUV=((s.world.xz-p.grid.xy)/p.grid.z+.5f)/p.grid.w;
        // Compute the derivative path before selection; neighboring water or
        // ambiguous shore must not alter land gradients.
        #ifdef TAILFIN_LIVE_PAIRED_PHOTO_MIPS
        const TerrainImageTaps tap=terrainPairedMipTaps(photoUV,p.grid.w,currentPhotoMip,previousPhotoMip,p.surface.y);
        #else
        const TerrainImageTaps tap=terrainTaps(photoUV,p.grid.w,current,previous,p.surface.y);
        #endif
        const float distance=length(s.world-p.eye.xyz);
        const float3 pairedLandReflectance=tap.center*(1.f+tap.detail*pairedLandSharpWeight(distance));
        #ifdef TAILFIN_LIVE_PAIRED_LAND_LIGHT
        const float3 macro=livePairedMacroNormal(s.world.xz,p.grid,pairedNormalElevations,previousPairedNormalElevations,p.surface.y);
        const float groundHeight=livePairedHeight(s.world.xz,p.grid,pairedNormalElevations,previousPairedNormalElevations,p.surface.y);
        const float horizonSun=livePairedTerrainSun(s.world.xz,p.sun.xyz,p.grid,pairedNormalElevations,previousPairedNormalElevations,p.surface.y);
        #else
        const float3 macro=pairedTerrainMacroNormal(s.world.xz,p.grid,pairedWetElevations);
        const float groundHeight=pairedWetHeight(s.world.xz,p.grid,pairedWetElevations);
        const float horizonSun=pairedWetTerrainSun(s.world.xz,p.sun.xyz,p.grid,pairedWetElevations);
        #endif
        #ifdef TAILFIN_HELD_DIRECT_SUN
        const float solar=horizonSun*clamp(CLOUD_DIRECT_SUN(float3(s.world.x,max(groundHeight,0.f),s.world.z)),.24f,1.f);
        #else
        const float solar=horizonSun*CLOUD_DIRECT_SUN(float3(s.world.x,max(groundHeight,0.f),s.world.z));
        #endif
        const TerrainBiomeUniform pairedPalette={p.waterSun,p.waterSky,p.waterHorizon,PAIRED_LAND_FLASH_VALUE,float4(0)};
        #if defined(TAILFIN_INLET_CONTINUOUS_LAND) || defined(TAILFIN_INLET_GRID_VOTE)
        const float2 inletMax=p.grid.xy+p.grid.z*(p.grid.w-1.f);
        const bool inletInterior=p.surface.x>.5f && p.surface.w>.5f && s.coastal.z<.5f &&
            all(s.world.xz>=p.grid.xy) && all(s.world.xz<=inletMax);
        #endif
        #ifdef TAILFIN_INLET_GRID_VOTE
        constexpr sampler pairImage(coord::normalized,address::clamp_to_edge,filter::linear);
        const float noPositiveWater=current.sample(pairImage,photoUV,level(0.f)).a;
        // Original finite adapter: mapped weight is 1 inside the square,
        // 0 outside. "Dry" is only this adapter's complement of alpha.
        const float3 inletSat=clamp(pairedLandReflectance*float3(1.07f,1.035f,1.02f),0.f,1.f);
        const float spectralSea=oceanCoast(groundHeight,smoothstep(-1.f,1.f,groundHeight),inletSat,tap.center,0.f).x;
        const float2 inletVote=pairedShoreSurvey(groundHeight,macro.y,spectralSea,1.f-noPositiveWater);
        const float4 inletClasses=float4(inletInterior ? inletVote.y:0.f,0.f,0.f,0.f);
        #endif
        #ifdef TAILFIN_LIVE_PAIRED_LAND_LIGHT
        const float landTropical=p.waterHorizon.w;
        #else
        const float landTropical=0.f;
        #endif
        const float3 litLand=biomeLand(s.world,groundHeight,pairedLandReflectance,macro,p.eye.xyz,p.up.xyz,p.sun.xyz,
        #ifdef TAILFIN_INLET_GRID_VOTE
            0.f,p.ocean.w,solar,clamp(tap.grad,-.26f,.26f),inletClasses,pairedPalette,normal);
        #else
            landTropical,p.ocean.w,solar,clamp(tap.grad,-.26f,.26f),float4(0),pairedPalette,normal
        #ifdef TAILFIN_RIDGE_PHOTO_LAND_MATERIAL
            ,landPhoto
        #endif
            );
        constexpr sampler pairImage(coord::normalized,address::clamp_to_edge,filter::linear);
        const float noPositiveWater=current.sample(pairImage,photoUV,level(0.f)).a;
        #endif
        // SCL-derived alpha only proves positive water; absence alone is
        // not proof of dry land. Exclude ambiguous/low shores from the arm.
        #ifdef TAILFIN_LIVE_PAIRED_LAND_LIGHT
        const bool previousDry=previous.sample(pairImage,photoUV,level(0.f)).a>=.9999f;
        if(p.surface.x>.5f && p.surface.w>.5f && p.ocean.x>.5f && s.coastal.z<.5f)
            land=mix(land,litLand,livePairedLandWeight(groundHeight,previousDry,noPositiveWater>=.9999f,p.surface.y));
        #elif defined(TAILFIN_INLET_CONTINUOUS_LAND)
        // Shade the underlying material before compositing water. A DEM
        // threshold here creates a visible sawtooth above the coast.
        if(inletInterior) land=litLand;
        #else
        if(p.surface.x>.5f && p.surface.w>.5f && s.coastal.z<.5f && groundHeight>=38.f && noPositiveWater>=.9999f) land=litLand;
        #endif
        #endif
        float3 capturePhoto=photo;float2 captureGrad=float2(0);
        float4 waterClass=float4(0);float captureMidWeight=0.f;bool shadedMappedWater=false;
        #ifdef TAILFIN_DIRECTOR_PACKED_THERMAL
        float3 packedThermalPhoto=float3(0);
        float packedThermalFootprint=17.f;
        #endif
        float3 mappedWaterColor=float3(0);
        #ifdef TAILFIN_TERRAIN_BIOME
        if(p.surface.x>.5f && s.coastal.z<.5f) {
            const float distance=length(s.world-p.eye.xyz);
            const float2 uv=((s.world.xz-p.grid.xy)/p.grid.z+.5f)/p.grid.w;
            const bool atlas=biomeSky.horizon.w>.5f;
            const float2 uvAtlas=(s.world.xz-p.grid.xy)/(p.grid.z*(p.grid.w-1.f));
            #ifdef TAILFIN_FIXED_PHOTO_MIPS
            const TerrainImageTaps far=terrainAtlasTaps(uv,p.grid.w,fixedFarPhoto);
            #else
            const TerrainImageTaps far=atlas ? terrainAtlasTaps(clamp(uvAtlas,.0005f,.9995f),2048.f,baseAtlas)
                : terrainTaps(uv,p.grid.w,current,previous,p.surface.y);
            #endif
            float3 sharpened=far.center*(1.f+far.detail*.6f*(1.f-smoothstep(42000.f,115000.f,distance)));
            float baseWeight=1.f;
            if(atlas) {
                const float2 box=2.f*abs(uvAtlas-.5f);
                baseWeight=1.f-smoothstep(.76f,.96f,mix(max(box.x,box.y),length(box),.65f));
                sharpened=mix(terrainOuterTint(baseAtlas,s.world.xz),sharpened,baseWeight);
            }
            float2 slopeColor=far.grad*.65f*baseWeight;
            float wMid=0.f,wDetail=0.f;
            #ifdef TAILFIN_TERRAIN_CASCADES
            wMid=ringWeight(s.world.xz,rings.mid);wDetail=ringWeight(s.world.xz,rings.detail);
            const bool hasFineAtlas=biomeSky.horizon.w>1.5f;
            #ifdef TAILFIN_FIXED_PHOTO_MIPS
            // Compute all tap gradients before the pixel-varying ring weight.
            const float2 fixedMidUV=(ringUV(s.world.xz,rings.mid)*(rings.mid.w-1.f)+.5f)/rings.mid.w;
            const float2 fixedDetailUV=(ringUV(s.world.xz,rings.detail)*(rings.detail.w-1.f)+.5f)/rings.detail.w;
            const TerrainImageTaps fixedMid=terrainAtlasTaps(fixedMidUV,rings.mid.w,fixedMidPhoto);
            const TerrainImageTaps fixedDetail=terrainAtlasTaps(fixedDetailUV,rings.detail.w,fixedDetailPhoto);
            #else
            TerrainImageTaps midMip={},detailMip={};
            if(hasFineAtlas) {
                const float2 midUV=clamp((s.world.xz-rings.mid.xy)*rings.mid.z,.0008f,.9992f);
                const float2 detailUV=clamp((s.world.xz-rings.detail.xy)*rings.detail.z,.0008f,.9992f);
                midMip=terrainAtlasTaps(midUV,4096.f,atlasMid);
                detailMip=terrainAtlasTaps(detailUV,4096.f,atlasDetail);
            }
            #endif
            if(wMid>0.f) {
                #ifdef TAILFIN_FIXED_PHOTO_MIPS
                const TerrainImageTaps mid=fixedMid;
                #else
                const float2 midUV=(ringUV(s.world.xz,rings.mid)*(rings.mid.w-1.f)+.5f)/rings.mid.w;
                const TerrainImageTaps mid=hasFineAtlas ? midMip:terrainTaps(midUV,rings.mid.w,middleColor,middleColor,1.f);
                #endif
                sharpened=mix(sharpened,mid.center*(1.f+mid.detail*.9f*(1.f-smoothstep(24000.f,78000.f,distance))),wMid);
                slopeColor=mix(slopeColor,mid.grad*.82f,wMid);
            }
            if(wDetail>0.f) {
                #ifdef TAILFIN_FIXED_PHOTO_MIPS
                const TerrainImageTaps detail=fixedDetail;
                #else
                const float2 detailUV=(ringUV(s.world.xz,rings.detail)*(rings.detail.w-1.f)+.5f)/rings.detail.w;
                const TerrainImageTaps detail=hasFineAtlas ? detailMip:terrainTaps(detailUV,rings.detail.w,fineColor,fineColor,1.f);
                #endif
                sharpened=mix(sharpened,detail.center*(1.f+detail.detail*(1.f-smoothstep(16000.f,48000.f,distance))),wDetail);
                slopeColor=mix(slopeColor,detail.grad,wDetail);
            }
            #endif
            const float2 satSlope=clamp(slopeColor*max(.45f*baseWeight,max(wMid,wDetail)),-.26f,.26f);
            capturePhoto=clamp(sharpened*float3(1.07,1.035,1.02),0.f,1.f);captureGrad=satSlope;
            #ifdef TAILFIN_CAPTURE_ANCILLARY
            const float tropical=1.f-smoothstep(24.f,36.f,abs(captureMap.geography.x));
            const float3 rgb=mix(capturePhoto,float3(dot(capturePhoto,float3(.2126f,.7152f,.0722f))),mix(.26f,.12f,tropical));
            const float rgbLo=min(rgb.x,min(rgb.y,rgb.z)),rgbHi=max(rgb.x,max(rgb.y,rgb.z));
            const float slope=clamp(normal.y,0.f,1.f),ridge=1.f-abs(tbNoise(s.world.xz*.026f+float2(-7.3,5.9))*2.f-1.f);
            const float rawSnow=smoothstep(.24f,.52f,dot(rgb,float3(.2126f,.7152f,.0722f)))
                *(1.f-smoothstep(.14f,.36f,(rgbHi-rgbLo)/max(rgbHi,.005f)))*smoothstep(820.f,1520.f,materialHeight);
            const float snow=rawSnow*(1.f-(1.f-smoothstep(.42f,.68f,slope))*smoothstep(.42f,.76f,ridge)
                *(1.f-smoothstep(22000.f,88000.f,distance))*.62f);
            float mappedBank;
            const float4 mapped=captureMaskWithBank(s.world.xz,captureMap,captureMasks,-1.f,mappedBank);
            waterClass=captureWaterClass(packed,capturePhoto,far.center,baseWeight,tropical,slope,snow,mapped,wMid);
            captureMidWeight=wMid;
            #else
            const float tropical=p.waterHorizon.w;
            #endif
            land=biomeLand(s.world,materialHeight,sharpened,normal,p.eye.xyz,p.up.xyz,p.sun.xyz,tropical,p.ocean.w,shadow,satSlope,waterClass,biomeSky
            #ifdef TAILFIN_TIER_GEOMETRIC_BUMP
                ,tierGeometryNormal
            #endif
            );
            const float footprint=max(length(dfdx(s.world.xz)),length(dfdy(s.world.xz)));
            #ifdef TAILFIN_DIRECTOR_PACKED_THERMAL
            packedThermalPhoto=capturePhoto;
            packedThermalFootprint=footprint;
            #endif
            #if defined(TAILFIN_CAPTURE_ANCILLARY) && !defined(TAILFIN_LOCAL_OCEAN)
            const float2 oceanUV=(s.world.xz-rings.mid.xy)*rings.mid.z;
            const bool surveyedEnvelope=wMid>.001f && mapped.a>.001f && all(oceanUV>=0.f) && all(oceanUV<=1.f);
            #ifdef TAILFIN_DIRECTOR_PACKED_SPECTRAL_WATER
            const bool heldSpectral=packedSpectralSupport(baseWeight,uvAtlas);
            #else
            const bool heldSpectral=false;
            #endif
            if(hasFineAtlas && atlas && (surveyedEnvelope || heldSpectral)) {
                if(mix(p.ocean.x,p.ocean.y,waterClass.z)<.5f) discard_fragment();
                if(waterClass.z>.001f) {
                    constexpr sampler waterTap(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
                    const float2 uvMid=clamp(oceanUV,.0008f,.9992f);
                    const float3 nearReference=mix(far.center,atlasMid.sample(waterTap,uvMid,level(1.8f)).rgb,wMid);
                    const float3 survey=mix(far.center,atlasMid.sample(waterTap,uvMid,level(5.05f)).rgb,wMid);
                    const float3 view=(p.eye.xyz-s.world)/max(distance,.001f);
                    const float sunTransmission=clamp(CLOUD_DIRECT_SUN(float3(s.world.x,max(materialHeight,0.f),s.world.z)),.24f,1.f)
                        *terrainSun*CITY_SUN;
                    const OceanOptics water=oceanColor(s.world.xz+p.cloudOrigin.xy,packed.x,view,footprint,p.wind.z,
                        p.ocean.z,p.ocean.w,waterClass.x,capturePhoto,far.center,nearReference,survey,tropical,
                        p.sun.xyz,biomeSky.sun.xyz,biomeSky.horizon.xyz,p.waterWarm.xyz,biomeSky.sky.xyz,
                        mappedBank,mapped.a,sunTransmission,true);
                    const float3 boltDelta=s.world-biomeSky.flash.xyz;
                    const float flash=biomeSky.flash.w/(1.f+dot(boltDelta,boltDelta)/40000000.f);
                    const float3 clouded=waterCloudReflection(s.world,water.ray,water.sky,mappedCloud,
                        mappedNearField,mappedFarField,mappedNearLight,mappedFarLight);
                    const float3 environment=harborEnvironment(clouded,s.world,water.normal,mappedBank,mappedHarbor,mappedHarborMap);
                    mappedWaterColor=oceanComposite(water,environment)
                        +oceanSRGB(float3(182,214,255)/255.f)*flash*(water.fresnel*.65f+.04f);
                    #ifdef TAILFIN_DIRECTOR_PACKED_SPECTRAL_WATER
                    const bool mappedBridgeReceiver=mapped.a>.001f;
                    #else
                    const bool mappedBridgeReceiver=true;
                    #endif
                    if(p.sun.y>.08f && mappedBridgeReceiver) {
                        const float4 cast=captureMask(s.world.xz+p.sun.xz*(41.f/p.sun.y),captureMap,captureMasks,.68f);
                        mappedWaterColor*=1.f-cast.b*cast.a*cast.r*sunTransmission*.38f;
                    }
                    shadedMappedWater=true;
                }
            }
            #endif
            #ifndef TAILFIN_DIRECTOR_PACKED_THERMAL
            const float2 basin=s.world.xz-biomeSky.thermal.xy;
            const bool covered=all(uv>=.5f/p.grid.w) && all(uv<=1.f-.5f/p.grid.w);
            if(biomeSky.thermal.w>.5f && covered && dot(basin,basin)<78400.f && footprint<17.f) {
                const float3 view=(p.eye.xyz-s.world)/max(distance,.001f);
                const float3 rawSat=clamp(sharpened*float3(1.07,1.035,1.02),0.f,1.f);
                const float transmission=CLOUD_DIRECT_SUN(float3(s.world.x,max(s.world.y,0.f),s.world.z));
                const float3 illumination=biomeSky.sky.xyz*.41f+biomeSky.sun.xyz*max(p.sun.y,0.f)*transmission;
                land=thermalBasin(basin,rawSat,land,view,illumination,footprint,p.wind.z,biomeSky.thermal.z);
            }
            #endif
        }
        #endif
        #ifdef TAILFIN_MAPZEN_CAP_WATER
        // The cap opt-in may declare the water buffers on other charts
        // but cannot sample them without this frame's positive admission.
        if(p.localOceanChart.w<=.5f) return half4(half3(TERRAIN_AERIAL(PACKED_THERMAL_SHADING(land),s)),1);
        #endif
        #ifdef TAILFIN_POLAR_PACKED_WATER
        {
            // The wet test and normal use the same original packed field as this draw's vertices.
            const float2 plane=s.world.xz;
            const float4 farBounds=float4(p.grid.xy,1.f/(p.grid.z*(p.grid.w-1.f)),p.grid.w);
            const float wMiddle=ringWeight(plane,rings.mid),wNear=ringWeight(plane,rings.detail);
            const float4 far=polarPackedFarSample(plane,p.grid,polarNormalFar,polarShelfPhase);
            const float4 middle=polarPackedWetLevel(plane,rings.mid,polarNormalMid);
            const float4 near=polarPackedWetLevel(plane,rings.detail,polarNormalNear);
            const float4 ground=mix(mix(far,middle,wMiddle),near,wNear);
            const float3 raw=clamp(photo*float3(1.07f,1.035f,1.02f),0.f,1.f);
            const float2 wet=polarWet(ground.x,polarMacroNormal(ground.yz).y,ground.w,raw,
                                      polarPhotoEvidence(plane,farBounds),wMiddle);
            const float footprint=max(.001f,max(length(dfdx(plane)),length(dfdy(plane))));
            if(mix(p.ocean.x,p.ocean.y,wet.x)<.5f) discard_fragment();
            if(wet.x<=.001f) return half4(half3(TERRAIN_AERIAL(land,s)),1);
            const float3 delta=p.eye.xyz-s.world,view=delta/max(length(delta),.001f);
            const float3 reference=terrainImage(plane,p,current,previous);
            const float direct=clamp(CLOUD_DIRECT_SUN(float3(plane.x,max(0.f,ground.x),plane.y)),.24f,1.f)
            #ifdef TAILFIN_POLAR_TERRAIN_SUN
                *polarLandSun
            #endif
            ;
            const OceanOptics lead=oceanColor(plane,ground.x,view,footprint,p.wind.z,p.ocean.z,p.ocean.w,wet.y,
                raw,reference,photo,photo,0.f,p.sun.xyz,p.waterSun.xyz,p.waterHorizon.xyz,p.waterWarm.xyz,
                p.waterSky.xyz,0.f,0.f,direct);
            #ifdef TAILFIN_POLAR_WATER_CLOUDS
            const float3 reflectedLeadSky=waterCloudReflection(s.world,lead.ray,lead.sky,polarWaterCloud,
                polarNearField,polarFarField,polarNearLight,polarFarLight);
            return half4(half3(TERRAIN_AERIAL(mix(land,oceanComposite(lead,reflectedLeadSky),wet.x),s)),1);
            #else
            return half4(half3(TERRAIN_AERIAL(mix(land,oceanComposite(lead,lead.sky),wet.x),s)),1);
            #endif
        }
        #endif
        #ifdef TAILFIN_POLAR_WATER
        const float2 plane=s.world.xz;
        const float4 farBounds=float4(p.grid.xy,1.f/(p.grid.z*(p.grid.w-1.f)),p.grid.w);
        const float wMiddle=ringWeight(plane,rings.mid),wNear=ringWeight(plane,rings.detail);
        const float coveredFar=polarLandCoverage(plane,farBounds,polarFarDEM);
        const float coveredMid=polarLandCoverage(plane,rings.mid,polarMidDEM);
        const float coveredNear=polarLandCoverage(plane,rings.detail,polarNearDEM);
        const float covered=mix(mix(coveredFar,coveredMid,wMiddle),coveredNear,wNear);
        const float h=s.coastal.x;
        const float3 raw=clamp(photo*float3(1.07f,1.035f,1.02f),0.f,1.f);
        const float2 wet=polarWet(h,normal.y,covered,raw,polarPhotoEvidence(plane,farBounds),wMiddle);
        // Do not classify uncovered geometry or use invented mapped masks.
        const float footprint=max(.001f,max(length(dfdx(plane)),length(dfdy(plane))));
        if(mix(p.ocean.x,p.ocean.y,wet.x)<.5f) discard_fragment();
        if(wet.x<=.001f) return half4(half3(TERRAIN_AERIAL(land,s)),1);
        const float3 delta=p.eye.xyz-s.world,view=delta/max(length(delta),.001f);
        const float3 reference=terrainImage(plane,p,current,previous);
        const float direct=clamp(CLOUD_DIRECT_SUN(float3(plane.x,max(0.f,h),plane.y)),.24f,1.f);
        const OceanOptics lead=oceanColor(plane,h,view,footprint,p.wind.z,p.ocean.z,p.ocean.w,wet.y,
            raw,reference,photo,photo,0.f,p.sun.xyz,p.waterSun.xyz,p.waterHorizon.xyz,p.waterWarm.xyz,
            p.waterSky.xyz,0.f,0.f,direct);
        #ifdef TAILFIN_POLAR_WATER_CLOUDS
        const float3 reflectedLeadSky=waterCloudReflection(s.world,lead.ray,lead.sky,polarWaterCloud,
            polarNearField,polarFarField,polarNearLight,polarFarLight);
        return half4(half3(TERRAIN_AERIAL(mix(land,oceanComposite(lead,reflectedLeadSky),wet.x),s)),1);
        #else
        return half4(half3(TERRAIN_AERIAL(mix(land,oceanComposite(lead,lead.sky),wet.x),s)),1);
        #endif
        #elif defined(TAILFIN_LOCAL_OCEAN)
        #ifdef TAILFIN_INLET_GRID_VOTE
        // Evaluate screen derivatives before nonuniform land/water selection.
        const float inletSpan=max(length(dfdx(s.world.xz)),length(dfdy(s.world.xz)));
        if(inletInterior) {
            if(mix(p.ocean.x,p.ocean.y,inletVote.x)<.5f) discard_fragment();
            if(inletVote.x>.001f) {
                const float3 view=(p.eye.xyz-s.world)/max(distance,.001f);
                #ifdef TAILFIN_INLET_SOURCE_RECEIVER
                // wMid is zero: both reference levels use the ring centre.
                const float3 raw=inletSat,ref=tap.center,nearRef=ref,survey=ref;
                const float h=groundHeight,directSun=solar;
                #else
                // Preserve the previous optics inputs for the vote-only A/B.
                const float3 raw=clamp(photo*float3(1.07f,1.035f,1.02f),0.f,1.f),ref=raw;
                const float3 nearRef=coastNeighborhood(s.world.xz,2.f,p,current,previous);
                const float3 survey=coastNeighborhood(s.world.xz,16.f,p,current,previous);
                const float h=s.coastal.x,directSun=1.f;
                #endif
                const OceanOptics water=oceanColor(s.world.xz,h,view,max(inletSpan,.001f),p.wind.z,p.ocean.z,p.ocean.w,
                    inletVote.y,raw,ref,nearRef,survey,0.f,p.sun.xyz,p.waterSun.xyz,p.waterHorizon.xyz,
                    p.waterWarm.xyz,p.waterSky.xyz,0.f,1.f,directSun,true);
                #ifdef TAILFIN_HELD_CLOUD_REFLECTION
                // Reuse the original three-band lookup, not a second sky
                // render or a screen-space approximation.
                const float3 reflectedSky=waterCloudReflection(s.world,water.ray,water.sky,liveWaterCloud,
                    liveNearField,liveFarField,liveNearLight,liveFarLight);
                land=mix(land,oceanComposite(water,reflectedSky),inletVote.x);
                #else
                land=mix(land,oceanComposite(water,water.sky),inletVote.x);
                #endif
            }
            return half4(half3(TERRAIN_AERIAL(land,s)),1);
        }
        #endif
        #ifdef TAILFIN_LIVE_PAIRED_WET_TERRAIN_SUN
        const float sunlight=(p.ocean.y>.5f && admittedCoastalWet(s,p,current,previous)>.001f)
            ? livePairedTerrainSun(s.world.xz,p.sun.xyz,p.grid,pairedNormalElevations,previousPairedNormalElevations,p.surface.y):1.f;
        #elif defined(TAILFIN_PAIRED_WATER_TERRAIN_SUN)
        const float sunlight=(p.ocean.y>.5f && admittedCoastalWet(s,p,current,previous)>.001f)
            ? pairedWetTerrainSun(s.world.xz,p.sun.xyz,p.grid,pairedWetElevations):1.f;
        #else
        constexpr float sunlight=1.f;
        #endif
        #ifdef TAILFIN_LIVE_PAIRED_WATER_SUN
        // Only observed wet pixels may consume the same-command cloud cache.
        // The DEM height, rather than curvature-shifted raster Z, is source input.
        const float3 waterSunPoint=liveWaterSunPosition(s.world.xz,s.coastal.x);
        const float coastalSun=liveWaterSunReceiver(admittedCoastalWet(s,p,current,previous),p.ocean.y,cloudReceiver.solarActive.w)
            ? liveWaterSunTransmission(sunlight,CLOUD_DIRECT_SUN(waterSunPoint)) : sunlight;
        #else
        const float coastalSun=sunlight;
        #endif
        #if defined(TAILFIN_LIVE_PAIRED_WATER_REFLECTION) || defined(TAILFIN_LIVE_PAIRED_WATER_FLASH)
        float mask=0.f;
        const float wet=admittedCoastalWet(s,p,current,previous);
        const OceanOptics water=coastalOptics(s,p,photo,normal.y,current,previous,mask,coastalSun,PAIRED_SHORE_WET(s.world.xz,p.grid));
        if(mask<=.001f) return half4(half3(TERRAIN_AERIAL(land,s)),1);
        float3 reflectance=water.sky;
        #ifdef TAILFIN_LIVE_PAIRED_WATER_REFLECTION
        if(livePairedReflectionReceiver(mask,wet,liveWaterCloud.camera.w,p.ocean.y)) {
            reflectance=waterCloudReflection(s.world,water.ray,water.sky,liveWaterCloud,
                liveNearField,liveFarField,liveNearLight,liveFarLight);
        }
        #endif
        float3 litWater=oceanComposite(water,reflectance);
        #ifdef TAILFIN_LIVE_PAIRED_WATER_FLASH
        if(wet>.001f && p.ocean.y>.5f && liveWaterFlash.w>0.f) {
            litWater+=liveWaterFlashTint(s.world,water.fresnel,liveWaterFlash);
        }
        #endif
        return half4(half3(TERRAIN_AERIAL(mix(land,litWater,mask),s)),1);
        #elif defined(TAILFIN_RIDGE_CLEAR_WATER)
        // Preserve the baseline partition and its depth. Both derivative
        // footprints are evaluated before any varying water selection.
        float originalWeight=0.f;
        const OceanOptics original=coastalOptics(s,p,photo,normal.y,current,previous,originalWeight,coastalSun);
        const float footprint=max(.001f,max(length(dfdx(s.world.xz)),length(dfdy(s.world.xz))));
        const float2 uv=((s.world.xz-p.grid.xy)/p.grid.z+.5f)/p.grid.w;
        const TerrainImageTaps tap=terrainTaps(uv,p.grid.w,current,previous,p.surface.y);
        const float distance=length(p.eye.xyz-s.world);
        const float3 sharpened=tap.center*(1.f+tap.detail*pairedLandSharpWeight(distance));
        const float3 raw=clamp(sharpened*float3(1.07f,1.035f,1.02f),0.f,1.f);
        const float h=pairedWetHeight(s.world.xz,p.grid,pairedWetElevations);
        const float3 macro=pairedTerrainMacroNormal(s.world.xz,p.grid,pairedWetElevations);
        const float observed=admittedCoastalWet(s,p,current,previous);
        const float spectral=oceanCoast(h,smoothstep(-1.f,1.f,h),raw,tap.center,0.f).x;
        const float2 vote=pairedShoreSurvey(h,macro.y,spectral,observed);
        const float2 edge=p.grid.xy+p.grid.z*(p.grid.w-1.f);
        const bool sealed=p.surface.x>.5f && p.surface.w>.5f && p.ocean.y>.5f && s.coastal.z<.5f &&
            all(s.world.xz>=p.grid.xy) && all(s.world.xz<=edge);
        if(ridgeMayReplaceWater(sealed,observed,originalWeight,vote.x,h)) {
            const float3 view=(p.eye.xyz-s.world)/max(distance,.001f);
            const float direct=pairedWetTerrainSun(s.world.xz,p.sun.xyz,p.grid,pairedWetElevations);
            const OceanOptics fromSource=oceanColor(s.world.xz,h,view,footprint,p.wind.z,p.ocean.z,p.ocean.w,
                vote.y,raw,tap.center,tap.center,tap.center,0.f,p.sun.xyz,p.waterSun.xyz,p.waterHorizon.xyz,
                p.waterWarm.xyz,p.waterSky.xyz,0.f,1.f,direct,true);
            return half4(half3(TERRAIN_AERIAL(mix(land,oceanComposite(fromSource,fromSource.sky),originalWeight),s)),1);
        }
        return half4(half3(TERRAIN_AERIAL(originalWeight<=.001f ? land :
            mix(land,oceanComposite(original,original.sky),originalWeight),s)),1);
        #else
        return half4(half3(TERRAIN_AERIAL(shadeCoastal(s,p,land,photo,normal.y,current,previous,coastalSun,PAIRED_SHORE_WET(s.world.xz,p.grid)),s)),1);
        #endif
        #else
        #ifdef TAILFIN_NASA_NIGHT
        #ifdef TAILFIN_CAPTURE_ANCILLARY
        if(p.sun.y<.025f) {
            const float3 lamps=captureNight(s.world.xz,capturePhoto,captureGrad,p.sun.y,normal.y,nightView,
                                           nightMask,captureMap,captureMasks);
            const float3 delta=p.eye.xyz-s.world,view=delta/max(length(delta),.001f);
            const float2 midUV=clamp((s.world.xz-rings.mid.xy)*rings.mid.z,.0008f,.9992f);
            const float3 shore=(waterClass.z>.001f && captureMidWeight>.001f)
                ? captureNightShore(s.world.xz,view,p.sun.y,midUV,rings.mid.z,captureMidWeight,nightView,
                                    nightMask,atlasMid,captureMap,captureMasks):float3(0);
            if(shadedMappedWater){land+=lamps;mappedWaterColor+=shore;}
            else land+=mix(lamps,shore,waterClass.z);
        }
        return half4(half3(TERRAIN_AERIAL(PACKED_THERMAL_SHADING(shadedMappedWater ? mix(land,mappedWaterColor,waterClass.z):land),s)),1);
        #else
        return half4(half3(TERRAIN_AERIAL(PACKED_THERMAL_SHADING(land+viirsEmission(s.world.xz,photo,p.sun.y,normal.y,nightView,nightMask)),s)),1);
        #endif
        #else
        return half4(half3(TERRAIN_AERIAL(PACKED_THERMAL_SHADING(land),s)),1);
        #endif
        #endif
    }
    fragment half4 landscape(Surface s [[stage_in]], constant Pose &p [[buffer(0)]],
                             texture3d<half, access::sample> noise [[texture(0)]],
                             texture2d<float> current [[texture(5)]],texture2d<float> previous [[texture(6)]] CLOUD_FRAG_INPUTS CASCADE_ARGS NIGHT_ARGS CITY_SHADOW_ARGS) {
        #ifdef TAILFIN_TERRAIN_CLIPMAP
        if(outsideClipmapData(s.world.xz,p)) discard_fragment();
        #endif
        float3 n=normalize(cross(dfdx(s.world),dfdy(s.world)));
        n*= n.y < 0 ? -1 : 1;
        float light=.38f+.62f*max(0.0f,dot(n,p.sun.xyz)*p.sun.w)*CITY_SUN;
        float3 grass=mix(float3(.16,.29,.15),float3(.53,.48,.40),
                         smoothstep(1600.0f,2800.0f,s.world.y));
        float3 pairedPhoto=p.surface.x>0.5f && s.coastal.z<.5f ? terrainImage(s.world.xz,p,current,previous) : grass;
        #ifdef TAILFIN_TERRAIN_CASCADES
        pairedPhoto=ringColor(s.world.xz,pairedPhoto,rings,middleColor,fineColor);
        #endif
        if(p.surface.x>0.5f) {
            const float3 rgb=pairedPhoto;
            grass=select(1.055f*pow(rgb,float3(1.0f/2.4f))-0.055f,12.92f*rgb,rgb<=0.0031308f);
        }
        float f=1-exp(-length(s.world-p.eye.xyz)*p.lens.z);
        float3 distance=s.world-p.eye.xyz;
        #ifdef TAILFIN_LOCAL_OCEAN
        const float3 physical=shadeCoastal(s,p,pairedPhoto*light,pairedPhoto,n.y,current,previous);
        float3 lit=select(1.055f*pow(physical,float3(1.0f/2.4f))-0.055f,12.92f*physical,physical<=0.0031308f);
        #else
        float3 lit=grass*light;
        #endif
        #ifdef TAILFIN_NASA_NIGHT
        lit+=viirsEmission(s.world.xz,pairedPhoto,p.sun.y,n.y,nightView,nightMask);
        #endif
        float3 background=mix(lit,p.lens.www*float3(.45,.62,.79),f);
        return half4(half3(clouds(normalize(distance),length(distance),background,s.position.xy,p,noise CLOUD_ARGS)),1);
    }
    """
}

@MainActor
private final class FlightView: MTKView, MTKViewDelegate {
    private struct Uniforms {
        var eye, forward, right, up, lens, grid, sun, fog, wind, cloudLayers, cloudStyle, cloudCoverage,surface,ocean,waterSun,waterSky,waterHorizon,waterWarm,cloudOrigin,localOceanChart: SIMD4<Float>
    }
    private struct AircraftPose {
        var origin, forward, right, up: SIMD4<Float>
    }
    private var hdr:CloudScenePipeline?
    private let terrainBaseAtlas:MTLTexture?
    private let terrainFineAtlases:(MTLTexture,MTLTexture)?
    private let rollingAtlasSource:RollingAtlasSource?
    private let rollingPackedDEM:Bool
    private let startingAtlas:RollingAtlasSource.Staged<TerrainBaseAtlasMetal.Texture>?
    private var rollingAtlas:RollingAtlasSource.Staged<TerrainBaseAtlasMetal.Texture>?
    private let skirtDem:MTLBuffer?
    private var cloudSurfaceShadows=false,terrainHorizonShadows=false,terrainBiome=false,hydrothermal=false
    private struct BiomeUniform {var sun,sky,horizon,flash,thermal:SIMD4<Float>}
    private typealias CloudReceiverUniform=CloudSurfaceShadowMetal.Uniforms
    private var hdrScenePSO,hdrSkyPSO,hdrAircraftPSO,hdrReflectionPSO,hdrHarborPSO:MTLRenderPipelineState?
    private var sceneryOuterPSO:MTLRenderPipelineState?
    private let sceneryOuter:SceneryOuterMetal?
    private let sceneryFineTerrain:SceneryFineTerrainMetal?
    private var sceneryFineTerrainPSO:MTLRenderPipelineState?
    private let sceneryDaylightSky:FlightDaylightSkyEncoder?
    private let liveSourceSky:Bool
    private let livePairedNormals,livePairedLand,sourceCloudHistory,originalOceanPhase:Bool
    private let sourceHistoryRegion:String?
    private let sceneryShore:(texture:MTLTexture,evidence:PairedShoreRaster.Evidence)?
    private var cityShadow:CityShadowMetal?
    private var cityReflections=false
    private var vectorBuildingPipelines:VectorBuildingsMetal.Pipelines?
    private var photoFacadeStage:CityFacadeReflectionMetal?
    private var harborRenderer:HarborReflectionMetal?
    private var rainRenderer:PrecipitationMetal?
    private let wingSpill:Bool
    private var vaporRenderer:VaporMetal?
    private var precipitation=FlightPrecipitation()
    private let sourceCoveredPrecipitation,sourcePackedSpectralWater:Bool
    private let sourcePackedCityAerial,sourcePackedCityCurvature,sourcePackedCityIrradiance,sourcePackedCityRoof,sourcePackedCityStreet:[Int:Int]?
    private let sourcePackedCityFocus:[Int:SIMD3<Double>]?
    private let sourcePackedHarborWet,sourcePackedHarborIrradiance,sourcePackedHarborPhoto,sourcePackedHarborSolar,sourcePackedHarborAerial,sourcePackedHarborCloud:[Int:Int]?
    private let sourcePackedCityShadowCadence:Bool
    private typealias CompletedCityShadow=(stamp:CityShadowCadence.Stamp,params:CityShadowMetal.Params)
    private var completedCityShadow:CompletedCityShadow?
    private var liveCityAtlasHistory=LiveCityAtlasCadence()
    private var liveCityAtlasBuffer:MTLBuffer?
    private var liveCityAtlasRevision:UInt64=0
    private typealias LiveAtlasWrite=(token:LiveCityAtlasCadence.Ticket,params:CityShadowMetal.Params)
    private var completedLiveCityAtlas:LiveAtlasWrite?

    private var rainWeather:Weather?,rainLocalCloud=0.0
    private var hdrPolicy=LiveHDRPolicy()
    private var offlineRenderer:OfflineFlightLibrary.Renderer = .legacy
    private var strictRenderCloudPhase=StrictRenderCloudPhase()
    private var strictSolarCloudHistory=StrictSolarCloudHistory()
    private var strictExposureObserver=StrictRenderExposureObserver()
    private struct StrictSkyFrame {
        let camera:NativeCloudCamera
        let radiance:SkyRadiance.Input
        let weather,detail:MTLTexture
    }
    private var strictSkyBackdrop:FlightDaylightSkyEncoder?
    private var strictSkyPeak:(heightBuffer:MTLBuffer,maximum:Double)?
    private let strictDryPair:(pair:StrictOfflineDryMaterial.Pair,heights:MTLBuffer,photo:MTLTexture,mask:MTLTexture)?
    private var strictDryPSO,strictDryAerialPSO,strictDryCloudPSO,strictDryCloudAerialPSO:MTLRenderPipelineState?
    private let strictDryPhotograph:StrictDryPhotoFootprint.Immutable?
    private var strictDryPhotoPSO,strictDryPhotoAerialPSO,strictDryPhotoCloudPSO,strictDryPhotoCloudAerialPSO:MTLRenderPipelineState?
    private let strictDryOpeningPhoto:StrictDryOpeningPhoto.Immutable?
    private var strictDryOpeningPSOs:StrictDryOpeningPhoto.Pipelines?

    fileprivate func requireStrictOfflineRenderer()throws {
        let renderer=OfflineFlightLibrary.Renderer.strictHDR
        guard renderer.admits(paired:surfaceInput != nil && initialSurface != nil,
                              hdr:hdrPolicy.enabled && hdr != nil && hdrScenePSO != nil && hdrSkyPSO != nil,
                              originalCloudField:originalCloudField != nil) else {
            throw NSError(domain:"Strict offline launch needs a local paired scene and available original-cloud Metal HDR. No legacy frame was submitted.",code:3)
        }
        offlineRenderer=renderer
        seedStrictOfflineSolarDefault()
        restartStrictRenderCloudPhase(anchor:openingFlyby?.anchor ?? surfaceViewAnchor,
            arrival:openingFlyby == nil ? .geographicOnly:openingWeatherArrival)
        // Optional source background. A missing encoder keeps HDR, never
        // enables the legacy fallback or changes the cloud graph.
        if let gpu=device {strictSkyBackdrop=try? FlightDaylightSkyEncoder(device:gpu,celestial:true)}
        hdrStatus="\nStrict offline HDR · awaiting first completed frame"
    }

    private func seedStrictOfflineSolarDefault() {
        if let sun=StrictOfflineSolarDefaults.missingSun(strict:offlineRenderer == .strictHDR,
            prepared:openingFlyby != nil || sourceAlpineEntry != nil,current:flybySun) {flybySun=sun}
    }

    private func stopStrictOfflineRenderer(_ reason:String) {
        strictExposureObserver.invalidate()
        strictCloudStormGlow.invalidate()
        flightPaused=true
        isPaused=true
        hdrStatus="\nStrict offline HDR stopped · no legacy fallback"
        hud.isHidden=false
        hud.stringValue="Strict offline HDR stopped: "+reason+"\nNo legacy frame was submitted."
    }
    private let hdrRequested:Bool
    fileprivate var renderQuality=FlightQuality.Preference.controller(nil)
    private var hdrStatus="",hdrInitFailure:String?
    private var pipeline: MTLRenderPipelineState?
    private var aircraftPipeline: MTLRenderPipelineState?
    private var decalPipeline,hdrDecalPipeline:MTLRenderPipelineState?
    private var decalDepth:MTLDepthStencilState?
    private struct NodePose {
        let x,y,z,t,nx,ny,nz:SIMD4<Float>
        init(_ animated:AirframeAffine?) {
            let pose=animated ?? .identity
            let inv=pose.inverse ?? .identity
            x=SIMD4(SIMD3<Float>(pose.x),0);y=SIMD4(SIMD3<Float>(pose.y),0)
            z=SIMD4(SIMD3<Float>(pose.z),0);t=SIMD4(SIMD3<Float>(pose.origin),animated == nil ? 0 : 1)
            nx=SIMD4(Float(inv.x.x),Float(inv.y.x),Float(inv.z.x),0)
            ny=SIMD4(Float(inv.x.y),Float(inv.y.y),Float(inv.z.y),0)
            nz=SIMD4(Float(inv.x.z),Float(inv.y.z),Float(inv.z.z),0)
        }
    }
    private var animatedAircraft:AirframeMesh?
    private let airframeClip:String?
    private var visiblePaintModel:AirframeMesh?,sessionPaint:AircraftFinish?
    private var paintRevision=0
    private var photoDraftID:UUID?
    private var airframeTask:Task<Void,Never>?
    private let controlRigEnabled,materialOptics,airbusExteriorOptics:Bool
    private struct OpticalMaterial {var emission,controls,cabin,pbr,slots,env,coat,coatLight,coatLightDirection,trim,deckCoat,deckCool,deckWarm:SIMD4<Float>}
    private var aircraftEnvironment:AircraftEnvironmentMetal.Live?
    private var airbusSelfShadow:AirbusSelfShadowMetal?
    private var aircraftMoisture:CloudMoisture?,aircraftLocalCloud=AircraftEnvironment.LocalCloud()
    private var controlsRig=AirframeControls()
    private var rigStatus=""
    private var pilotEye:SIMD3<Double>
    private var pfdDisplay=CirrusPFDMetal(),airbusPanel=AirbusReadoutMetal(),airbusPanes=AirbusPanesMetal()
    private var aircraftBuffer: MTLBuffer?
    private var aircraftDraws=[AirframePaintMetal.Draw]()
    private var skyPipeline: MTLRenderPipelineState?
    private var skyDepth: MTLDepthStencilState?
    private var cloudTexture: MTLTexture?
    private var baseTexture, weatherTexture, samplingTexture, detailTexture: MTLTexture?
    private var originalCloudField: CloudField?
    private var weatherDisplacement=SIMD2<Double>.zero,cloudOrigin=SIMD2<Double>.zero
    private let liveGeographicWeather,standalonePolarPhase,liveSourceDisplay,liveCloudCamera,liveCockpitWisps,sourceCloudVolumeKey:Bool
    private let mapzenCloudBoundary:TerrainStream.PolarBoundary?
    private var tracksLiveCamera:Bool {liveSourceDisplay || liveCloudCamera}
    private var liveTurrets:LiveCloudTurrets?
    private struct CameraWeatherPrelude {
        let weather:Weather
        let rawCoverage:Double
        let cloudsVisible,reset:Bool
        let hero,origin:SIMD2<Double>
        let offsets:[SIMD2<Double>]
        let styles:[WeatherStyle]
    }
    private var liveCameraPreludes=[CameraWeatherPrelude]()
    private var liveCameraLocalCloud=AircraftEnvironment.LocalCloud()
    private var liveCloudCoordinates:LiveCloudCoordinates?
    private var openingWeatherArrival=LiveCloudCoordinates.Arrival.restoredWeather
    private var directedCloudSample:ShowcaseCloudPhase.Sample?
    private var weatherTravel:SIMD2<Double> {
        if let directedCloudSample {return directedCloudSample.wind}
        if let framedCloudPhase {return weatherDisplacement+cloudOrigin+framedCloudPhase.wind}
        return liveCloudCoordinates?.offset(renderOrigin:cloudOrigin) ?? (weatherDisplacement+cloudOrigin)
    }
    private let heroPosition:SIMD2<Double>
    private var weatherHero:SIMD2<Double> {directedCloudSample?.hero ?? framedCloudPhase?.hero ?? liveCloudCoordinates?.hero ?? heroPosition}
    private let cloudVolume = CloudVolume()
    private var depth: MTLDepthStencilState?
    private var queue: MTLCommandQueue?
    private var samples: MTLBuffer?
    private var surfaceInput:LocalSurfaceInput?
    private var liveCityUpload:(buffer:MTLBuffer,selection:LiveCityDrawWindow?)?
    private var pairedRolling:PairedRollingFlight?
    private var surfaceViewAnchor:GeoAnchor? {pairedRolling?.anchor ?? surfaceInput?.anchor ?? geoAnchor}
    private var initialSurface:SurfaceMetal?
    private var terrainCascade:TerrainCascadeMetal?
    private var initialTerrainCascade:TerrainCascadeMetal?
    private let rollingCascade:RollingTerrainCascade?
    private let adaptiveCascades:Bool
    private let terrainClipmap:TerrainClipmapMetal?
    private let nightLights:NightEmissionMetal?
    private let terrainPlaceholder:MTLTexture
    private var surface:SurfaceMetal?,oldSurface:SurfaceMetal?,surfaceBlend:SurfaceTransition?,surfaceStart=0.0
    private var worldTask:Task<Void,Never>?,worldStatus=""
    fileprivate var proceduralPole:PolarSurface? {
        didSet {if let proceduralPole {worldStatus="\nWorld: procedural "+proceduralPole.title}}
    }
    fileprivate var poleChart:PolarChart? {didSet {if startPolarChart==nil {startPolarChart=poleChart}}}
    private var startPolarChart:PolarChart?
    fileprivate var poleRebase=false
    private var polarCoverage,initialPolarCoverage:PolarSurface.Wide?
    private var polarPackedMid:PolarPackedMidMetal?
    private let initialPolarPackedMid:PolarPackedMidMetal?
    private var polarPackedDetail:PolarPackedDetailMetal?
    private let initialPolarPackedDetail:PolarPackedDetailMetal?
    private var polarPackedFar:PolarPackedFarMetal?
    private let initialPolarPackedFar:PolarPackedFarMetal?
    private var polarPackedShelfPhase=SIMD2<Double>.zero
    private let polarArcticWater,polarAerial,mapzenAerial,polarNormals,polarLandMaterial:Bool
    private var polarPatchChangedChart=false
    private let polarDetailProfile,polarWaterClouds:Bool
    private var polarLiveIntent:PolarSurface.DetailIntent?,polarDetailAircraft:SIMD2<Double>?
    private var polarDetailWarp:UInt64=0,polarAppliedDetailWarp:UInt64=0

    fileprivate func enablePolarCoverage(_ coverage:PolarSurface.Wide)throws {
        guard proceduralPole != nil,hdr != nil,(!polarDetailProfile || coverage.nearProfile != nil),let terrainCascade,let surface,
              terrainCascade.mid != nil,terrainCascade.detail != nil,
              surface.snapshot.mesh.origin==coverage.rings.far.mesh.origin
        else {throw PolarSurface.Issue.launch}
        if let initialPolarPackedFar {
            guard let kind=proceduralPole,let gpu=device,
                  initialPolarPackedFar.matches(kind,coverage:coverage,gpu:gpu)
            else {throw PolarSurface.Issue.launch}
        }
        if let initialPolarPackedDetail {
            guard let kind=proceduralPole,let gpu=device,
                  initialPolarPackedDetail.matches(kind,coverage:coverage,gpu:gpu)
            else {throw PolarSurface.Issue.launch}
        }
        initialPolarCoverage=coverage;polarCoverage=coverage
        worldStatus="\nWorld: procedural polar · 220 km coverage"
    }
    private var atlasTask:Task<Void,Never>?,atlasSequence=0
    private var mesh: GroundMesh?
    private var initialMesh:GroundMesh?
    private var initialSamples:MTLBuffer?
    private var resetGeneration=0
    private let terrainStream:TerrainStream?
    private var streamTask:Task<Void,Never>?
    private var mapzenRolling:MapzenRollingFlight?
    private var mapzenPolarBoundary=TerrainStream.PolarBoundary.refuse
    private var initialPolarSamples=0
    private var mapzenPolarSamples=0
    private var mapzenChartEntered=false
    private let mapzenWidePolar,mapzenCapWater:Bool
    private var mapzenChartSeed:(kind:PolarSurface,patch:SurfaceStream.Snapshot,coverage:PolarSurface.Wide?)?
    private var mapzenChartStream:TerrainStream?
    private var mapzenReturnTask:Task<Void,Never>?,nextMapzenReturn=0.0
    private var mapzenReturnStage:(stage:PolarSurface.PreparedReturn,buffer:MTLBuffer)?


    fileprivate func enableMapzenPolarChart(north:Bool) {
        let kind:PolarSurface=north ? .arctic:.antarctic
        let wide=mapzenWidePolar
        Task { [weak self] in
            do {
                // The cap's source scratch is local and deterministic. Prepare
                // it once so the handoff itself only stages the actual GPU tuple.
                let seed=try await Task.detached(priority:.userInitiated) {
                    let coverage=wide ? try kind.expanded(point:.zero,direction:SIMD2(0,-1)):nil
                    if wide && coverage==nil {throw TerrainStream.Issue.coverage}
                    let patch=try (coverage?.rings.detail?.surface ?? kind.generate(at:.zero,generation:0))
                    return (patch,coverage)
                }.value
                self?.mapzenChartSeed=(kind,seed.0,seed.1)
            } catch { /* keep the existing measured/continuation scene */ }
        }
    }

    fileprivate func enableMapzenPolarEdge(_ boundary:TerrainStream.PolarBoundary,samples:Int) {
        mapzenPolarBoundary=boundary;initialPolarSamples=samples
        showMapzenPolarEdge(samples:samples)
    }

    private func showMapzenPolarEdge(samples:Int) {
        guard mapzenPolarBoundary.enabled else {return}
        mapzenPolarSamples=samples
        let entirelyAnalytic=samples>0 && samples==mesh?.heights.count
        mapzenCreditButton?.isHidden=entirelyAnalytic
        if entirelyAnalytic {
            worldStatus="\nWorld: procedural polar elevation · no raster tiles"
        } else {
            worldStatus=samples>0 ? "\nWorld: Mapzen elevation with an analytic polar edge" :
                                   "\nWorld: Mapzen elevation only"
        }
    }

    private func flightPosition(at point:SIMD2<Double>)->SIMD2<Double>? {
        if let poleChart {return poleChart.coordinates(at:point)}
        if mapzenPolarBoundary == .originalBrowserContinuation {
            return geoAnchor?.originalPolarContinuation(at:point)
        }
        return geoAnchor?.coordinates(at:point)
    }
    private var terrainIssue=false
    private var nextStreamRequest=0.0
    private var keys = FlightKeyLatch()
    private var flightPaused=false
    private var flightRate=FlightPlaybackRate.standard
    private var layers=FlightLayers()
    private let localOcean,distantOcean,waterReflections,livePairedWaterReflection:Bool
    private let livePairedWaterSun,livePairedWetTerrainSun,livePhotoMips,livePairedWaterFlash,tierPhotoMips,livePairedLandFlash:Bool
    private let sourceTierMacroNormals:Bool
    private struct WaterCloudUniform {var camera,layer,wind,nearPlacement,farPlacement,tint,lightColor,lightDir:SIMD4<Float>}
    private let tropicalOverride:Double?
    private var invalidateLayerHistory=false
    private var strictDrawableCloudHistory=StrictDrawableCloudHistory()
    private var strictCloudStormGlow=StrictCloudStormGlow()
    private var strictSurveyProjectionAvailable=false
    private var strictLastCameraNear=0.08
    private var geoAnchor:GeoAnchor?
    private let startingAnchor:GeoAnchor?
    private var renderBasis=TerrainRenderBasis()
    private var hubPage:FlightHubPage = .atlas
    private var courseStart:TimedCourse?,course:TimedCourse?
    private var showcase:ShowcasePreflight.Take?,showcaseWriter:ShowcaseVideoMetal?
    private var directedCameraCloud:ShowcaseCameraCloud?
    private var stagedShowcaseCut=0
    private var directedAncillary:CaptureAncillaryMetal?
    private var warmupForShowcaseFrame: Int?
    private var showcaseWarmupIndex=0
    private var showcaseCutTask:Task<Void,Never>?
    fileprivate var coveredShowcaseReady:Bool {hdrPolicy.enabled && rollingPackedDEM && rollingAtlas != nil}
    fileprivate func recordShowcase(_ take:ShowcasePreflight.Take,writer:ShowcaseVideoMetal,policy:ShowcaseExportPolicy,sourceCamera:Bool=false) {
        showcase=take;showcaseWriter=writer;updateQuickControls()
        directedCameraCloud=sourceCamera ? ShowcaseCameraCloud():nil
        surveySubject=take.start.subject
        weather=Weather(rawValue:take.report.weather) ?? take.start.weather
        flybySun=SIMD2(take.report.sun[0],take.report.sun[1])
        flybyCoverage=take.start.coverage
        framebufferOnly=false
        autoResizeDrawable=false
        drawableSize=CGSize(width:CGFloat(policy.width),height:CGFloat(policy.height))
    }
    fileprivate func cancelShowcase() {
        showcaseWriter?.fail(ShowcaseExportPolicy.Issue.incomplete)
    }
    fileprivate func startCourse(_ configuration:TimedCourse.Configuration)throws {
        guard let position=geoAnchor?.coordinates(at:SIMD2(flight.position.x,flight.position.z)) else {throw TimedCourse.Issue.invalid}
        let opening=try TimedCourse(configuration:configuration,start:.init(lat:position.x,lon:position.y))
        courseStart=opening;course=opening
    }
    private var openingFlyby:PreparedFlyby?
    private var atlasWeatherPolicy=AtlasWeatherPolicy()
    private var navigationStatus=FlightNavigationStatus(),initialNavigationStatus=FlightNavigationStatus()
    private let navigationBadge=NSTextField(labelWithString:"")
    fileprivate func setInitialLocation(_ label:String,destinationID:String?) {
        initialNavigationStatus.arrive(at:label,destinationID:destinationID)
        navigationStatus=initialNavigationStatus
    }
    private func updateNavigationBadge() {
        let pending=navigationStatus.pending
        navigationBadge.isHidden = pending==nil || quickMenuOpen || showcase != nil
        if let pending {
            let locale=FlightLanguage.choose(handling.language,preferred:Locale.preferredLanguages)
            let label=visiblePlace(pending.label,id:pending.destinationID,locale:locale) ?? pending.label
            let text=FlightLanguage.text("hud.loading",locale:locale).replacingOccurrences(of:"{{place}}",with:label)
            if navigationBadge.stringValue != text {navigationBadge.stringValue=text}
        }
    }
    fileprivate var flightAtlas:LocalAtlas?,flightAtlasState:URL?,atlasCatalogs:AtlasLocaleCatalogs?
    private func atlas(for locale:String)->LocalAtlas? {atlasCatalogs?.catalog(for:locale) ?? flightAtlas}
    private func visiblePlace(_ label:String?,id:String?,locale:String)->String? {
        atlasCatalogs?.catalog(for:locale).label(for:id) ?? label
    }
    fileprivate func enablePairedRebase()throws {
        guard surfaceInput != nil,let geoAnchor,let surface else {throw PairedRollingFlight.Issue.configuration}
        pairedRolling=PairedRollingFlight(anchor:geoAnchor,initial:surface.snapshot)
    }
    fileprivate var mapzenDiskCache:LocalTileDiskCache?
    private var mapzenCreditButton:NSButton?
    fileprivate func enableMapzenRebase()throws {
        guard terrainStream != nil,let geoAnchor,let mesh else {throw MapzenRollingFlight.Issue.configuration}
        mapzenRolling=MapzenRollingFlight(anchor:geoAnchor,mesh:mesh)
    }
    fileprivate func enableMapzenCredits() {
        guard mapzenCreditButton==nil else {return}
        let button=NSButton(title:MapzenTerrain.attribution,target:self,action:#selector(showMapzenCredits))
        mapzenCreditButton=button
        button.bezelStyle = .rounded;button.toolTip="Open official elevation source credits"
        button.translatesAutoresizingMaskIntoConstraints=false
        addSubview(button)
        NSLayoutConstraint.activate([button.trailingAnchor.constraint(equalTo:trailingAnchor,constant:-12),
                                     button.bottomAnchor.constraint(equalTo:bottomAnchor,constant:-8)])
    }
    fileprivate func enableNASACredits(mapzen:Bool) {
        let button=NSButton(title:NightLightMosaic.credits,target:self,action:#selector(showNASACredits))
        button.bezelStyle = .rounded
        button.translatesAutoresizingMaskIntoConstraints=false;addSubview(button)
        NSLayoutConstraint.activate([button.trailingAnchor.constraint(equalTo:trailingAnchor,constant:-12),
                                     button.bottomAnchor.constraint(equalTo:bottomAnchor,constant:mapzen ? -38 : -8)])
    }
    fileprivate func enableImageryCredits(_ attribution:String) {
        let button=NSButton(title:"Imagery: "+attribution,target:self,action:#selector(showImageryCredits))
        button.bezelStyle = .rounded
        button.translatesAutoresizingMaskIntoConstraints=false;addSubview(button)
        NSLayoutConstraint.activate([button.leadingAnchor.constraint(equalTo:leadingAnchor,constant:12),
                                     button.bottomAnchor.constraint(equalTo:bottomAnchor,constant:-8)])
    }
    @objc private func showImageryCredits() {NSWorkspace.shared.open(EsriImagery.creditPage)}
    @objc private func showNASACredits() {NSWorkspace.shared.open(NightLightMosaic.source)}
    @objc private func showMapzenCredits() {NSWorkspace.shared.open(MapzenTerrain.credits)}
    fileprivate var flightHangar:LocalHangar?,flightHangarState:URL?
    fileprivate var flybyShareBase:String?
    private var flybyCoverage:Double?,flybySun:SIMD2<Double>?
    private let flightSound:FlightAudioMetal?
    private var thunder=FlightThunder.Clock()
    private let stormVisual:Bool
    fileprivate var flashOverride:Bool?
    private var reducedFlashes:Bool {
        handling.effectiveReducedFlashes(sessionOverride:flashOverride,system:NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }
    private var lightningCell:LightningChannel.Cell?
    private let album:FlightAlbum?
    private var albumPresentation:Task<Void,Never>?,albumShortcut:Task<Void,Never>?
    private var photographRequested=false,photographInFlight=false
    // nil for interactive flight. Only completed HDR frames count toward
    // temporal history; the shutter frame itself is proved by FlightPhotoMetal.
    private var framedWarmup:Int?
    private let scenery:SceneryCapture?
    private var goldenReflection:Bool { scenery?.goldenLight?.reflectedClouds==true }
    private var sceneryCompletedWarmups=0

    fileprivate func beginScenery()throws {
        if let hdrInitFailure {throw FramedCapture.Issue("Scenery HDR pipeline creation failed: "+hdrInitFailure)}
        guard let scenery,hdrPolicy.enabled,surface != nil,openingFlyby != nil,album==nil,
              animatedAircraft==nil,visiblePaintModel==nil else {throw CloudRenderGraph.Issue.layout}
        flightPaused=true
        framedWarmup=SceneryCapture.warmups
        framedWaterCoverage=true;framedCloudPhase=scenery.cloudPhase
        framedDrawable=FramedCapture.Drawable()
        framebufferOnly=false
        autoResizeDrawable=false
        drawableSize=CGSize(width:CGFloat(SceneryCapture.width),height:CGFloat(SceneryCapture.height))
        DispatchQueue.main.asyncAfter(deadline:.now()+150) { [weak self] in
            if let self,self.framedWarmup != nil {self.abortCapture("Scenery capture timed out while "+self.framedProgress+".")}
        }
    }
    private var framedMotion:FramedMotion?
    private var motionFrames:[FramedMotion.Tick]=[]
    private var motionWarmupSamples:[Int]=[]
    private var motionIOInFlight=false
    private var motionWrittenBytes=0
    private var motionDisplayDensity:Double?
    private var framedWaterCoverage=false
    private var framedHorizonSegments=0
    private var framedCloudPhase:CloudLaunchPhase?
    private var framedDrawable:FramedCapture.Drawable?
    private var framedProgress="waiting for a drawable"
    private let outputTransform:FlightDisplayTransform
    private let sourceTerrainAerial:Bool,liveTerrainAerial:Bool,liveCityAerial:Bool,sourceBloom:Bool,sourceOceanTerrainSun:Bool
    private let sourcePackedTerrainSun,sourcePackedLandClimate,sourcePackedGroundLight,sourcePackedCloudShadow,sourcePackedLunarCloudShadow,sourcePackedMappedCloudKey,sourcePackedGeometricBump:Bool
    private let sourcePackedThermal:[Int:SIMD2<Double>]?
    private let pairedPhoto:(texture:MTLTexture,evidence:PairedPhotoRaster.Evidence)?
    private var paintedAirliner:LocalAirlinerPaint.Evidence?
    fileprivate func beginFramedCapture(classifiedWater:Bool,horizonSegments:Int=0,phase:CloudLaunchPhase?=nil,
                                        drawable:FramedCapture.Drawable?=nil,motion:FramedMotion?=nil) throws {
        if let hdrInitFailure {throw FramedCapture.Issue("Frozen HDR pipeline creation failed: "+hdrInitFailure)}
        guard hdrPolicy.enabled,openingFlyby != nil,album != nil,surface != nil,
              controlRigEnabled,materialOptics,animatedAircraft != nil else {
            throw FramedCapture.Issue("Cannot arm a complete HDR flight capture.")
        }
        flightPaused=true;framedWarmup=8;framedWaterCoverage=classifiedWater;framedHorizonSegments=horizonSegments;framedCloudPhase=phase
        framedDrawable=drawable;framedMotion=motion
        if let drawable {
            framebufferOnly=false
            autoResizeDrawable=false
            drawableSize=CGSize(width:CGFloat(drawable.width),height:CGFloat(drawable.height))
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+(motion?.mode.deadline ?? 120)) { [weak self] in
            if let self, self.framedWarmup != nil {self.abortCapture("Timed out on frozen HDR capture while "+self.framedProgress+".")}
        }
    }
    private func finishMotionTick(_ tick:FramedMotion.Tick, photo:FlightAlbum.Photo?) {
        guard let motion=framedMotion,let album,
              tick.motion.index==motionFrames.count,motion.mode.saves(tick.motion.index)==(photo != nil)
        else {abortCapture("Motion completed out of order or without its requested readback.")}
        do {
            var row=tick
            if let photo {
                let base=photo.id.uuidString
                let image=try album.image(photo.id)
                let receiptPath=base+"/receipt.json"
                let record=try Data(contentsOf:album.directory.appendingPathComponent(receiptPath))
                let thumb=try album.image(photo.id,thumbnail:true)
                let budget=FramedMotion.WriteBudget(remaining:motion.mode.byteBudget-motionWrittenBytes)
                motionWrittenBytes+=try budget.bytes(original:image.count,thumbnail:thumb.count)
                guard photo.width==2000,photo.height==1300 else {
                    throw FramedCapture.Issue("Completed motion photo has the wrong drawable size.")
                }
                row.png=base+"/original.png";row.pngSHA256=LocalDigest.sha256(image)
                row.receipt=receiptPath;row.receiptSHA256=LocalDigest.sha256(record)
            }
            motionFrames.append(row)
            motionIOInFlight=false;photographInFlight=false
            if motionFrames.count==FramedMotion.count {
                let proof=FramedMotion.Result(mode:motion.mode,takeID:motion.takeID,
                     zeroDeltaWarmupSamples:motionWarmupSamples,
                     completePNGSequence:motion.mode == .all,rawModelSHA256:motion.input.model.sourceSHA256,
                     surface:motion.surface,frames:motionFrames)
                let temp=album.directory.appendingPathComponent(".motion-frames.pending")
                let output=album.directory.appendingPathComponent("motion-frames.json")
                let data=try JSONEncoder().encode(proof)
                let free=try album.directory.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity ?? 0
                guard data.count<FramedMotion.traceReserve,free>=FramedMotion.freeFloor+FramedMotion.traceReserve else {
                    throw FramedCapture.Issue("Not enough space to finalize the private motion ledger.")
                }
                try data.write(to:temp,options:.withoutOverwriting)
                try FileManager.default.moveItem(at:temp,to:output)
                print(output.path);exit(0)
            }
        } catch {abortCapture(error.localizedDescription)}
    }
    private func abortCapture(_ message:String) -> Never {
        FileHandle.standardError.write(Data((message+"\n").utf8))
        exit(1)
    }
    private var shutter=LightningShutter()
    private var photoStatus=""
    private let startingFlight:FixedWing
    private let startingWeather:Weather
    private let alpineDenseSource:AlpineDenseRelief.Archive?
    private let initialAlpineDense:RollingAtlasSource.Staged<AlpineDenseTexture>?
    private var alpineDense:RollingAtlasSource.Staged<AlpineDenseTexture>?
    private let alpinePhotoSource:AlpinePhotoAtlas?
    private let initialAlpinePhoto:RollingAtlasSource.Staged<TerrainBaseAtlasMetal.Texture>?
    private var alpinePhoto:RollingAtlasSource.Staged<TerrainBaseAtlasMetal.Texture>?
    private let sourceAlpineLand:Bool
    private let alpineMappedSurface:AlpineMappedSurfaceTexture?
    private let alpineWaterClouds:Bool
    private let alpineNightLights:AlpineNightTexture?
    private let alpineUnmappedNight,alpineInferredWater:Bool
    private let alpineNightWater:Bool
    private var alpineSurfaceCell:SIMD2<Int>?
    private let sourceAlpineEntry:SourceAlpineEntry?
    private var sourceAlpineOpening=SourceAlpineEntry.OpeningStep()
    fileprivate var handling=FlightHandling()
    fileprivate var handlingLocation=FlightHandlingLocation.isolated
    private var handlingURL:URL? {handlingLocation.file}
    private var last: TimeInterval?
    private var elapsed = 0.0
    private var weather = Weather.skyClear
    private var daylight = Daylight.midday
    private var camera = CameraInput()
    private var exterior = ExteriorCamera()
    private var cockpitCamera = CockpitCamera()
    private var survey = SurveyCamera()
    private var surveySubject: SurveyCamera.Subject?
    private let hud = NSTextField(labelWithString: "")
    private var flight: FixedWing
    private var profile: FlightAirframe
    private let initialProfile:FlightAirframe
    override var acceptsFirstResponder: Bool { true }

    init(gpu: MTLDevice, terrain: OfflineTerrain.SceneData? = nil, aircraft: AirframeMesh? = nil, profile: FlightAirframe = .light, useOriginalClouds:Bool = false,
         terrainStream:TerrainStream? = nil,album:FlightAlbum? = nil,openingFlyby:PreparedFlyby? = nil,flightSound:FlightAudioMetal? = nil,experimentalHDR:Bool = false,airframeClip:String? = nil,controlRig:Bool = false,worldInput:LocalSurfaceInput? = nil,worldInitial:SurfaceStream.Snapshot? = nil,stormVisual:Bool=false,reducedFlashes:Bool?=nil,localOcean:Bool=false,distantOcean:Bool=false,tropicalOverride:Double?=nil,waterReflections:Bool=false,harborScene:LocalHarbor?=nil,exteriorRain:Bool=false,wingSpill:Bool=false,materialOptics:Bool=false,airbusPlate:URL?=nil,terrainCascade:TerrainCascade?=nil,rollingCascade:RollingTerrainCascade?=nil,adaptiveCascades:Bool=false,clipmap:Bool=false,nasaNight:Bool=false,cityShadows:Bool=false,cityReflections:Bool=false,cloudSurfaceShadows:Bool=false,terrainHorizonShadows:Bool=false,terrainBiome:Bool=false,hydrothermal:Bool=false,baseAtlas:Data?=nil,outerDEM:[Float]?=nil,fineAtlases:(mid:Data,detail:Data)?=nil,rollingAtlasSource:RollingAtlasSource?=nil,
         outputTransform:FlightDisplayTransform = .nativeLinear,sourceBloom:Bool=false,
         startingAtlas:RollingAtlasSource.Staged<TerrainBaseAtlasMetal.Texture>?=nil,rollingPackedDEM:Bool=false,startingAncillary:CaptureAncillaryMetal?=nil,sourceAlpineEntry:SourceAlpineEntry?=nil,
         alpineDenseSource:AlpineDenseRelief.Archive?=nil,initialAlpineDense:RollingAtlasSource.Staged<AlpineDenseTexture>?=nil,
         alpinePhotoSource:AlpinePhotoAtlas?=nil,initialAlpinePhoto:RollingAtlasSource.Staged<TerrainBaseAtlasMetal.Texture>?=nil,
         sourceAlpineLand:Bool=false,alpineMappedSurface:AlpineMappedSurfaceTexture?=nil,alpineWaterClouds:Bool=false,alpineNightLights:AlpineNightTexture?=nil,alpineNightWater:Bool=false,alpineInferredWater:Bool=false,alpineUnmappedNight:Bool=false,
         airlinerPaint:LocalAirlinerPaint?=nil,photoFacades:Bool=false,airbusExteriorOptics:Bool=false,airbusSelfShadowOptics:Bool=false,sourceTerrainAerial:Bool=false,sourceOceanTerrainSun:Bool=false,pairedPhotoRaster:PairedPhotoRaster?=nil,scenery:SceneryCapture?=nil,liveSourceSky:Bool=false,liveTerrainAerial:Bool=false,polarArcticWater:Bool=false,polarAerial:Bool=false,polarNormals:Bool=false,polarTerrainSun:Bool=false,polarLandMaterial:Bool=false,polarDetailProfile:Bool=false,polarWaterClouds:Bool=false,startingPolarPackedMid:PolarPackedMidBand?=nil,startingPolarPackedDetail:PolarPackedDetailBand?=nil,startingPolarPackedFar:PolarPackedFarBand?=nil,sourcePackedPolarWater:Bool=false,liveGeographicWeather:Bool=false,standalonePolarCloudChart:PolarChart?=nil,mapzenCloudBoundary:TerrainStream.PolarBoundary?=nil,mapzenCurvature:Bool=false,mapzenWidePolar:Bool=false,mapzenCapWater:Bool=false,liveSourceDisplay:Bool=false,liveCloudTurrets:Bool=false,liveCloudCamera:Bool=false,liveCockpitWisps:Bool=false,livePairedNormals:Bool=false,livePairedLand:Bool=false,sourceCloudHistory:Bool=false,originalOceanPhase:Bool=false,livePairedWaterReflection:Bool=false,livePairedWaterSun:Bool=false,livePairedWetTerrainSun:Bool=false,livePhotoMips:Bool=false,livePairedWaterFlash:Bool=false,sourceCloudVolumeKey:Bool=false,liveCityAerial:Bool=false,fixedPhotoMips:Bool=false,livePairedLandFlash:Bool=false,fixedTerrainNormals:Bool=false,rollingTerrainNormals:Bool=false,rollingPhotoMips:Bool=false,tierGeometricBump:Bool=false,showcaseCamera:Bool=false,sourcePackedTerrainSun:Bool=false,sourcePackedLandClimate:Bool=false,sourcePackedGroundLight:Bool=false,sourcePackedCloudShadow:Bool=false,sourcePackedLunarCloudShadow:Bool=false,sourcePackedMappedCloudKey:Bool=false,sourcePackedGeometricBump:Bool=false,sourcePackedThermal:[Int:SIMD2<Double>]?=nil,sourceCoveredPrecipitation:Bool=false,sourcePackedSpectralWater:Bool=false,sourcePackedCityAerial:[Int:Int]?=nil,sourcePackedCityIrradiance:[Int:Int]?=nil,sourcePackedCityRoof:[Int:Int]?=nil,sourcePackedCityStreet:[Int:Int]?=nil,sourcePackedCityCustomMaterial:Bool=false,sourcePackedHarborWet:[Int:Int]?=nil,sourcePackedHarborIrradiance:[Int:Int]?=nil,sourcePackedHarborPhoto:[Int:Int]?=nil,sourcePackedHarborSolar:[Int:Int]?=nil,sourcePackedHarborAerial:[Int:Int]?=nil,sourcePackedHarborCloud:[Int:Int]?=nil,sourcePackedCityCurvature:[Int:Int]?=nil,sourcePackedCityFocus:[Int:SIMD3<Double>]?=nil,sourcePackedCityShadowCadence:Bool=false,strictOpeningPhotoInput:StrictDryOpeningPhoto?=nil,strictDryInput:StrictOfflineDryMaterial?=nil,retainStrictCameraExposure:Bool=false) throws {
        guard scenery == nil || (experimentalHDR && useOriginalClouds && localOcean && !distantOcean &&
              !materialOptics && !controlRig && aircraft==nil && album==nil && worldInitial != nil &&
              worldInput==nil && terrainStream==nil && terrainCascade==nil && !clipmap &&
              !terrainBiome && !waterReflections && startingAncillary==nil &&
              outputTransform == .originalBrowser && sourceBloom) else {throw CloudRenderGraph.Issue.layout}
        if let scene=scenery {
            guard cloudSurfaceShadows==(scene.goldenLight?.directSun==true),
                  scene.goldenLight==nil || (scene.heldSurface && scene.shot.id=="golden-sky" &&
                      scene.start.weather == .goldenCumulus && scene.cloudPhase != nil) else {
                throw CloudRenderGraph.Issue.layout
            }
        }
        self.scenery=scenery
        if let ring=scenery?.outer {sceneryOuter=try SceneryOuterMetal(ring,photo:scenery?.outerPhoto,gpu:gpu)}
        else {sceneryOuter=nil}
        sceneryFineTerrain=try scenery?.fineTerrain.map {try SceneryFineTerrainMetal($0,gpu:gpu)}
        guard !liveGeographicWeather || (scenery==nil && experimentalHDR && useOriginalClouds && worldInitial != nil && worldInput?.acceptsFramingWindow==true)
        else {throw CloudRenderGraph.Issue.layout}
        guard mapzenCloudBoundary==nil || LiveCloudCoordinates.admitsMapzen(hdr:experimentalHDR,
            sourceClouds:useOriginalClouds,measuredStream:terrainStream != nil && terrain != nil,
            otherScene:liveGeographicWeather || worldInitial != nil || worldInput != nil || terrainCascade != nil ||
                openingFlyby != nil || album != nil || scenery != nil || nasaNight || localOcean)
        else {throw CloudRenderGraph.Issue.layout}
        guard !mapzenCurvature || MapzenCurvatureMetal.admits(mapzen:true,hasMesh:terrain != nil,hasStream:terrainStream != nil,
            otherScene:scenery != nil || worldInitial != nil || worldInput != nil || localOcean ||
                terrainCascade != nil || nasaNight || openingFlyby != nil || album != nil)
        else {throw TerrainStream.Issue.configuration}
        guard !mapzenWidePolar || (mapzenCurvature && clipmap && experimentalHDR && useOriginalClouds &&
            terrainStream != nil && terrain != nil && terrainCascade==nil && worldInitial==nil)
        else {throw TerrainStream.Issue.configuration}
        guard !mapzenCapWater || (mapzenWidePolar && !localOcean && !distantOcean && !waterReflections &&
              !polarArcticWater && !originalOceanPhase && !terrainBiome && !nasaNight && startingAncillary==nil)
        else {throw TerrainStream.Issue.configuration}
        self.mapzenWidePolar=mapzenWidePolar;self.mapzenCapWater=mapzenCapWater
        self.mapzenCloudBoundary=mapzenCloudBoundary
        guard standalonePolarCloudChart==nil || (experimentalHDR && useOriginalClouds &&
              !liveGeographicWeather && mapzenCloudBoundary==nil && scenery==nil && terrainStream==nil &&
              worldInput==nil && worldInitial?.level.dem==0 && worldInitial?.level.color==0 && openingFlyby==nil)
        else {throw PolarSurface.Issue.launch}
        guard sourceAlpineEntry==nil || (experimentalHDR && useOriginalClouds && profile == .light && clipmap &&
              aircraft != nil && controlRig && materialOptics && terrainCascade?.mid != nil && terrainCascade?.detail != nil &&
              worldInitial != nil && openingFlyby==nil && scenery==nil && terrainStream==nil && !localOcean)
        else {throw SourceAlpineEntry.Issue.localCoverage}
        guard (alpineDenseSource == nil) == (initialAlpineDense == nil),
              initialAlpineDense==nil || (sourceAlpineEntry != nil && rollingCascade?.sealedCohesive==true &&
                terrainCascade.map({initialAlpineDense?.matches($0)==true})==true && !localOcean && !waterReflections &&
                !rollingPackedDEM && !terrainBiome && baseAtlas==nil && outerDEM==nil && fineAtlases==nil &&
                rollingAtlasSource==nil && startingAtlas==nil && startingAncillary==nil &&
                !fixedTerrainNormals && !rollingTerrainNormals && !terrainHorizonShadows)
        else {throw TerrainCascade.Issue.invalid}
        guard (alpinePhotoSource == nil) == (initialAlpinePhoto == nil),
              initialAlpinePhoto==nil || (sourceAlpineEntry != nil && rollingCascade?.sealedCohesive==true &&
                terrainCascade.map({initialAlpinePhoto?.matches($0)==true})==true &&
                !localOcean && !waterReflections && !rollingPackedDEM && !terrainBiome && tropicalOverride==nil &&
                baseAtlas==nil && outerDEM==nil && fineAtlases==nil && rollingAtlasSource==nil &&
                startingAtlas==nil && startingAncillary==nil && !fixedPhotoMips && !rollingPhotoMips)
        else {throw TerrainCascade.Issue.invalid}
        guard sourceAlpineLand==(alpineDenseSource?.materialNormals==true),
              !sourceAlpineLand || AlpineLandMaterialMetal.admits(hdr:experimentalHDR,originalClouds:useOriginalClouds,
                sourceScene:sourceAlpineEntry != nil,photo:initialAlpinePhoto != nil,
                macroNormals:initialAlpineDense != nil,cloudShadows:cloudSurfaceShadows,
                excluded:terrainBiome || terrainHorizonShadows || cityShadows || nasaNight)
        else {throw CloudRenderGraph.Issue.layout}
        guard alpineMappedSurface==nil || (startingAncillary==nil &&
            AlpineMappedSurface.admits(land:sourceAlpineLand,localOcean:localOcean,reflection:waterReflections,harbor:cityReflections))
        else {throw AlpineMappedSurface.Issue.invalid}
        guard !alpineWaterClouds || ((alpineMappedSurface != nil || alpineInferredWater) &&
            !waterReflections && !livePairedWaterReflection &&
            !polarWaterClouds)
        else {throw AlpineMappedSurface.Issue.invalid}
        guard AlpineNightMetal.admitsGroundAtlas(requested:alpineUnmappedNight,source:sourceAlpineLand,
            mosaic:alpineNightLights != nil,mapShelf:alpineMappedSurface != nil,shore:alpineNightWater,
            isolated:!nasaNight && startingAncillary==nil,waterInference:alpineInferredWater)
        else {throw AlpineNightLights.Issue.local}
        guard !alpineNightWater || (!localOcean && !waterReflections)
        else {throw AlpineNightLights.Issue.local}
        guard AlpineMappedSurfaceMetal.admitsInference(requested:alpineInferredWater,source:sourceAlpineLand,
            hdr:experimentalHDR,clouds:useOriginalClouds)
        else {throw AlpineMappedSurface.Issue.invalid}
        self.alpineNightWater=alpineNightWater
        self.alpineNightLights=alpineNightLights;self.alpineUnmappedNight=alpineUnmappedNight
        self.alpineInferredWater=alpineInferredWater
        self.alpineWaterClouds=alpineWaterClouds
        self.alpineMappedSurface=alpineMappedSurface
        self.sourceAlpineLand=sourceAlpineLand
        self.alpinePhotoSource=alpinePhotoSource
        self.initialAlpinePhoto=initialAlpinePhoto;self.alpinePhoto=initialAlpinePhoto
        self.alpineDenseSource=alpineDenseSource
        self.initialAlpineDense=initialAlpineDense;self.alpineDense=initialAlpineDense
        self.sourceAlpineEntry=sourceAlpineEntry
        self.standalonePolarPhase=standalonePolarCloudChart != nil
        self.liveGeographicWeather=liveGeographicWeather || sourceAlpineEntry != nil || mapzenCloudBoundary != nil || standalonePolarCloudChart != nil
        let alpineAtmosphere=(liveSourceDisplay || liveCloudCamera || liveCloudTurrets) &&
            SourceAlpineEntry.admitsLivePhase(entry:sourceAlpineEntry,rings:terrainCascade,
                surface:worldInitial,sealed:rollingCascade?.sealedCohesive==true,clipmap:clipmap)
        guard !liveSourceDisplay || (scenery==nil && outputTransform == .originalBrowser &&
              FlightDisplayTransform.admitsLive(output:true,bloom:sourceBloom,hdr:experimentalHDR,
                  originalClouds:useOriginalClouds,localPair:worldInitial != nil && worldInput?.acceptsFramingWindow==true,
                  geographicWeather:liveGeographicWeather || alpineAtmosphere || mapzenCloudBoundary != nil || standalonePolarCloudChart != nil,
                  mapzenPhase:mapzenCloudBoundary != nil,polarPhase:standalonePolarCloudChart != nil,alpinePhase:alpineAtmosphere))
        else {throw CloudRenderGraph.Issue.layout}
        self.liveSourceDisplay=liveSourceDisplay
        self.liveCloudCamera=liveCloudCamera
        guard !sourceCloudVolumeKey || CloudVolumeKey.admits(hdr:experimentalHDR,originalClouds:useOriginalClouds,
            frozen:scenery != nil || openingFlyby != nil,
            sharedPreviewCache:(cloudSurfaceShadows && !livePairedWaterSun && !alpineWaterClouds) || waterReflections ||
                startingAncillary != nil) else {throw CloudRenderGraph.Issue.layout}
        self.sourceCloudVolumeKey=sourceCloudVolumeKey
        self.liveCockpitWisps=liveCockpitWisps
        guard CloudCameraResponse.admitsLive(camera:liveCloudCamera,turrets:liveCloudTurrets,wisps:liveCockpitWisps,
            hdr:experimentalHDR,originalClouds:useOriginalClouds,geographic:scenery==nil && (liveGeographicWeather || alpineAtmosphere))
        else {throw CloudRenderGraph.Issue.layout}
        liveTurrets=liveCloudTurrets ? LiveCloudTurrets():nil
        guard !liveSourceSky || (scenery==nil && FlightDaylightSkyMetal.admitsLive(hdr:experimentalHDR,originalClouds:useOriginalClouds))
        else {throw FlightDaylightSkyEncoder.Issue.inputs}
        self.liveSourceSky=liveSourceSky
        sceneryDaylightSky = scenery?.daylightSky==true || liveSourceSky
            ? try FlightDaylightSkyEncoder(device:gpu,celestial:liveSourceSky):nil
        sceneryShore=try scenery?.shoreRaster.map {(try $0.upload(gpu),$0.evidence)}
        guard pairedPhotoRaster == nil || (experimentalHDR && worldInitial != nil && !distantOcean && !waterReflections &&
               harborScene==nil && !cityReflections && startingAncillary==nil && terrainStream==nil && worldInput==nil &&
               terrainCascade==nil && rollingCascade==nil && !clipmap && !terrainBiome && baseAtlas==nil && startingAtlas==nil)
        else {throw CloudRenderGraph.Issue.layout}
        pairedPhoto=try pairedPhotoRaster.map {(try $0.upload(gpu),$0.evidence)}
        if scenery?.ridgePhotoLand != nil {
            guard let scene=scenery,scene.shot.id=="ridge-light",scene.landLighting,scene.daylightSky,
                  scene.start.weather == .skyClear,sceneryFineTerrain != nil,localOcean,
                  let (texture,proof)=pairedPhoto,texture.width==2048,texture.height==2048,
                  texture.mipmapLevelCount==12,texture.pixelFormat == .rgba8Unorm_srgb,
                  proof.width==2048,proof.height==2048,scene.pairedWaterOptics==false else {
                throw CloudRenderGraph.Issue.layout
            }
        }
        guard !sourceOceanTerrainSun || (experimentalHDR && localOcean && worldInitial.map(PairedWaterSunMetal.admits)==true &&
               !distantOcean && !waterReflections && harborScene==nil && !cityReflections && startingAncillary==nil &&
               terrainStream==nil && worldInput==nil && terrainCascade==nil && rollingCascade==nil &&
               !clipmap && !terrainBiome && baseAtlas==nil && startingAtlas==nil) else {
            throw CloudRenderGraph.Issue.layout
        }
        self.sourceOceanTerrainSun=sourceOceanTerrainSun
        guard !(sourcePackedTerrainSun || sourcePackedLandClimate || sourcePackedGroundLight) || (experimentalHDR && useOriginalClouds && worldInitial != nil &&
              startingAtlas != nil && clipmap && terrainBiome && rollingPackedDEM) else {throw CloudRenderGraph.Issue.layout}
        self.sourcePackedTerrainSun=sourcePackedTerrainSun
        self.sourcePackedLandClimate=sourcePackedLandClimate
        self.sourcePackedGroundLight=sourcePackedGroundLight
        guard !sourcePackedCloudShadow || (experimentalHDR && useOriginalClouds && worldInitial != nil &&
              startingAtlas != nil && clipmap && terrainBiome && rollingPackedDEM && cloudSurfaceShadows &&
              !sourceCloudVolumeKey) else {throw CloudRenderGraph.Issue.layout}
        self.sourcePackedCloudShadow=sourcePackedCloudShadow
        guard !sourcePackedMappedCloudKey || sourcePackedLunarCloudShadow,
              !sourcePackedLunarCloudShadow || (sourcePackedCloudShadow &&
              sourcePackedMappedCloudKey==(startingAncillary != nil) &&
              !waterReflections && !livePairedWaterReflection) else {throw CloudRenderGraph.Issue.layout}
        self.sourcePackedLunarCloudShadow=sourcePackedLunarCloudShadow
        self.sourcePackedMappedCloudKey=sourcePackedMappedCloudKey
        guard !sourcePackedGeometricBump || (experimentalHDR && useOriginalClouds && clipmap && terrainBiome &&
              rollingPackedDEM && startingAtlas?.values.count==3 && worldInitial != nil && terrainCascade != nil &&
              scenery==nil && worldInput==nil && rollingCascade==nil &&
              !fixedTerrainNormals && !rollingTerrainNormals && !tierGeometricBump)
        else {throw CloudRenderGraph.Issue.layout}
        self.sourcePackedGeometricBump=sourcePackedGeometricBump
        guard sourcePackedThermal==nil || (sourcePackedThermal?.isEmpty==false && sourcePackedTerrainSun &&
              sourcePackedGroundLight && sourcePackedLunarCloudShadow && !hydrothermal && !localOcean &&
              worldInput==nil && scenery==nil && rollingCascade==nil)
        else {throw CloudRenderGraph.Issue.layout}
        self.sourcePackedThermal=sourcePackedThermal
        guard !sourceCoveredPrecipitation || (experimentalHDR && useOriginalClouds && showcaseCamera &&
              rollingPackedDEM && startingAtlas != nil && !exteriorRain && !stormVisual && !wingSpill && scenery==nil)
        else {throw CloudRenderGraph.Issue.layout}
        self.sourceCoveredPrecipitation=sourceCoveredPrecipitation
        guard !sourcePackedSpectralWater || (experimentalHDR && useOriginalClouds && clipmap && terrainBiome &&
              rollingPackedDEM && startingAtlas?.values.count==3 && startingAncillary != nil && worldInitial != nil &&
              worldInput==nil && rollingCascade==nil && scenery==nil && !localOcean && !distantOcean)
        else {throw CloudRenderGraph.Issue.layout}
        self.sourcePackedSpectralWater=sourcePackedSpectralWater
        guard sourcePackedCityAerial==nil || (sourceTerrainAerial && startingAncillary != nil && startingAtlas != nil &&
              rollingPackedDEM && clipmap && !liveCityAerial && !localOcean && !photoFacades && scenery==nil && worldInput==nil)
        else {throw CloudRenderGraph.Issue.layout}
        self.sourcePackedCityAerial=sourcePackedCityAerial
        guard (sourcePackedCityIrradiance==nil && sourcePackedCityRoof==nil) ||
              (experimentalHDR && useOriginalClouds && startingAncillary != nil && startingAtlas != nil &&
               rollingPackedDEM && clipmap && terrainBiome && !localOcean && !photoFacades && scenery==nil &&
               worldInput==nil && rollingCascade==nil && (sourcePackedCityIrradiance==nil || sourcePackedGroundLight))
        else {throw CloudRenderGraph.Issue.layout}
        guard sourcePackedCityStreet==nil || (sourcePackedCityCurvature != nil && sourcePackedCityRoof != nil &&
              sourcePackedCityIrradiance != nil) else {throw CloudRenderGraph.Issue.layout}
        self.sourcePackedCityIrradiance=sourcePackedCityIrradiance;self.sourcePackedCityRoof=sourcePackedCityRoof
        guard !sourcePackedCityCustomMaterial || sourcePackedCityStreet != nil else {throw CloudRenderGraph.Issue.layout}
        self.sourcePackedCityStreet=sourcePackedCityStreet
        guard sourcePackedHarborWet==nil || (experimentalHDR && useOriginalClouds && startingAncillary != nil &&
              startingAtlas != nil && rollingPackedDEM && clipmap && !localOcean && worldInput==nil && rollingCascade==nil)
        else {throw CloudRenderGraph.Issue.layout}
        guard sourcePackedHarborIrradiance==nil || (sourcePackedHarborWet != nil && sourcePackedCityIrradiance != nil)
        else {throw CloudRenderGraph.Issue.layout}
        guard sourcePackedHarborPhoto==nil || (sourcePackedHarborIrradiance != nil && sourcePackedCityStreet != nil)
        else {throw CloudRenderGraph.Issue.layout}
        self.sourcePackedHarborWet=sourcePackedHarborWet;self.sourcePackedHarborIrradiance=sourcePackedHarborIrradiance
        guard sourcePackedHarborSolar==nil || (sourcePackedHarborSolar==sourcePackedHarborPhoto &&
              sourcePackedHarborPhoto != nil && sourcePackedCityShadowCadence)
        else {throw CloudRenderGraph.Issue.layout}
        guard sourcePackedHarborAerial==nil || (sourcePackedHarborAerial==sourcePackedHarborPhoto &&
              sourcePackedHarborPhoto != nil && sourcePackedCityAerial != nil && sourceTerrainAerial)
        else {throw CloudRenderGraph.Issue.layout}
        self.sourcePackedHarborPhoto=sourcePackedHarborPhoto;self.sourcePackedHarborSolar=sourcePackedHarborSolar
        guard sourcePackedHarborCloud==nil || (sourcePackedHarborCloud==sourcePackedHarborSolar &&
              sourcePackedHarborSolar != nil && sourcePackedLunarCloudShadow && sourcePackedMappedCloudKey)
        else {throw CloudRenderGraph.Issue.layout}
        self.sourcePackedHarborAerial=sourcePackedHarborAerial;self.sourcePackedHarborCloud=sourcePackedHarborCloud
        guard (sourcePackedCityCurvature==nil && sourcePackedCityFocus==nil) || (experimentalHDR && useOriginalClouds && startingAncillary != nil &&
              startingAtlas != nil && clipmap && rollingPackedDEM && terrainBiome && !localOcean && !distantOcean &&
              scenery==nil && worldInput==nil && rollingCascade==nil)
        else {throw CloudRenderGraph.Issue.layout}
        guard !sourcePackedCityShadowCadence || (sourcePackedCityCurvature != nil && sourcePackedCityFocus != nil)
        else {throw CloudRenderGraph.Issue.layout}
        self.sourcePackedCityCurvature=sourcePackedCityCurvature;self.sourcePackedCityFocus=sourcePackedCityFocus
        self.sourcePackedCityShadowCadence=sourcePackedCityShadowCadence
        self.polarAerial=polarAerial
        let mapzenAerial=liveTerrainAerial && TerrainAerialMetal.admitsMapzen(curved:mapzenCurvature,
            measured:terrain != nil,stream:terrainStream != nil,
            otherSource:scenery != nil || worldInitial != nil || worldInput != nil ||
                terrainCascade != nil || localOcean || distantOcean || nasaNight || startingAncillary != nil)
        self.mapzenAerial=mapzenAerial
        let analyticPolarAerial=TerrainAerialMetal.admitsAnalyticPolar(
            known:polarAerial && scenery==nil && worldInput==nil && terrainStream==nil && rollingCascade==nil &&
                  startingAncillary==nil && worldInitial?.mesh.origin==terrainCascade?.far.mesh.origin &&
                  worldInitial?.mesh.heights==terrainCascade?.far.mesh.heights &&
                  worldInitial?.rgba==terrainCascade?.far.surface.rgba,
            clipmap:clipmap,far:worldInitial?.mesh.count,
            mid:terrainCascade?.mid?.mesh.count,detail:terrainCascade?.detail?.mesh.count)
        let admittedAlpineAerial=liveTerrainAerial && sourceAlpineLand && TerrainAerialMetal.admitsSourceAlpine(
            phase:SourceAlpineEntry.admitsLivePhase(entry:sourceAlpineEntry,rings:terrainCascade,surface:worldInitial,
                sealed:rollingCascade?.sealedCohesive==true,clipmap:clipmap),
            material:sourceAlpineLand,dense:initialAlpineDense != nil,photo:initialAlpinePhoto != nil)
        guard !sourceTerrainAerial || (experimentalHDR && (worldInitial != nil || mapzenAerial) && !distantOcean) else {throw CloudRenderGraph.Issue.layout}
        guard !liveTerrainAerial || (scenery==nil && sourceTerrainAerial &&
            TerrainAerialMetal.admitsLive(hdr:experimentalHDR,originalClouds:useOriginalClouds,
                localPair:worldInput?.acceptsFramingWindow==true && worldInitial != nil,proceduralHorizon:distantOcean,
                fixedCascade:TerrainAerialMetal.admitsFixedCascade(farPair:terrainCascade != nil && worldInitial != nil,
                    midPair:terrainCascade?.mid != nil,detailPair:terrainCascade?.detail != nil,rolling:rollingCascade != nil,clipmap:clipmap),
                cohesiveCascade:TerrainAerialMetal.admitsCohesiveCascade(farPair:terrainCascade != nil && worldInitial != nil,
                    midPair:terrainCascade?.mid?.opacity==1,detailPair:terrainCascade?.detail?.opacity==1,
                    sealedRolling:rollingCascade?.sealedCohesive==true,clipmap:clipmap),analyticPolar:analyticPolarAerial,
                mapzenElevation:mapzenAerial,sourceAlpine:admittedAlpineAerial))
        else {throw CloudRenderGraph.Issue.layout}
        self.sourceTerrainAerial=sourceTerrainAerial
        self.liveTerrainAerial=liveTerrainAerial
        guard !liveCityAerial || (scenery==nil && startingAncillary==nil &&
            TerrainAerialMetal.admitsCity(liveAerial:liveTerrainAerial,localVectors:worldInput?.hasLocalVectors==true,
                hasBuildings:worldInitial?.buildings.isEmpty==false,drawsBuildings:!localOcean || cityReflections))
        else {throw CloudRenderGraph.Issue.layout}
        self.liveCityAerial=liveCityAerial
        let admittedPairedLand=scenery==nil &&
            LivePairedTerrainNormalMetal.admitsLaunch(hdr:experimentalHDR,originalClouds:useOriginalClouds,
                localPair:worldInput?.acceptsFramingWindow==true && worldInitial != nil,
                otherTerrainShader:distantOcean || waterReflections || terrainBiome || terrainCascade != nil ||
                    clipmap || harborScene != nil || cityReflections || startingAncillary != nil)
        guard (!livePairedNormals || admittedPairedLand) && (!livePairedLand ||
              LivePairedLandLightingMetal.admitsLaunch(pairedNormals:admittedPairedLand,
                  classifiedPair:worldInput?.hasWaterCoverage==true,originalOcean:localOcean))
        else {throw CloudRenderGraph.Issue.layout}
        guard !livePhotoMips || (livePairedLand && admittedPairedLand && worldInitial.map { $0.mesh.count==129 || $0.mesh.count==257 }==true)
        else {throw CloudRenderGraph.Issue.layout}
        self.livePairedNormals=livePairedNormals;self.livePairedLand=livePairedLand;self.livePhotoMips=livePhotoMips
        guard !sourceCloudHistory || LiveCloudHistoryConditions.admits(hdr:experimentalHDR,
            sourceClouds:useOriginalClouds,interactive:scenery==nil && startingAncillary==nil) else {
            throw CloudRenderGraph.Issue.layout
        }
        self.sourceCloudHistory=sourceCloudHistory;sourceHistoryRegion=terrain?.region?.rawValue
        guard !originalOceanPhase || (scenery==nil && experimentalHDR && worldInput?.acceptsFramingWindow==true &&
              worldInitial != nil && localOcean && !distantOcean && harborScene==nil && startingAncillary==nil)
        else {throw CloudRenderGraph.Issue.layout}
        self.originalOceanPhase=originalOceanPhase
        let admittedPairedWater=LivePairedWaterReflectionMetal.admits(hdr:experimentalHDR,
            sourceClouds:useOriginalClouds,classifiedPair:worldInitial != nil &&
                worldInput?.acceptsFramingWindow==true && worldInput?.hasWaterCoverage==true,
            localWater:localOcean,otherMaterial:scenery != nil || distantOcean || waterReflections ||
                terrainCascade != nil || clipmap || terrainBiome || harborScene != nil ||
                cityReflections || startingAncillary != nil)
        guard !livePairedWaterReflection || admittedPairedWater else {throw CloudRenderGraph.Issue.layout}
        guard !livePairedWaterSun || LivePairedWaterSunMetal.admits(pairedWater:admittedPairedWater,
            cloudReceiver:cloudSurfaceShadows) else {throw CloudRenderGraph.Issue.layout}
        guard !livePairedWetTerrainSun || admittedPairedWater else {throw CloudRenderGraph.Issue.layout}
        guard !livePairedWaterFlash || LivePairedWaterFlashMetal.admits(classifiedPair:admittedPairedWater,storm:stormVisual)
        else {throw CloudRenderGraph.Issue.layout}
        self.livePairedWaterFlash=livePairedWaterFlash
        guard !livePairedLandFlash || LivePairedLandFlashMetal.admits(admittedLand:livePairedLand,storm:stormVisual)
        else {throw CloudRenderGraph.Issue.layout}
        self.livePairedLandFlash=livePairedLandFlash
        self.livePairedWaterReflection=livePairedWaterReflection
        self.livePairedWaterSun=livePairedWaterSun;self.livePairedWetTerrainSun=livePairedWetTerrainSun
        self.outputTransform=outputTransform;self.sourceBloom=sourceBloom
        paintedAirliner=airlinerPaint?.evidence
        self.rollingAtlasSource=rollingAtlasSource;self.rollingPackedDEM=rollingPackedDEM
        directedAncillary=startingAncillary
        self.startingAtlas=startingAtlas;self.rollingAtlas=startingAtlas
        terrainBaseAtlas=try baseAtlas.map {try TerrainBaseAtlasMetal.upload($0,device:gpu)}
        terrainFineAtlases=try fineAtlases.map {
            (try TerrainBaseAtlasMetal.upload($0.mid,device:gpu,fine:true),
             try TerrainBaseAtlasMetal.upload($0.detail,device:gpu,fine:true))
        }
        skirtDem=try outerDEM.map { grid in
            guard grid.count==TerrainOuterSkirt.side*TerrainOuterSkirt.side,
                  let b=grid.withUnsafeBytes({gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)})
            else {throw TerrainBaseAtlas.Issue.layout}
            return b
        }
        self.terrainStream=terrainStream
        hdrRequested=experimentalHDR
        self.wingSpill=wingSpill
        self.stormVisual=stormVisual;flashOverride=reducedFlashes;self.localOcean=localOcean;self.distantOcean=distantOcean;self.tropicalOverride=tropicalOverride;self.waterReflections=waterReflections
        surfaceInput=worldInput
        let hasFixedSourceArm=fixedPhotoMips || fixedTerrainNormals
        let hasTierSourceArm=hasFixedSourceArm || rollingTerrainNormals || rollingPhotoMips
        guard !hasFixedSourceArm || (worldInput==nil && scenery==nil && startingAncillary==nil &&
            worldInitial?.rgba==terrainCascade?.far.surface.rgba && worldInitial?.mesh.heights==terrainCascade?.far.mesh.heights &&
            worldInitial?.mesh.origin==terrainCascade?.far.mesh.origin && worldInitial?.mesh.spacing==terrainCascade?.far.mesh.spacing &&
            TerrainImageTapsMetal.admitsFixedSampling(hdr:experimentalHDR,sourceClouds:useOriginalClouds,biome:terrainBiome,
                far:worldInitial?.mesh.count,mid:terrainCascade?.mid?.mesh.count,detail:terrainCascade?.detail?.mesh.count,
                otherSource:rollingCascade != nil || clipmap || rollingPackedDEM || localOcean || waterReflections ||
                    baseAtlas != nil || fineAtlases != nil || startingAtlas != nil)) else {throw TerrainCascade.Issue.invalid}
        guard !(rollingTerrainNormals || rollingPhotoMips) || (worldInput==nil && scenery==nil && startingAncillary==nil &&
            rollingCascade?.sealedCohesive==true && !hasFixedSourceArm &&
            terrainCascade?.mid?.opacity==1 && terrainCascade?.detail?.opacity==1 &&
            worldInitial?.rgba==terrainCascade?.far.surface.rgba && worldInitial?.mesh.heights==terrainCascade?.far.mesh.heights &&
            worldInitial?.mesh.origin==terrainCascade?.far.mesh.origin && worldInitial?.mesh.spacing==terrainCascade?.far.mesh.spacing &&
            TerrainImageTapsMetal.admitsFixedSampling(hdr:experimentalHDR,sourceClouds:useOriginalClouds,biome:terrainBiome,
                far:worldInitial?.mesh.count,mid:terrainCascade?.mid?.mesh.count,detail:terrainCascade?.detail?.mesh.count,
                otherSource:clipmap || rollingPackedDEM || localOcean || waterReflections ||
                    baseAtlas != nil || fineAtlases != nil || startingAtlas != nil || rollingAtlasSource != nil))
        else {throw TerrainCascade.Issue.invalid}
        let photoField=fixedPhotoMips || rollingPhotoMips
        self.tierPhotoMips=photoField
        guard !tierGeometricBump || TerrainBiomeMetal.admitsGeometricBump(fixed:fixedTerrainNormals,rolling:rollingTerrainNormals)
        else {throw TerrainCascade.Issue.invalid}
        let normalField=fixedTerrainNormals || rollingTerrainNormals
        sourceTierMacroNormals=normalField
        guard !polarNormals || (experimentalHDR && useOriginalClouds && terrainStream==nil && worldInput==nil &&
            scenery==nil && clipmap && !mapzenWidePolar && !normalField && !photoField &&
            worldInitial?.mesh.count==PolarSurface.side && terrainCascade != nil)
        else {throw TerrainCascade.Issue.invalid}
        guard !polarTerrainSun || (polarNormals && !terrainHorizonShadows && !terrainBiome && !rollingPackedDEM)
        else {throw TerrainCascade.Issue.invalid}
        guard !polarLandMaterial || (polarTerrainSun && !polarArcticWater && !localOcean && !nasaNight &&
            !cityShadows && !cityReflections && !livePairedLand && startingAncillary==nil)
        else {throw TerrainCascade.Issue.invalid}
        guard !polarDetailProfile || (experimentalHDR && useOriginalClouds && clipmap && terrainCascade != nil &&
              terrainStream==nil && worldInput==nil && scenery==nil && !mapzenWidePolar)
        else {throw TerrainCascade.Issue.invalid}
        self.polarDetailProfile=polarDetailProfile
        self.polarLandMaterial=polarLandMaterial
        self.polarNormals=polarNormals
        guard !sourcePackedPolarWater || (startingPolarPackedFar?.kind == .arctic && localOcean && polarArcticWater &&
                                          polarNormals && !polarLandMaterial)
        else {throw PolarSurface.Issue.launch}
        if let startingPolarPackedMid {
            guard experimentalHDR,useOriginalClouds,clipmap,(!localOcean || sourcePackedPolarWater),(!polarArcticWater || sourcePackedPolarWater),
                  (!polarLandMaterial || startingPolarPackedFar != nil),!terrainBiome,!rollingPackedDEM,mapzenCloudBoundary==nil,
                  scenery==nil,worldInput==nil,terrainStream==nil,startingAncillary==nil,
                  let mid=terrainCascade?.mid,startingPolarPackedMid.matches(startingPolarPackedMid.kind,mid:mid)
            else {throw PolarSurface.Issue.launch}
            initialPolarPackedMid=try PolarPackedMidMetal(startingPolarPackedMid,gpu:gpu)
        } else {initialPolarPackedMid=nil}
        polarPackedMid=initialPolarPackedMid
        if let startingPolarPackedDetail {
            guard let startingPolarPackedMid,polarDetailProfile,startingPolarPackedDetail.kind==startingPolarPackedMid.kind,
                  let near=terrainCascade?.detail,PolarBandReuse.matches(startingPolarPackedDetail.source,ring:near)
            else {throw PolarSurface.Issue.launch}
            initialPolarPackedDetail=try PolarPackedDetailMetal(startingPolarPackedDetail,gpu:gpu)
        } else {initialPolarPackedDetail=nil}
        polarPackedDetail=initialPolarPackedDetail
        if let startingPolarPackedFar {
            guard let startingPolarPackedDetail,startingPolarPackedFar.kind==startingPolarPackedDetail.kind,
                  (!polarLandMaterial || startingPolarPackedFar.kind == .antarctic),!livePairedLand,let far=terrainCascade?.far,PolarBandReuse.matches(startingPolarPackedFar.source,ring:far)
            else {throw PolarSurface.Issue.launch}
            initialPolarPackedFar=try PolarPackedFarMetal(startingPolarPackedFar,gpu:gpu)
        } else {initialPolarPackedFar=nil}
        polarPackedFar=initialPolarPackedFar
        let admittedCascade=try terrainCascade.map {
            try TerrainCascadeMetal($0,gpu:gpu,sourcePhotography:photoField,sourceNormals:normalField ? $0:nil,polarNormals:polarNormals)
        }
        guard !polarArcticWater || (experimentalHDR && useOriginalClouds && localOcean && clipmap &&
            !distantOcean && !waterReflections && worldInitial?.mesh.count==PolarSurface.side &&
            worldInput==nil && terrainStream==nil && rollingCascade==nil && admittedCascade?.mid != nil &&
            admittedCascade?.detail != nil) else {throw PolarSurface.Issue.launch}
        guard !polarWaterClouds || (polarArcticWater && !livePairedWaterReflection && !sourceCloudVolumeKey &&
              scenery==nil && startingAncillary==nil && harborScene==nil && !cityReflections)
        else {throw PolarSurface.Issue.launch}
        self.polarWaterClouds=polarWaterClouds
        self.polarArcticWater=polarArcticWater
        self.terrainCascade=admittedCascade
        self.initialTerrainCascade=admittedCascade
        self.rollingCascade=rollingCascade;self.adaptiveCascades=adaptiveCascades
        self.terrainClipmap=clipmap ? try TerrainClipmapMetal(gpu:gpu) : nil
        self.nightLights=nasaNight ? try NightEmissionMetal(device:gpu) : nil
        let world=try worldInitial.map {try SurfaceMetal($0,gpu:gpu,sourcePhotography:livePhotoMips || photoField)}
        initialSurface=world;surface=world
        if let dry=strictDryInput,let world,experimentalHDR,useOriginalClouds,worldInput?.acceptsFramingWindow==true,
           scenery==nil,startingAncillary==nil,terrainCascade==nil,!clipmap,!terrainBiome,!localOcean,
           !distantOcean,!waterReflections,!cityShadows,!cityReflections,!cloudSurfaceShadows,!terrainHorizonShadows,
           !nasaNight,!livePairedLand,!livePairedNormals,let mask=dry.upload(gpu) {
            strictDryPair=(dry.pair,world.heights,world.color,mask)
            let node=worldInput.flatMap {
                StrictDryPhotoFootprint.Immutable(dry,anchor:$0.anchor,surface:world,gpu:gpu)
            }
            strictDryPhotograph=node
            if node != nil,let photo=strictOpeningPhotoInput,let input=worldInput,openingFlyby==nil {
                strictDryOpeningPhoto=StrictDryOpeningPhoto.Immutable(photo,dry:dry,stream:input.stream,
                    anchor:input.anchor,surface:world,mask:mask,gpu:gpu)
            } else {strictDryOpeningPhoto=nil}
        } else {strictDryPair=nil;strictDryPhotograph=nil;strictDryOpeningPhoto=nil}
        if world != nil {worldStatus="\nWorld: base tiles · local"}
        let dummy=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:1,height:1,mipmapped:false)
        dummy.storageMode = .shared;dummy.usage = .shaderRead
        guard let placeholder=gpu.makeTexture(descriptor:dummy) else {throw SurfaceStream.Issue.invalid}
        terrainPlaceholder=placeholder
        self.airframeClip=airframeClip
        animatedAircraft=(airframeClip != nil || controlRig) ? aircraft : nil
        visiblePaintModel=aircraft
        controlRigEnabled=controlRig;self.materialOptics=materialOptics;self.airbusExteriorOptics=airbusExteriorOptics
        pilotEye=aircraft?.pilotEye ?? SIMD3(0,1.12,0)
        geoAnchor=terrain?.anchor;startingAnchor=terrain?.anchor
        self.album=album
        self.flightSound=flightSound
        self.openingFlyby=openingFlyby
        self.profile=profile;initialProfile=profile
        let mesh = terrain?.mesh ?? worldInitial?.mesh
        self.mesh = mesh
        initialMesh=mesh
        let spawn = terrain?.spawn ?? .zero
        heroPosition=spawn
        let start=FixedWing.departure(tuning:profile.tuning,point:spawn,yaw:terrain?.yaw ?? 0,
                                      altitude:5000,waypoints:terrain?.route ?? [],
                                      elevation:{ mesh?.height(at:$0) ?? (mesh == nil ? Scene.height($0.x,$0.y) : 0) },
                                      regionalMax:{ mesh?.maximum(near:$0,radius:$1) })
        let first=sourceAlpineEntry?.flight ?? start
        flight=first;startingFlight=first
        startingWeather=useOriginalClouds ? .goldenCumulus : .skyClear
        super.init(frame: .zero, device: gpu)
        if materialOptics,aircraft != nil,useOriginalClouds {
            aircraftEnvironment=try? AircraftEnvironmentMetal.Live(device:gpu)
        }
        if controlRig,let aircraft {
            let coverage=aircraft.rigCoverage(profile)
            rigStatus="\nControl rig: \(coverage.bound.count) bound, \(coverage.absent.count) missing"
        }
        if let aircraft,aircraft.appliedFinishAccents>0 {rigStatus+="\nLivery: \(aircraft.appliedFinishAccents) named paint accents · local skin unchanged"}
        if let aircraft,!aircraft.cirrusAtlasSurfaces.isEmpty {rigStatus+="\nCirrus source atlas: seven local originals"}
        framebufferOnly=(album==nil)
        self.cityReflections=cityReflections
        if photoFacades {photoFacadeStage=CityFacadeReflectionMetal()}
        if cityShadows {cityShadow=try CityShadowMetal(gpu)}
        else if startingAncillary != nil {cityShadow=try? CityShadowMetal(gpu)}
        let indexedCityShadow=cityShadow != nil
        colorPixelFormat = .bgra8Unorm
        depthStencilPixelFormat = .depth32Float
        queue = gpu.makeCommandQueue()
        let heights = mesh?.heights ?? [0]
        samples = heights.withUnsafeBytes {
            gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)
        }
        if let world {samples=world.heights}
        initialSamples=samples
        guard samples != nil else { throw NSError(domain:"TailfinMetal",code:2) }
        func makeScene(_ shadows:Bool,_ horizon:Bool,_ biome:Bool=false,strictDry:Bool=false,
                       strictAerial:Bool=false,strictDryCloud:Bool=false,strictDryMips:Bool=false,
                       strictDryOpening:Bool=false,surveyProjection:Bool?=nil)throws->(MTLLibrary,VectorBuildingsMetal.Pipelines?) {
            let surveyNear=surveyProjection ?? strictSurveyProjectionAvailable
            let source=Scene.shader(useOriginalClouds:useOriginalClouds,localOcean:localOcean,
                reflections:waterReflections,harbor:harborScene != nil || cityReflections,cascades:terrainCascade != nil || mapzenWidePolar,
                clipmap:clipmap,nasaNight:nasaNight || startingAncillary != nil,cityShadows:indexedCityShadow,cloudShadows:shadows,terrainShadows:horizon,biome:biome,outerSkirt:biome && outerDEM != nil,packedDEM:biome && rollingPackedDEM,alpineDense:initialAlpineDense != nil,alpinePhoto:initialAlpinePhoto != nil,alpineLand:sourceAlpineLand,alpineMappedWater:alpineMappedSurface != nil,alpineInferredWater:alpineInferredWater,alpineWaterClouds:alpineWaterClouds,alpineNight:alpineNightLights != nil,alpineNightWater:alpineNightWater,captureAncillary:startingAncillary != nil,aircraftEnvironment:aircraftEnvironment != nil,airbusExterior:airbusExteriorOptics,airbusSelfShadow:airbusSelfShadowOptics,sourceTerrainAerial:sourceTerrainAerial,sourceOceanTerrainSun:sourceOceanTerrainSun,pairedPhotoRaster:pairedPhoto != nil,sceneryFar:scenery.map {_ in SceneryCapture.clip[1]},sourceTerrainNormals:scenery?.normals==true,sourcePairedLand:scenery?.landLighting==true,sceneryShore:sceneryShore != nil,shoreSurvey:scenery?.shoreSurvey==true,livePairedNormals:livePairedNormals,livePairedLand:livePairedLand,originalOceanPhase:originalOceanPhase,livePairedWaterReflection:livePairedWaterReflection || scenery?.goldenLight?.reflectedClouds==true,livePairedWaterSun:livePairedWaterSun,livePairedWetTerrainSun:livePairedWetTerrainSun,livePhotoMips:livePhotoMips,livePairedWaterFlash:livePairedWaterFlash,fixedPhotoMips:photoField,livePairedLandFlash:livePairedLandFlash,fixedTerrainNormals:normalField,tierGeometricBump:tierGeometricBump || sourcePackedGeometricBump || polarLandMaterial,ridgeWaterReceiver:scenery?.ridgeWaterReceiver==true,sourcePackedTerrainSun:sourcePackedTerrainSun,sourcePackedCloudShadow:sourcePackedCloudShadow,sourcePackedThermal:sourcePackedThermal != nil,sourcePackedSpectralWater:sourcePackedSpectralWater,polarLandMaterial:polarLandMaterial,polarWaterClouds:polarWaterClouds,mapzenCapWater:mapzenCapWater,polarPackedMid:startingPolarPackedMid != nil,polarPackedDetail:startingPolarPackedDetail != nil,polarPackedFar:startingPolarPackedFar != nil,strictDryMaterial:strictDry,strictDryAerial:strictAerial,strictDryCloud:strictDryCloud)
            let fineShader=sceneryFineTerrain == nil ? "":"\n"+SceneryFineTerrainMetal.source
            var inletPrefix=scenery?.pairedWaterOptics==true ?
                "#define TAILFIN_INLET_MAPPED_WATER 1\n"+(scenery?.inletTransition?.prefix ?? ""):""
            if alpineUnmappedNight {inletPrefix+="#define TAILFIN_ALPINE_UNMAPPED_NIGHT 1\n"}
            if polarArcticWater || mapzenCapWater {inletPrefix+="#define TAILFIN_POLAR_WATER 1\n"}
            if mapzenCapWater {inletPrefix+="#define TAILFIN_MAPZEN_CAP_WATER 1\n"}
            if polarNormals {inletPrefix+="#define TAILFIN_POLAR_NORMALS 1\n"}
            if polarTerrainSun {inletPrefix+="#define TAILFIN_POLAR_TERRAIN_SUN 1\n"}
            if sourcePackedPolarWater {inletPrefix+="#define TAILFIN_POLAR_PACKED_WATER 1\n"}
            if mapzenCurvature {inletPrefix+="#define TAILFIN_MAPZEN_CURVATURE 1\n"}
            if strictDry && strictDryMips {inletPrefix+="#define TAILFIN_STRICT_DRY_PHOTO 1\n"}
            if strictDry && strictDryMips && strictDryOpening {inletPrefix+="#define TAILFIN_STRICT_DRY_OPENING_PHOTO 1\n"}
            if surveyNear {inletPrefix+="#define TAILFIN_STRICT_SURVEY_NEAR 1\n"}
            if scenery?.ridgePhotoLand == .original { inletPrefix+="#define TAILFIN_RIDGE_PHOTO_LAND_MATERIAL 1\n" }
            if let factor=scenery?.goldenLight {
                if factor.directSun { inletPrefix+="#define TAILFIN_HELD_DIRECT_SUN 1\n" }
                if factor.reflectedClouds { inletPrefix+="#define TAILFIN_HELD_CLOUD_REFLECTION 1\n" }
            }
            let scene=try gpu.makeLibrary(source:inletPrefix+source+(sceneryOuter == nil ? "":"\n"+SceneryOuterMetal.source(photo:scenery?.outerPhoto != nil,seam:scenery?.outerSeam==true))+fineShader,options:nil)
            let buildings=worldInput?.hasLocalVectors==true || startingAncillary != nil
                ? try VectorBuildingsMetal.pipelines(gpu,cityShadows:indexedCityShadow,cloudShadows:shadows,photoFacades:photoFacades,sourceAerial:liveCityAerial || sourcePackedCityAerial != nil,sourceCoveredLight:sourcePackedCityIrradiance != nil,sourceCoveredRoof:sourcePackedCityRoof != nil,sourceCoveredStreet:sourcePackedCityStreet != nil,sourceCoveredCustom:sourcePackedCityCustomMaterial,
                    strictSurveyNear:surveyNear):nil
            return (scene,buildings)
        }
        func readySurveyFamily(_ library:MTLLibrary)throws->Bool {
            // Check the same HDR opaque and depth-tested blended descriptors
            // before making the original near plane available to any writer.
            // Vector PSOs are already built by makeScene when local vectors can draw.
            for (vertex,fragment,blended) in [("terrain","hdrLandscape",false),
                    ("aircraftVertex","aircraftFragment",false),("aircraftVertex","aircraftFragment",true)] {
                let d=MTLRenderPipelineDescriptor()
                guard let v=library.makeFunction(name:vertex),let f=library.makeFunction(name:fragment)
                else {throw CloudRenderGraph.Issue.pipeline}
                d.vertexFunction=v;d.fragmentFunction=f;d.depthAttachmentPixelFormat=depthStencilPixelFormat
                let color=d.colorAttachments[0]!
                color.pixelFormat = .rgba16Float;color.isBlendingEnabled=blended
                if blended {
                    color.sourceRGBBlendFactor = .sourceAlpha
                    color.destinationRGBBlendFactor = .oneMinusSourceAlpha
                    color.sourceAlphaBlendFactor = .one
                    color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                }
                _=try gpu.makeRenderPipelineState(descriptor:d)
            }
            return true
        }
        let lib:MTLLibrary
        let wanted=((cloudSurfaceShadows || startingAncillary != nil) && experimentalHDR,terrainHorizonShadows && experimentalHDR)
        if scenery?.goldenLight != nil {
            // Never retry without a requested lighting factor for evidence.
            let staged=try makeScene(wanted.0,false)
            lib=staged.0;vectorBuildingPipelines=staged.1
            self.cloudSurfaceShadows=wanted.0
        } else if livePairedWaterSun || sourceAlpineLand {
            let staged=try makeScene(true,wanted.1)
            lib=staged.0;vectorBuildingPipelines=staged.1
            self.cloudSurfaceShadows=true;self.terrainHorizonShadows=wanted.1
        } else if hasTierSourceArm {
            let staged=try makeScene(wanted.0,wanted.1,true)
            lib=staged.0;vectorBuildingPipelines=staged.1
            self.cloudSurfaceShadows=wanted.0;self.terrainHorizonShadows=wanted.1;self.terrainBiome=true;self.hydrothermal=hydrothermal
        } else if terrainBiome,experimentalHDR,let staged=try? makeScene(wanted.0,wanted.1,true) {
            lib=staged.0;vectorBuildingPipelines=staged.1
            self.cloudSurfaceShadows=wanted.0;self.terrainHorizonShadows=wanted.1;self.terrainBiome=true;self.hydrothermal=hydrothermal
        } else if outerDEM != nil || fineAtlases != nil || startingAtlas != nil {
            throw TerrainBaseAtlas.Issue.layout
        } else if (wanted.0 || wanted.1),let staged=try? makeScene(wanted.0,wanted.1) {
            lib=staged.0;vectorBuildingPipelines=staged.1
            self.cloudSurfaceShadows=wanted.0;self.terrainHorizonShadows=wanted.1
        } else if wanted.0,wanted.1,let staged=try? makeScene(true,false) {
            lib=staged.0;vectorBuildingPipelines=staged.1
            self.cloudSurfaceShadows=true
        } else if wanted.0,wanted.1,let staged=try? makeScene(false,true) {
            lib=staged.0;vectorBuildingPipelines=staged.1
            self.terrainHorizonShadows=true
        } else if retainStrictCameraExposure,scenery==nil,startingAncillary==nil,
                  !localOcean,!clipmap,!exteriorRain,!sourceCoveredPrecipitation,
                  let staged=try? makeScene(false,false,surveyProjection:true),
                  (try? readySurveyFamily(staged.0))==true {
            lib=staged.0;vectorBuildingPipelines=staged.1
            strictSurveyProjectionAvailable=true
        } else {
            let staged=try makeScene(false,false)
            lib=staged.0;vectorBuildingPipelines=staged.1
        }
        if airbusSelfShadowOptics {
            guard airbusExteriorOptics else {throw AirframeMesh.Issue.geometry}
            airbusSelfShadow=try AirbusSelfShadowMetal(device:gpu,library:lib)
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = lib.makeFunction(name:"terrain")
        descriptor.fragmentFunction = lib.makeFunction(name:"landscape")
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        descriptor.depthAttachmentPixelFormat = depthStencilPixelFormat
        pipeline = try gpu.makeRenderPipelineState(descriptor: descriptor)
        descriptor.vertexFunction = lib.makeFunction(name:"skyVertex")
        descriptor.fragmentFunction = lib.makeFunction(name:"skyFragment")
        skyPipeline = try gpu.makeRenderPipelineState(descriptor:descriptor)
        func makeDecalPipeline(_ format:MTLPixelFormat)throws -> MTLRenderPipelineState {
            let d=MTLRenderPipelineDescriptor()
            d.vertexFunction=lib.makeFunction(name:"aircraftVertex")
            d.fragmentFunction=lib.makeFunction(name:"aircraftFragment")
            d.depthAttachmentPixelFormat=depthStencilPixelFormat
            let color=d.colorAttachments[0]!
            color.pixelFormat=format;color.isBlendingEnabled=true
            color.sourceRGBBlendFactor = .sourceAlpha
            color.destinationRGBBlendFactor = .oneMinusSourceAlpha
            color.sourceAlphaBlendFactor = .one
            color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try gpu.makeRenderPipelineState(descriptor:d)
        }
        do {
            let vertices=aircraft?.vertices ?? PreviewAirframe.make(profile)
            descriptor.vertexFunction = lib.makeFunction(name:"aircraftVertex")
            descriptor.fragmentFunction = lib.makeFunction(name:"aircraftFragment")
            aircraftPipeline = try gpu.makeRenderPipelineState(descriptor:descriptor)
            aircraftBuffer = vertices.withUnsafeBytes {
                gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)
            }
            guard aircraftBuffer != nil else { throw NSError(domain:"TailfinMetal",code:5) }
            aircraftDraws=try AirframePaintMetal.draws(gpu:gpu,model:aircraft,count:vertices.count,plate:airbusPlate,generateCarrier:materialOptics && profile == .heavy)
            if let airlinerPaint {
                guard let aircraft,profile == .heavy,controlRig,materialOptics else {throw AirframeLiveFinish.Issue.material}
                aircraftDraws=try AirframePaintMetal.unbaked(gpu:gpu,model:aircraft,paint:airlinerPaint,current:aircraftDraws)
            }
            // A Hangar switch from an opaque Airbus to a Cirrus must not leave
            // the replacement model without a transparent canopy/prop pipeline.
            if materialOptics || controlRig || aircraftDraws.contains(where: {$0.decal || $0.airbusBlend || $0.optics.prop != .none || $0.optics.canopy}) {
                decalPipeline=try makeDecalPipeline(colorPixelFormat)
                let d=MTLDepthStencilDescriptor()
                d.depthCompareFunction = .greaterEqual
                d.isDepthWriteEnabled=false
                guard let state=gpu.makeDepthStencilState(descriptor:d) else {throw AirframeMesh.Issue.format}
                decalDepth=state
            }
        }
        let skyState=MTLDepthStencilDescriptor()
        skyState.depthCompareFunction = .always
        skyState.isDepthWriteEnabled = false
        skyDepth = gpu.makeDepthStencilState(descriptor:skyState)
        let size=cloudVolume.size
        let spec=MTLTextureDescriptor()
        spec.textureType = .type3D
        spec.pixelFormat = .r16Float
        spec.width=size;spec.height=size;spec.depth=size
        spec.storageMode = .shared
        spec.usage = .shaderRead
        guard let texture=gpu.makeTexture(descriptor:spec) else { throw NSError(domain:"TailfinMetal",code:4) }
        let noise = cloudVolume.values
        noise.withUnsafeBytes {
            texture.replace(region:MTLRegionMake3D(0,0,0,size,size,size),mipmapLevel:0,slice:0,
                            withBytes:$0.baseAddress!,bytesPerRow:size*2,bytesPerImage:size*size*2)
        }
        cloudTexture=texture
        if useOriginalClouds {
            let base=CloudTextures.baseRGBA(), map=CloudTextures.weatherRGBA()
            originalCloudField=CloudField(base:base,weather:map)
            let d=MTLTextureDescriptor()
            d.textureType = .type3D; d.pixelFormat = .rgba8Unorm
            d.width=96; d.height=96; d.depth=96; d.storageMode = .shared; d.usage = .shaderRead
            let m=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:256,height:256,mipmapped:false)
            m.storageMode = .shared; m.usage = .shaderRead
            guard let b=gpu.makeTexture(descriptor:d),let w=gpu.makeTexture(descriptor:m) else { throw NSError(domain:"TailfinMetal",code:6) }
            base.withUnsafeBytes {
                b.replace(region:MTLRegionMake3D(0,0,0,96,96,96),mipmapLevel:0,slice:0,
                          withBytes:$0.baseAddress!,bytesPerRow:96*4,bytesPerImage:96*96*4)
            }
            map.withUnsafeBytes {
                w.replace(region:MTLRegionMake2D(0,0,256,256),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:256*4)
            }
            let rank=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:64,height:64,mipmapped:false)
            rank.storageMode = .shared; rank.usage = .shaderRead
            guard let r=gpu.makeTexture(descriptor:rank) else { throw NSError(domain:"TailfinMetal",code:7) }
            CloudSampling.rankRGBA().withUnsafeBytes {
                r.replace(region:MTLRegionMake2D(0,0,64,64),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:64*4)
            }
            baseTexture=b
            weatherTexture=w
            samplingTexture=r
            d.width=64; d.height=64; d.depth=64
            guard let detail=gpu.makeTexture(descriptor:d) else { throw NSError(domain:"TailfinMetal",code:8) }
            let detailBytes=CloudTextures.detailRGBA()
            if aircraftEnvironment != nil || outputTransform == .originalBrowser || liveCloudCamera ||
                showcaseCamera || sourceAlpineEntry != nil {aircraftMoisture=CloudMoisture(detail:detailBytes)}
            detailBytes.withUnsafeBytes {
                detail.replace(region:MTLRegionMake3D(0,0,0,64,64,64),mipmapLevel:0,slice:0,
                    withBytes:$0.baseAddress!,bytesPerRow:64*4,bytesPerImage:64*64*4)
            }
            detailTexture=detail
            weather = .goldenCumulus
        }
        if experimentalHDR {
            do {
                func pso(_ vertex:String,_ fragment:String,in library:MTLLibrary)throws -> MTLRenderPipelineState {
                    let d=MTLRenderPipelineDescriptor()
                    guard let v=library.makeFunction(name:vertex),let f=library.makeFunction(name:fragment)
                    else {throw CloudRenderGraph.Issue.pipeline}
                    d.vertexFunction=v;d.fragmentFunction=f
                    d.colorAttachments[0].pixelFormat = .rgba16Float
                    d.depthAttachmentPixelFormat = .depth32Float
                    return try gpu.makeRenderPipelineState(descriptor:d)
                }
                func pso(_ vertex:String,_ fragment:String)throws -> MTLRenderPipelineState {
                    try pso(vertex,fragment,in:lib)
                }
                hdrScenePSO=try pso("terrain","hdrLandscape")
                if strictDryPair != nil,let material=try? makeScene(false,false,strictDry:true) {
                    strictDryPSO=try? pso("terrain","hdrLandscape",in:material.0)
                    if strictDryPSO != nil,!sourceTerrainAerial,
                       let haze=try? makeScene(false,false,strictDry:true,strictAerial:true) {
                        strictDryAerialPSO=try? pso("terrain","hdrLandscape",in:haze.0)
                    }
                    if strictDryPSO != nil,let shade=try? makeScene(false,false,strictDry:true,strictDryCloud:true) {
                        strictDryCloudPSO=try? pso("terrain","hdrLandscape",in:shade.0)
                    }
                    if strictDryAerialPSO != nil,
                       let shadedHaze=try? makeScene(false,false,strictDry:true,strictAerial:true,strictDryCloud:true) {
                        strictDryCloudAerialPSO=try? pso("terrain","hdrLandscape",in:shadedHaze.0)
                    }
                }
                // Keep the exact already-admitted no-mip variants. Failure
                // to allocate or compile an optional photo cannot replace them.
                if strictDryPhotograph != nil,strictDryPSO != nil {
                    func filtered(_ baseline:MTLRenderPipelineState?,aerial:Bool,cloud:Bool)->MTLRenderPipelineState? {
                        guard baseline != nil,
                              let lib=try? makeScene(false,false,strictDry:true,strictAerial:aerial,
                                                    strictDryCloud:cloud,strictDryMips:true).0 else {return nil}
                        return try? pso("terrain","hdrLandscape",in:lib)
                    }
                    strictDryPhotoPSO=filtered(strictDryPSO,aerial:false,cloud:false)
                    strictDryPhotoAerialPSO=filtered(strictDryAerialPSO,aerial:true,cloud:false)
                    strictDryPhotoCloudPSO=filtered(strictDryCloudPSO,aerial:false,cloud:true)
                    strictDryPhotoCloudAerialPSO=filtered(strictDryCloudAerialPSO,aerial:true,cloud:true)
                }
                if strictDryOpeningPhoto != nil,strictDryPhotoPSO != nil,
                   (strictDryAerialPSO==nil || strictDryPhotoAerialPSO != nil),
                   (strictDryCloudPSO==nil || strictDryPhotoCloudPSO != nil),
                   (strictDryCloudAerialPSO==nil || strictDryPhotoCloudAerialPSO != nil) {
                    func area(_ node:MTLRenderPipelineState?,aerial:Bool,cloud:Bool)->MTLRenderPipelineState? {
                        guard node != nil,let lib=try? makeScene(false,false,strictDry:true,strictAerial:aerial,
                            strictDryCloud:cloud,strictDryMips:true,strictDryOpening:true).0 else {return nil}
                        return try? pso("terrain","hdrLandscape",in:lib)
                    }
                    let baseline=area(strictDryPhotoPSO,aerial:false,cloud:false)
                    let aerial=area(strictDryPhotoAerialPSO,aerial:true,cloud:false)
                    let cloud=area(strictDryPhotoCloudPSO,aerial:false,cloud:true)
                    let both=area(strictDryPhotoCloudAerialPSO,aerial:true,cloud:true)
                    // All reachable dry variants must be available together.
                    // A changing weather/atmosphere branch cannot toggle the tier.
                    if let baseline,(strictDryPhotoAerialPSO==nil || aerial != nil),
                       (strictDryPhotoCloudPSO==nil || cloud != nil),(strictDryPhotoCloudAerialPSO==nil || both != nil) {
                        strictDryOpeningPSOs = .init(base:baseline,aerial:aerial,cloud:cloud,cloudAerial:both)
                    }
                }
                if sceneryOuter != nil {sceneryOuterPSO=try pso("sceneryOuterVertex","sceneryOuterFragment")}
                if sceneryFineTerrain != nil {sceneryFineTerrainPSO=try pso("sceneryFineTerrainVertex","hdrLandscape")}
                if waterReflections {hdrReflectionPSO=try pso("terrain","hdrReflectiveLandscape")}
                if exteriorRain || sourceCoveredPrecipitation {rainRenderer=try PrecipitationMetal(gpu:gpu);vaporRenderer=try VaporMetal(gpu:gpu)}
                if harborScene != nil || cityReflections {
                    hdrHarborPSO=try pso("terrain","hdrHarborLandscape")
                    harborRenderer=try HarborReflectionMetal(gpu:gpu,scene:harborScene)
                }
                if startingAncillary != nil && harborRenderer == nil {
                    // A missing optional reflection cache must not disable covered HDR.
                    harborRenderer=try? HarborReflectionMetal(gpu:gpu,scene:nil,sourceIrradiance:sourcePackedHarborIrradiance != nil,sourcePhotography:sourcePackedHarborPhoto != nil,sourceSolar:sourcePackedHarborSolar != nil,sourceAerial:sourcePackedHarborAerial != nil,sourceCloud:sourcePackedHarborCloud != nil,sourceCustom:sourcePackedCityCustomMaterial && sourcePackedHarborPhoto != nil)
                }
                hdrSkyPSO=try pso("skyVertex","hdrSky")
                hdrAircraftPSO=try pso("aircraftVertex","aircraftFragment")
                if decalPipeline != nil {hdrDecalPipeline=try makeDecalPipeline(.rgba16Float)}
                hdr=try CloudScenePipeline(gpu:gpu,drawableFormat:colorPixelFormat,lightning:stormVisual,glass:exteriorRain,
                                           outputTransform:outputTransform,sourceBloom:sourceBloom,cockpitWisps:liveCockpitWisps,
                                           retainStrictCameraSource:retainStrictCameraExposure)
                hdrPolicy=LiveHDRPolicy(requested:true,available:true)
                hdrStatus=sourceCloudVolumeKey ? "\nExperimental HDR · original cloud light":"\nExperimental HDR"
            } catch {
                hdrInitFailure=error.localizedDescription
                hdrStatus="\nExperimental HDR unavailable · using legacy renderer"
            }
        }
        if mapzenWidePolar && (hdr == nil || terrainClipmap == nil || originalCloudField == nil) {
            throw NSError(domain:"The wide Mapzen polar handoff needs the admitted indexed HDR ground path.",code:3)
        }
        if mapzenCloudBoundary != nil && (hdr == nil || originalCloudField == nil ||
                                          (liveSourceDisplay && aircraftMoisture == nil)) {
            throw NSError(domain:"Original Mapzen cloud phase requires available original-cloud HDR.",code:3)
        }
        if sourceCloudVolumeKey && hdr == nil {
            throw NSError(domain:"Original cloud moon key requires an available HDR renderer.",code:3)
        }
        if startingPolarPackedMid != nil && (hdr==nil || terrainClipmap==nil) {throw PolarSurface.Issue.launch}
        if let standalonePolarCloudChart {
            guard hdr != nil,originalCloudField != nil,(!liveSourceDisplay || aircraftMoisture != nil)
            else {throw PolarSurface.Issue.launch}
            poleChart=standalonePolarCloudChart
        }
        if let openingFlyby {applyFlyby(openingFlyby)}
        else if sourceAlpineEntry != nil {
            guard hdr != nil,originalCloudField != nil,aircraftMoisture != nil else {
                throw SourceAlpineEntry.Issue.localCoverage
            }
            setInitialLocation(SourceAlpineEntry.label,destinationID:SourceAlpineEntry.destination)
            activateSourceAlpine(reset:false)
            guard liveCloudCoordinates != nil else {throw SourceAlpineEntry.Issue.localCoverage}
        } else {restartLiveCloudCoordinates(anchor:surfaceViewAnchor,arrival:.geographicOnly)}
        if standalonePolarPhase && liveCloudCoordinates == nil {throw PolarSurface.Issue.launch}
        if mapzenCloudBoundary != nil && liveCloudCoordinates == nil {
            throw NSError(domain:"Original Mapzen cloud phase has no admitted geographic position.",code:3)
        }
        let ds = MTLDepthStencilDescriptor()
        ds.depthCompareFunction = .greater
        ds.isDepthWriteEnabled = true
        depth = gpu.makeDepthStencilState(descriptor: ds)
        hud.font = .monospacedSystemFont(ofSize: 13, weight:.medium)
        hud.textColor = .white
        hud.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hud)
        NSLayoutConstraint.activate([hud.leadingAnchor.constraint(equalTo:leadingAnchor,constant:16),
                                     hud.topAnchor.constraint(equalTo:topAnchor,constant:16)])
        navigationBadge.translatesAutoresizingMaskIntoConstraints=false
        navigationBadge.font = .monospacedSystemFont(ofSize:13,weight:.medium)
        navigationBadge.textColor = .white;navigationBadge.isHidden=true
        addSubview(navigationBadge)
        NSLayoutConstraint.activate([navigationBadge.centerXAnchor.constraint(equalTo:centerXAnchor),
                                     navigationBadge.bottomAnchor.constraint(equalTo:bottomAnchor,constant:-134)])
        installQuickControls()
        preferredFramesPerSecond = 60
        delegate = self
    }

    required init(coder: NSCoder) { fatalError("Use init(gpu:)") }
    private var quickMenuOpen = false
    private var cameraGesture=FlightCameraGesture()
    private let quickRow=NSStackView()
    private var quickLabelState:(language:String?,armed:Bool,hud:Bool,full:Bool)?
    private var quickButtons:[FlightQuickControls.Action:NSButton] = [:]
    private func installQuickControls() {
        let items:[(FlightQuickControls.Action,String,Selector)] = [
            (.photo,"Photo",#selector(quickPhoto)),(.flash,"Lightning shutter",#selector(quickFlash)),
            (.album,"Album",#selector(quickAlbum)),(.hud,"HUD",#selector(quickHUD)),
            (.fullscreen,"Full screen",#selector(quickFullscreen)),(.menu,"Flight menu",#selector(quickMenu)),
            (.resume,"Resume flight",#selector(quickResume))]
        let row=quickRow
        row.orientation = .horizontal;row.spacing=6
        for (action,title,selector) in items {
            let button=NSButton(title:title,target:self,action:selector)
            button.bezelStyle = .rounded
            if action == .hud || action == .flash {button.setButtonType(.pushOnPushOff)}
            row.addArrangedSubview(button);quickButtons[action]=button
        }
        row.translatesAutoresizingMaskIntoConstraints=false;addSubview(row)
        NSLayoutConstraint.activate([row.trailingAnchor.constraint(equalTo:trailingAnchor,constant:-16),
                                     row.topAnchor.constraint(equalTo:topAnchor,constant:60)])
        updateQuickControls()
    }
    private func updateQuickControls() {
        updateNavigationBadge()
        let shown=FlightQuickControls.visible(open:quickMenuOpen,clean:showcase != nil,
                                               album:album != nil,flash:flashShutterAvailable,paused:flightPaused)
        for (action,button) in quickButtons {
            let hidden = !shown.contains(action)
            if hidden != button.isHidden {button.isHidden=hidden}
        }
        let visibleHUD = !hud.isHidden,full=window?.styleMask.contains(.fullScreen)==true
        // Restore the model's state even if an unavailable action was just
        // clicked. In particular, arming the shutter may be rejected.
        if let button=quickButtons[.flash],(button.state == .on) != shutter.armed {
            button.state=shutter.armed ? .on:.off
        }
        if let button=quickButtons[.hud],(button.state == .on) != visibleHUD {
            button.state=visibleHUD ? .on:.off
        }
        if let previous=quickLabelState,previous.language==handling.language,previous.armed==shutter.armed,
           previous.hud==visibleHUD,previous.full==full {return}
        quickLabelState=(handling.language,shutter.armed,visibleHUD,full)
        let locale=FlightLanguage.choose(handling.language,preferred:Locale.preferredLanguages)
        func t(_ id:String)->String {FlightLanguage.text(id,locale:locale)}
        quickRow.setAccessibilityLabel(t("hud.shortcuts"))
        hud.setAccessibilityLabel(t("hud.title"))
        func label(_ action:FlightQuickControls.Action,_ symbol:String,_ name:String,_ hint:String,_ shortcut:String="") {
            guard let button=quickButtons[action] else {return}
            let icon=NSImage(systemSymbolName:symbol,accessibilityDescription:nil)
            button.image=icon
            button.imagePosition=icon == nil ? .noImage : (action == .menu || action == .resume ? .imageLeading:.imageOnly)
            button.title=action == .menu && icon != nil ? "Esc" : t(name)
            button.toolTip=t(hint)+shortcut
            button.setAccessibilityLabel(t(name))
            button.setAccessibilityHelp(t(hint)+shortcut)
        }
        label(.photo,"camera","album.take","album.take"," (K)")
        label(.flash,"bolt.fill","hud.shutter",shutter.armed ? "hud.cancelFlash":"hud.nextFlash"," (⇧K)")
        label(.album,"photo.on.rectangle","hud.album","hud.album")
        label(.hud,visibleHUD ? "eye.slash":"eye","hud.toggle","flight.hud"," (H)")
        label(.fullscreen,full ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right",
              "hud.fullscreen","keys.fullscreen"," (F)")
        label(.menu,"slider.horizontal.3","hud.open","menu.title"," (Esc · C)")
        label(.resume,"play.fill","hud.paused","menu.resume"," (Space)")
    }
    private func focusFlight() {window?.makeFirstResponder(self)}
    @objc private func quickPhoto() {requestFlightPhoto(armFlash:false);focusFlight()}
    @objc private func quickFlash() {requestFlightPhoto(armFlash:true);focusFlight()}
    @objc private func quickAlbum() {openFlightMenu(.album)}
    @objc private func quickHUD() {hud.isHidden.toggle();focusFlight()}
    @objc private func quickFullscreen() {window?.toggleFullScreen(nil);focusFlight()}
    @objc private func quickMenu() {openFlightMenu(nil)}
    @objc private func quickResume() {flightPaused=false;last=nil;keys.clear();updateQuickControls();focusFlight()}

    private func requestFlightPhoto(armFlash:Bool) {
        guard showcase==nil,!quickMenuOpen,album != nil else {return}
        if armFlash {
            switch shutter.toggle(available:flashShutterAvailable) {
            case .waiting: photoStatus="\nWaiting for a lightning frame"
            case .cancelled: photoStatus="\nLightning shutter disarmed"
            case .unavailable: photoStatus="\nLightning shutter needs active storm lightning and full flashes"
            }
        } else if !photographInFlight {photographRequested=true}
        updateQuickControls()
    }
    @discardableResult
    private func changeFlightConditions(_ action:FlightConditions.Action)->FlightConditions {
        var current=FlightConditions(weather:weather,sun:flybySun ?? daylight.anglesDegrees,
                                     coverage:flybyCoverage ?? 0.51,automatic:atlasWeatherPolicy.automatic)
        let previousSun=current.sun
        guard let effect=current.apply(action) else {return current}
        atlasWeatherPolicy.chooseAutomatically(current.automatic)
        switch effect {
        case .settleWeather:
            weather=current.weather
            settleLiveCloudWeather()
        case .sun:
            if offlineRenderer == .strictHDR,scenery==nil,showcase==nil,framedWarmup==nil,framedMotion==nil {
                strictSolarCloudHistory.observe(previousSun)
                strictSolarCloudHistory.observe(current.sun)
            }
            flybySun=current.sun
            if let preset=current.selectedPreset {daylight=preset}
        case .coverage:flybyCoverage=current.coverage
        case .arrivalOnly:break
        }
        return current
    }

    private func changeReducedFlashes(_ requested:Bool?) {
        if offlineRenderer == .strictHDR {strictCloudStormGlow.invalidate()}
        flashOverride=nil
        do {try handlingLocation.apply(.flashes(requested),to:&handling)}
        catch {photoStatus="\nCouldn’t save the flash preference; it still applies to this flight."}
        if !flashShutterAvailable {shutter.cancel()}
        updateQuickControls()
    }

    private var exposesOceanLayer:Bool {
        AlpineMappedSurfaceMetal.oceanControl(local:localOcean,alpineShelf:alpineMappedSurface != nil,inferred:alpineInferredWater)
    }
    private func changeFlightLayer(_ layer:FlightLayers.Layer,_ visible:Bool) {
        guard layer != .ocean || exposesOceanLayer else {return}
        guard let edit=layers.set(layer,visible:visible) else {return}
        if offlineRenderer == .strictHDR,layer == .clouds || layer == .weatherEffects {
            strictCloudStormGlow.invalidate()
        }
        if edit.resetCloudHistory {invalidateLayerHistory=true}
        if edit.stopWeatherEffects {flightSound?.clearThunder(stop:true)}
        if !flashShutterAvailable {shutter.cancel()}
        updateQuickControls()
    }

    private func changeFlightQuality(_ choice:FlightQuality.Preference)->FlightQuality.Controller {
        guard hdrPolicy.enabled else {return renderQuality}
        renderQuality.select(choice.manual)
        invalidateLayerHistory=true
        do {try handlingLocation.apply(.quality(choice),to:&handling)}
        catch {photoStatus="\nCouldn’t save this quality setting; it still applies to this flight."}
        return renderQuality
    }

    private func changeLiveFlightControl(_ action:NativeFlightHub.LiveFlight) {
        switch action {
        case .autopilot(let enabled):flight.setAutopilot(enabled)
        case .flaps(let target):flight.setFlaps(target)
        case .altitude(let target):flight.selectAltitude(target)
        case .rate(let speed):flightRate=speed
        case .camera(let mode):cutCamera(mode)
        case .hud(let visible):hud.isHidden = !visible
        case .handling(let edit):
            do {try handlingLocation.apply(.control(edit),to:&handling)}
            catch {photoStatus="\nCouldn’t save this handling setting; it still applies to this flight."}
        case .effects(let amount):flightSound?.changeEffectsVolume(amount)
        case .music(let amount):_=flightSound?.changeRadioVolume(amount)
        }
    }

    private func flightMenuPresentation()->NativeFlightHub.Presentation {
        var preferences=handling
        if let flashOverride {preferences.reduceFlashes=flashOverride}
        var draft=FlightHubSettings(flight:preferences,autopilot:flight.autopilot,flaps:flight.flapsTarget,
            altitude:flight.selectedAltitude,camera:camera.mode,weather:weather,daylight:daylight,
            sun:flybySun ?? daylight.anglesDegrees,coverage:flybyCoverage ?? 0.51,hud:!hud.isHidden,
            effects:flightSound?.effectsVolume,music:flightSound?.radioVolume,rate:flightRate,layers:layers)
        draft.atlasWeather=atlasWeatherPolicy.automatic
        let telemetry=flight.instruments
        let current=FlightHUD(tasKnots:telemetry.tasKnots,headingDegrees:telemetry.headingDegrees,
            altitudeMeters:flight.position.y,verticalFeetPerMinute:telemetry.verticalFeetPerMinute,
            terrainFloor:flight.msaFloor,selectedAltitude:flight.selectedAltitude,autopilot:flight.autopilot)
        let locale=FlightLanguage.choose(handling.language,preferred:Locale.preferredLanguages)
        let place=visiblePlace(navigationStatus.location,id:navigationStatus.destinationID,locale:locale)
        return .init(settings:draft,instruments:current,place:place,terrainFloor:flight.msaFloor)
    }

    private func resetForFlightMenu()->NativeFlightHub.Presentation {
        resetFlight();course=courseStart
        // Browser menu keeps the simulation paused until it is dismissed.
        flightPaused=true
        return flightMenuPresentation()
    }

    private func changeFlightLanguage(_ choice:String?) {
        do {try handlingLocation.apply(.language(choice),to:&handling)}
        catch {photoStatus="\nCouldn’t save this language; it still applies to this flight."}
        updateQuickControls();updateNavigationBadge()
    }

    private func unlockFlightAudioFromInput() {
        guard showcase==nil,framedWarmup==nil,scenery==nil else {return}
        do {try flightSound?.unlockAfterInteraction()}
        catch {photoStatus="\nAudio unavailable: "+error.localizedDescription}
    }

    private func openFlightMenu(_ page:FlightHubPage?) {
        guard showcase==nil,!quickMenuOpen,albumPresentation==nil else {return}
        unlockFlightAudioFromInput()
        if let page {hubPage=page}
        quickMenuOpen=true;updateQuickControls()
        defer {quickMenuOpen=false;updateQuickControls();focusFlight()}
        let wasPaused=flightPaused;flightPaused=true;clearFlightInput()
        defer {flightPaused=wasPaused;last=nil}
        let presentation=flightMenuPresentation()
        let library=FlightLibraryStorage(atlas:flightAtlasState,handling:handlingURL,finishes:flightHangarState,album:album)
        let menu=NativeFlightHub(presentation,library:library,wasPaused:wasPaused,heavy:profile == .heavy,hasAlbum:album != nil,
                                 rendering:hdrPolicy.enabled ? "Experimental HDR" : "Metal",tileCache:surfaceInput?.diskCache ?? mapzenDiskCache,
                                 quality:hdrPolicy.enabled ? renderQuality : nil,localOcean:exposesOceanLayer,sceneryCredits:surfaceInput?.sceneryCredits,hasAtlas:flightAtlas != nil,hasHangar:flightHangar != nil && animatedAircraft != nil,hasShare:geoAnchor != nil || poleChart != nil,previousPage:hubPage,onConditions:changeFlightConditions,onReducedFlashes:changeReducedFlashes,onLayerVisibility:changeFlightLayer,onQuality:changeFlightQuality,onFlightControl:changeLiveFlightControl,onReset:resetForFlightMenu,
                                 onRadio:{[weak self] action in self?.flightSound?.radioMenu(action)},onLanguage:changeFlightLanguage)
        do {
            let next=menu.run();hubPage=menu.chosenPage
            guard let next else {return}
            switch next {
            case .resume: break
            case .atlas: try openLiveAtlas()
            case .hangar: try swapLiveFinish()
            case .share: try showFlybyShare()
            case .photograph: if album != nil,!photographInFlight {photographRequested=true}
            case .album:
                openAlbum()
            }
        } catch {photoStatus="\nFlight options: "+error.localizedDescription}
    }
    override func keyDown(with event: NSEvent) {
        guard framedWarmup==nil else {return}
        guard showcase==nil else {return}
        let flags=event.modifierFlags
        guard FlightKeyboardMetal.accepts(command:flags.contains(.command),control:flags.contains(.control),
                                           option:flags.contains(.option),repeating:event.isARepeat) else {
            if !event.isARepeat {super.keyDown(with:event)}
            return
        }
        // The explicit audio shortcut controls playback itself.
        if event.keyCode != 32 {unlockFlightAudioFromInput()}
        do {
            if let flightSound,event.keyCode==11 {
                photoStatus="\n"+flightSound.nextStation()
                return
            }
            if let flightSound,[27,24].contains(event.keyCode) {
                photoStatus="\n"+flightSound.changeRadioVolume(flightSound.radioVolume+(event.keyCode==24 ? 0.05 : -0.05))
                return
            }
            if event.keyCode==32,let flightSound {
                if event.modifierFlags.contains(.shift) {
                    let wasPaused=flightPaused;flightPaused=true;clearFlightInput()
                    defer {flightPaused=wasPaused;last=nil}
                    if let next=FlightAudioPanel.choose(effects:flightSound.effectsVolume,music:flightSound.radioVolume) {
                        flightSound.changeEffectsVolume(next.effects)
                        _=flightSound.changeRadioVolume(next.music)
                    }
                    return
                }
                do {try flightSound.toggle()} catch {photoStatus="\nAudio unavailable: "+error.localizedDescription}
                return
            }
            if event.keyCode==40,!event.modifierFlags.contains(.control),album != nil {
                requestFlightPhoto(armFlash:event.modifierFlags.contains(.shift))
                return
            }
            if event.keyCode==9,let album {
                guard albumPresentation==nil,albumShortcut==nil else {return}
                if let photo=(try? album.list())?.first {
                    albumShortcut=Task { [weak self] in
                        defer {self?.albumShortcut=nil}
                        do {try await self?.revisitFromAlbum(photo)}
                        catch is CancellationError {}
                        catch {self?.photoStatus="\nPhoto not revisited · compatible local aircraft, finish and terrain required"}
                    }
                } else {photoStatus="\nNo local photo available to revisit"}
                return
            }
            if event.keyCode==16 {
                openFlightMenu(nil)
                return
            }
            if event.keyCode==34,album != nil {openAlbum();return}
            if event.keyCode==31,let album {
                NSWorkspace.shared.open(album.directory)
                return
            }
            // J copies only the current location code; no image or network action.
            if event.keyCode==38,
               let point=flightPosition(at:SIMD2(flight.position.x,flight.position.z)) {
                let code:String?
                if event.modifierFlags.contains(.shift) {
                    code=FlightPlaceCode.share(location:point,altitude:flight.position.y,heading:flight.instruments.headingDegrees,
                                               airframe:profile,weather:weather,coverage:flybyCoverage ?? 0.51,
                                               sun:flybySun ?? daylight.anglesDegrees,camera:camera,target:geographicSubject())
                } else {code=FlightPlaceCode.encode(point)}
                if let code {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code,forType:.string)
                }
                return
            }
            if event.keyCode==33 {flight.selectAltitude(flight.selectedAltitude-1000);return}
            if event.keyCode==30 {flight.selectAltitude(flight.selectedAltitude+1000);return}
        }
        guard let key=FlightKeyboardMetal.browser[event.keyCode] else {super.keyDown(with:event);return}
        keys.press(key,paused:flightPaused)
        guard let action=FlightKeyboard.discrete(key) else {return}
        switch action {
        case .camera(let mode): cutCamera(mode)
        case .autopilot: flight.setAutopilot(!flight.autopilot)
        case .flaps: flight.setFlaps(FlightKeyboard.nextFlaps(flight.flapsTarget))
        case .daylight: changeFlightConditions(.nextTime)
        case .weather: changeFlightConditions(.nextWeather)
        case .pause: flightPaused.toggle(); keys.clear()
        case .hud: hud.isHidden.toggle()
        case .controls,.showControls: openFlightMenu(nil)
        case .fullscreen: window?.toggleFullScreen(nil)
        case .reset:
            resetFlight();course=courseStart
        }
    }

    override func flagsChanged(with event:NSEvent) {
        // The flight axes intentionally accept either physical Shift/Ctrl.
        if event.modifierFlags.contains(.shift) {keys.press("ShiftLeft",paused:flightPaused)} else {keys.release("ShiftLeft")}
        if event.modifierFlags.contains(.control) {keys.press("ControlLeft",paused:flightPaused)} else {keys.release("ControlLeft")}
    }

    fileprivate func showRadio(_ status:String) {photoStatus="\n"+status}

    private func openAlbum() {
        guard let album,let parent=window,albumPresentation==nil,albumShortcut==nil else {return}
        albumPresentation=Task { [weak self] in
            guard let self else {return}
            defer {self.albumPresentation=nil}
            guard !Task.isCancelled,self.window===parent else {return}
            let wasPaused=self.flightPaused
            self.flightPaused=true;self.clearFlightInput()
            defer {self.flightPaused=wasPaused;self.last=nil;self.focusFlight()}
            do {
                let gallery=try LocalPhotoHandoff(album:album,deployment:self.flybyShareBase,
                                                   locale:FlightLanguage.choose(self.handling.language,preferred:Locale.preferredLanguages))
                let outcome=await gallery.run(parent:parent) { [weak self] photo in
                    guard let self else {throw CancellationError()}
                    try await self.revisitFromAlbum(photo)
                }
                switch outcome {
                case .exported(let path)?:self.photoStatus="\nSaved "+path.lastPathComponent
                case .capture?:if self.showcase==nil,!self.photographInFlight {self.photographRequested=true}
                case .restored?,nil:break
                }
            } catch {self.photoStatus="\nPhoto album unavailable"}
        }
    }

    private var activeAlbumAppearance:FlightAlbum.Appearance? {
        guard let visiblePaintModel,
              visiblePaintModel.appliedFinishAccents==0 || visiblePaintModel.sealedPaint != nil || paintedAirliner != nil,
              !visiblePaintModel.paints.contains(where:{$0.authored != nil})
        else {return nil}
        return LocalHangar.Board.appearance(visiblePaintModel,paint:paintedAirliner,draft:photoDraftID)
    }

    fileprivate func revisit(_ photo:FlightAlbum.Photo)->Bool {
        guard let album,(try? album.confirm(photo)) != nil,let anchor=geoAnchor,let mesh,
              !LocalAlbumRevisit.needsBoard(photo,current:profile,appearance:activeAlbumAppearance),
              let plan=try? LocalAlbumRevisit.prepare(photo,anchor:anchor,mesh:mesh,profile:profile)
        else {photoStatus="\nCan't revisit: photo needs matching aircraft, finish and loaded local terrain";return false}
        applyAlbumRevisit(plan,photo:photo,admitted:nil)
        return true
    }

    private func revisitFromAlbum(_ requested:FlightAlbum.Photo)async throws {
        try Task.checkCancellation()
        guard let album,let anchor=geoAnchor,let parent=window,let gpu=device,
              airframeTask==nil,showcase==nil,!photographInFlight,!photographRequested,
              let model=FlightAirframe(rawValue:requested.frame.aircraft)
        else {throw FlightAlbum.Issue.badFrame}
        let photo=try album.confirm(requested),appearance=activeAlbumAppearance
        let needsBoard=LocalAlbumRevisit.needsBoard(photo,current:profile,appearance:appearance)
        if needsBoard {
            guard flightHangar != nil,controlRigEnabled,airframeClip==nil else {throw LocalHangar.Issue.unavailable}
        }
        let finish=needsBoard ? (try flightHangarState.map(HangarFinishes.load) ?? HangarFinishes()) : HangarFinishes()
        let sequence=atlasSequence,generation=resetGeneration,revision=paintRevision,prior=profile
        let openedHere=mesh.flatMap {try? LocalAlbumRevisit.prepare(photo,anchor:anchor,mesh:$0,profile:model)}
        let plan:FlightAlbum.Revisit,board:LocalHangar.Board?,admitted:(LocalSurfaceInput,SurfaceMetal)?
        if openedHere != nil {
            board=try await LocalAlbumRevisit.board(photo,current:prior,appearance:appearance,hangar:flightHangar,
                                                   finishes:finish,optics:materialOptics)
            // Read the current mesh again: streaming may advance while the GLB is decoded.
            guard let anchor=geoAnchor,let mesh else {throw FlightAlbum.Issue.badFrame}
            plan=try LocalAlbumRevisit.prepare(photo,anchor:anchor,mesh:mesh,profile:model)
            admitted=nil
        } else {
            // Do not install a base-only pack into an anchored multi-tier,
            // custom harbor, or rebased renderer. Keep that scene intact.
            guard let input=surfaceInput,pairedRolling==nil,mapzenRolling==nil,
                  terrainCascade==nil,harborRenderer==nil,nightLights==nil
            else {throw LocalAtlas.Issue.terrain}
            let staged=try await LocalAlbumRevisit.stage(photo,current:prior,appearance:appearance,input:input,
                                                        hangar:flightHangar,finishes:finish,optics:materialOptics)
            plan=staged.viewed;board=staged.aircraft
            admitted=(staged.staged,try SurfaceMetal(staged.surface.surface,gpu:gpu,sourcePhotography:livePhotoMips))
        }
        try Task.checkCancellation()
        guard atlasSequence==sequence,resetGeneration==generation,paintRevision==revision,
              profile==prior,airframeTask==nil,showcase==nil,!photographInFlight,!photographRequested,window===parent
        else {throw CancellationError()}
        let loaded=try board.map {try uploadAirframe($0,gpu:gpu)}
        _=try album.confirm(photo)
        // Gallery records, finish preferences and current flight remained
        // untouched through admission. No throw or suspension after this gate.
        atlasTask?.cancel();atlasTask=nil;atlasSequence+=1
        if let loaded {commitAirframe(loaded)}
        applyAlbumRevisit(plan,photo:photo,admitted:admitted)
    }

    private func applyAlbumRevisit(_ plan:FlightAlbum.Revisit,photo:FlightAlbum.Photo,
                                   admitted:(LocalSurfaceInput,SurfaceMetal)?) {
        course=nil;courseStart=nil;shutter.cancel();precipitation.resetMotion()
        rainWeather=nil;rainLocalCloud=0;thunder=FlightThunder.Clock();lightningCell=nil;flightSound?.clearThunder(stop:true)
        resetGeneration+=1;worldTask?.cancel();streamTask?.cancel()
        if let (provider,installed)=admitted {
            surfaceInput=provider;surface=installed;mesh=installed.snapshot.mesh;samples=installed.heights
            oldSurface=nil;surfaceBlend=nil
        }
        flight=FixedWing(tuning:profile.tuning,position:plan.position,yaw:plan.yaw,altitude:photo.frame.altM)
        navigationStatus=FlightNavigationStatus()
        if let label=NativeAlbumGallery.location(photo) {navigationStatus.arrive(at:label)}
        updateNavigationBadge();atlasWeatherPolicy.editConditions()
        weather=plan.weather;daylight=plan.daylight
        flybySun=plan.conditions.map {SIMD2($0.sunElevation,$0.sunAzimuth)}
        flybyCoverage=plan.conditions?.coverage
        camera.select(plan.camera,cockpitPitchDegrees:profile.cockpitPitchDegrees)
        if let orbit=plan.orbit {_=camera.restore(orbit,mode:plan.camera)}
        exterior=ExteriorCamera();cockpitCamera=CockpitCamera();survey=SurveyCamera();surveySubject=plan.subject
        clearFlightInput();weatherDisplacement = .zero;terrainIssue=false;nextStreamRequest=0
        let photoLocation=photo.frame.lat.flatMap {lat in photo.frame.lon.map {SIMD2(lat,$0)}}
        sourceAlpineOpening=SourceAlpineEntry.OpeningStep()
        restartLiveCloudCoordinates(anchor:surfaceViewAnchor,knownLocation:photoLocation,arrival:.restoredWeather)
        invalidateLayerHistory=true;harborRenderer?.invalidate()
        photoStatus="\nRevisited photo location · camera controls restored"
    }

    private func swapLiveFinish()throws {
        guard let hangar=flightHangar,let original=animatedAircraft,let gpu=device else {throw LocalHangar.Issue.unavailable}
        let state=try flightHangarState.map(HangarFinishes.load) ?? HangarFinishes()
        let cards=try hangar.inventory(state)
        let locale=FlightLanguage.choose(handling.language,preferred:Locale.preferredLanguages)
        let nativeDraft:(()->Void)?
        let revision=paintRevision
        if let card=cards.first(where:{$0.profile==profile}),let old=visiblePaintModel,let stamp=old.sealedPaint,let start=try? stamp.forAircraft(profile) {
            var stripped=AircraftFinish.Draft(sessionPaint ?? start)
            stripped.github.visible=false;stripped.x.visible=false
            let possible:Bool
            if let test=try? stripped.finish(profile) {
                if profile == .heavy {possible=(try? AirframeLiveFinish.generatedSlots(old,finish:test)) != nil}
                else {
                    possible=card.cirrusBase.map {FileManager.default.fileExists(atPath:$0.path)} == true &&
                       (try? AirframeLiveFinish.generatedCirrusSlots(old,finish:test)) != nil
                }
            } else {possible=false}
            if possible {
                nativeDraft={ [weak self] in
                    guard let self,self.paintRevision==revision,
                          let finish=LocalLiveryDraft.editLive(card,self.sessionPaint ?? start,locale:locale),
                          self.paintRevision==revision else {return}
                    do {
                        let proposed:[AirframePaintMetal.Draw]
                        if self.profile == .heavy {
                            proposed=try AirframePaintMetal.generated(gpu:gpu,model:old,finish:finish,art:card.localBadges,current:self.aircraftDraws)
                        } else {
                            guard let base=card.cirrusBase else {throw AirframeLiveFinish.Issue.material}
                            proposed=try AirframePaintMetal.generatedCirrus(gpu:gpu,model:old,finish:finish,art:card.localBadges,base:base,current:self.aircraftDraws)
                        }
                        self.aircraftDraws=proposed;self.sessionPaint=finish;self.photoDraftID=UUID();self.paintRevision+=1
                        self.photoStatus="\nDraft paint applied for this flight"
                    } catch {self.photoStatus="\nDraft not applied · retained the previous paint"}
                }
            } else {nativeDraft=nil}
        } else {nativeDraft=nil}
        guard let choice=LocalHangarPicker.select(cards,profile:profile,locale:locale,source:hangar,live:true,liveDraft:nativeDraft) else {return}
        if choice.aircraft != profile {
            try beginAircraftSwitch(hangar:hangar,choice:choice)
            return
        }
        let proposed=try hangar.board(profile:profile,id:choice.id,optics:materialOptics)
        try AirframeLiveFinish.verify(aircraft:original,variant:proposed.aircraft)
        let uploaded=try uploadAirframe(proposed,gpu:gpu)
        if let store=flightHangarState {
            var saved=try HangarFinishes.load(store)
            try saved.saveFinish(proposed.choice.finish,for:profile)
            try saved.save(store)
        }
        // All checks, resource creation and persistence precede the single visible commit.
        aircraftBuffer=uploaded.buffer;aircraftDraws=uploaded.draws;visiblePaintModel=proposed.aircraft
        paintedAirliner=proposed.paint?.evidence;sessionPaint=nil;photoDraftID=nil;paintRevision+=1
        photoStatus="\nApplied local paint · "+proposed.choice.label
    }

    private struct UploadedAirframe {
        let board:LocalHangar.Board
        let buffer:MTLBuffer
        let draws:[AirframePaintMetal.Draw]
    }
    private func uploadAirframe(_ board:LocalHangar.Board,gpu:MTLDevice)throws->UploadedAirframe {
        let vertices=board.aircraft.vertices
        guard !vertices.isEmpty,let buffer=vertices.withUnsafeBytes({
            gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)
        }) else {throw AirframeMesh.Issue.limits}
        var draws=try AirframePaintMetal.draws(gpu:gpu,model:board.aircraft,count:vertices.count,
            generateCarrier:materialOptics && board.choice.aircraft == .heavy)
        if let paint=board.paint {
            draws=try AirframePaintMetal.unbaked(gpu:gpu,model:board.aircraft,paint:paint,current:draws)
        }
        return UploadedAirframe(board:board,buffer:buffer,draws:draws)
    }
    private func persistAirframeFinish(_ board:LocalHangar.Board)throws {
        if let store=flightHangarState {
            var saved=try HangarFinishes.load(store)
            try saved.saveFinish(board.choice.finish,for:board.choice.aircraft)
            try saved.save(store)
        }
    }
    private func commitAirframe(_ loaded:UploadedAirframe) {
        let board=loaded.board,next=board.choice.aircraft
        let point=SIMD2(flight.position.x,flight.position.z)
        let ground=terrainCascade?.rings.flightHeight(at:point) ?? mesh?.height(at:point) ??
            (mesh==nil ? Scene.height(point.x,point.y):nil)
        flight=flight.reattached(next.tuning,ground:ground)
        profile=next;animatedAircraft=board.aircraft;visiblePaintModel=board.aircraft
        aircraftBuffer=loaded.buffer;aircraftDraws=loaded.draws;sessionPaint=nil;photoDraftID=nil;paintRevision+=1
        paintedAirliner=board.paint?.evidence
        pilotEye=board.aircraft.pilotEye ?? .zero
        controlsRig=AirframeControls()
        let coverage=board.aircraft.rigCoverage(next)
        rigStatus="\nControl rig: "+String(coverage.bound.count)+" bound, "+String(coverage.absent.count)+" missing"
        pfdDisplay=CirrusPFDMetal();airbusPanel=AirbusReadoutMetal();airbusPanes=AirbusPanesMetal()
        // Source: keep the valid camera mode and fixed subject, reinitialize
        // camera smoothing and offsets for the incoming aircraft.
        camera.select(camera.mode,cockpitPitchDegrees:next.cockpitPitchDegrees)
        exterior=ExteriorCamera();cockpitCamera=CockpitCamera();survey=SurveyCamera()
        course=nil;courseStart=nil;clearFlightInput()
        aircraftEnvironment?.suspend();aircraftLocalCloud=AircraftEnvironment.LocalCloud()
        invalidateLayerHistory=true
    }
    private func beginAircraftSwitch(hangar:LocalHangar,choice:LocalHangar.Choice)throws {
        guard airframeTask==nil,showcase==nil,airframeClip==nil,controlRigEnabled,!photographInFlight else {
            throw LocalHangar.Issue.switchIncompatible
        }
        let prior=profile,revision=paintRevision,generation=resetGeneration,optics=materialOptics
        photoStatus="\nPreparing local aircraft · current flight unchanged"
        airframeTask=Task { [weak self] in
            defer {self?.airframeTask=nil}
            do {
                let board=try await Task.detached(priority:.userInitiated) {
                    try hangar.switching(to:choice.aircraft,id:choice.id,optics:optics)
                }.value
                guard let self,!Task.isCancelled,self.profile==prior,self.paintRevision==revision,
                      self.resetGeneration==generation,!self.photographInFlight,let gpu=self.device else {return}
                let uploaded=try self.uploadAirframe(board,gpu:gpu)
                try self.persistAirframeFinish(board)
                self.atlasTask?.cancel();self.atlasSequence+=1
                self.navigationStatus.cancel();self.updateNavigationBadge()
                self.commitAirframe(uploaded)
                self.photoStatus="\nBoarded "+HangarFinishes.id(choice.aircraft)+" · retained current flight"
            } catch {
                if let self,!Task.isCancelled,self.profile==prior,self.resetGeneration==generation {
                    self.photoStatus="\nAircraft unchanged · "+error.localizedDescription
                }
            }
        }
    }

    private var canImportDifferentAircraft:Bool {
        flightHangar != nil && surfaceInput != nil && controlRigEnabled && airframeClip==nil
    }

    /// A current-window choice is immediate. Otherwise stage only the existing local source;
    /// keep the old flight running and swap terrain and pose together on success.
    private func openLiveAtlas(imported:AtlasFlyby.Preview?=nil)throws {
        let locale=FlightLanguage.choose(handling.language,preferred:Locale.preferredLanguages)
        guard let flightAtlas=atlas(for:locale),let anchor=surfaceInput?.anchor ?? geoAnchor else {throw LocalAtlas.Issue.terrain}
        let selection:AtlasSelection
        if let imported {selection = .flyby(imported)}
        else {
            let state=try flightAtlasState.map(AtlasPreferences.load) ?? AtlasPreferences()
            guard let choice=AtlasPicker.choose(flightAtlas,state:state,stateFile:flightAtlasState,deployment:flybyShareBase,
                                               profile:profile,allowAircraftChange:canImportDifferentAircraft,
                                               locale:locale,activeID:navigationStatus.destinationID) else {return}
            selection=choice
        }
        let frame:FlightPlaceCode.Frame,label:String,mode:String,arrival:AtlasWeatherPolicy.Arrival,destinationID:String?
        switch selection {
        case .destination(let place,let approach):
            if let file=flightAtlasState {
                // As upstream, remember the selected place before terrain stages.
                var latest=try AtlasPreferences.load(file);latest.remember(place);try latest.write(file)
            }
            frame=try place.frame(profile,mode:approach);label=place.label;mode=approach.rawValue;arrival = .atlasDestination
            destinationID=place.id
        case .flyby(let preview):
            destinationID=preview.destinationID
            if preview.frame.airframe != profile {
                try beginCrossAircraftFlyby(preview)
                return
            }
            frame=preview.frame;label=preview.label;mode="Flyby";arrival = .savedView
        }
        atlasTask?.cancel();atlasTask=nil;atlasSequence+=1;navigationStatus.cancel()
        if let mesh,let destination=try? LiveAtlasPreflight.prepare(frame,profile:profile,anchor:anchor,mesh:mesh) {
            navigationStatus.start(token:atlasSequence,label:label,destinationID:destinationID)
            installAtlas(destination,label:label,mode:mode,arrival:arrival,admitted:nil)
            return
        }
        guard let input=surfaceInput else {throw LocalAtlas.Issue.terrain}
        let sequence=atlasSequence,generation=resetGeneration,profile=self.profile
        navigationStatus.start(token:sequence,label:label,destinationID:destinationID);updateNavigationBadge()
        atlasTask=Task { [weak self] in
            defer { if let self,self.atlasSequence==sequence {self.atlasTask=nil;self.navigationStatus.finish(token:sequence,committed:false);self.updateNavigationBadge()} }
            do {
                let move=try await LiveAtlasPreflight.stage(frame,profile:profile,from:input)
                guard let self,self.atlasSequence==sequence,self.resetGeneration==generation,!Task.isCancelled,let gpu=self.device else {return}
                let uploaded=try SurfaceMetal(move.terrain.surface,gpu:gpu,sourcePhotography:self.livePhotoMips)
                self.installAtlas(move.destination,label:label,mode:mode,arrival:arrival,admitted:(move.staged,uploaded))
            } catch {
                if let self,self.atlasSequence==sequence,self.resetGeneration==generation,!Task.isCancelled {
                    self.photoStatus="\nCan't fly to "+label+": local data does not cover the launch and framing target"
                }
            }
        }
    }

    private func beginCrossAircraftFlyby(_ preview:AtlasFlyby.Preview)throws {
        guard let input=surfaceInput,let hangar=flightHangar,airframeTask==nil,showcase==nil,
              airframeClip==nil,controlRigEnabled,!photographInFlight else {throw LocalHangar.Issue.switchIncompatible}
        let finishes=try flightHangarState.map(HangarFinishes.load) ?? HangarFinishes()
        atlasTask?.cancel();atlasSequence+=1;navigationStatus.cancel()
        let sequence=atlasSequence,generation=resetGeneration,revision=paintRevision,prior=profile,optics=materialOptics
        navigationStatus.start(token:sequence,label:preview.label,destinationID:preview.destinationID);updateNavigationBadge()
        atlasTask=Task { [weak self] in
            defer {if let self,self.atlasSequence==sequence {self.atlasTask=nil;self.navigationStatus.finish(token:sequence,committed:false);self.updateNavigationBadge()}}
            do {
                let candidate=try await CrossAircraftAtlas.stage(frame:preview.frame,from:prior,hangar:hangar,
                                                                finishes:finishes,optics:optics,surface:input)
                guard let self,self.atlasSequence==sequence,self.resetGeneration==generation,self.paintRevision==revision,
                      self.profile==prior,self.airframeTask==nil,!self.photographInFlight,!Task.isCancelled,let gpu=self.device else {return}
                let aircraft=try self.uploadAirframe(candidate.aircraft,gpu:gpu)
                let surface=try SurfaceMetal(candidate.move.terrain.surface,gpu:gpu,sourcePhotography:self.livePhotoMips)
                // No await or throwing operation separates these two visible changes.
                self.commitAirframe(aircraft)
                self.installAtlas(candidate.move.destination,label:preview.label,mode:"Flyby",arrival:.savedView,
                                  admitted:(candidate.move.staged,surface))
            } catch {
                if let self,self.atlasSequence==sequence,self.resetGeneration==generation,!Task.isCancelled {
                    self.photoStatus="\nFlyby not applied · "+error.localizedDescription
                }
            }
        }
    }

    private func installAtlas(_ next:PreparedFlyby,label:String,mode:String,arrival:AtlasWeatherPolicy.Arrival,
                              admitted:(LocalSurfaceInput,SurfaceMetal)?) {
        let restoresWeather=atlasWeatherPolicy.arrive(arrival)
        let destination=restoresWeather ? next :
            next.retainingConditions(weather:weather,sun:flybySun ?? daylight.anglesDegrees,coverage:flybyCoverage ?? 0.51)
        course=nil;courseStart=nil;shutter.cancel();precipitation.resetMotion()
        rainWeather=nil;rainLocalCloud=0;thunder=FlightThunder.Clock();lightningCell=nil
        flightSound?.clearThunder(stop:true)
        worldTask?.cancel();streamTask?.cancel();resetGeneration+=1
        if let (provider,installed)=admitted {
            surfaceInput=provider;surface=installed;mesh=installed.snapshot.mesh;samples=installed.heights
            oldSurface=nil;surfaceBlend=nil
        }
        openingFlyby=destination;initialMesh=mesh;initialSamples=samples;initialSurface=surface
        openingWeatherArrival=restoresWeather ? .restoredWeather:.geographicOnly
        weatherDisplacement = .zero;nextStreamRequest=0;terrainIssue=false
        exterior=ExteriorCamera();cockpitCamera=CockpitCamera();survey=SurveyCamera()
        invalidateLayerHistory=true;harborRenderer?.invalidate();clearFlightInput()
        applyFlyby(destination,cloudArrival:openingWeatherArrival)
        if !navigationStatus.finish(token:atlasSequence,committed:true) {navigationStatus.arrive(at:label)};updateNavigationBadge()
        photoStatus="\n"+label+" · "+mode+" · local terrain"
    }

    private func showFlybyShare()throws {
        guard let point=flightPosition(at:SIMD2(flight.position.x,flight.position.z)),
              let code=FlightPlaceCode.share(location:point,altitude:flight.position.y,heading:flight.instruments.headingDegrees,
                 airframe:profile,weather:weather,coverage:flybyCoverage ?? 0.51,sun:flybySun ?? daylight.anglesDegrees,
                 camera:camera,target:geographicSubject()) else {throw FlybyCaption.Issue.input}
        let payload=try FlybyCaption.make(code:code,deployment:flybyShareBase)
        let locale=FlightLanguage.choose(handling.language,preferred:Locale.preferredLanguages)
        let panel=NativeFlybyShare(payload,locale:locale)
        let catalog=atlas(for:locale)
        while panel.present(allowImport:catalog != nil),let flightAtlas=catalog {
            guard let preview=AtlasFlybyReview.confirm("",editing:true,atlas:flightAtlas,profile:profile,
                                                       allowAircraftChange:canImportDifferentAircraft,locale:locale)
            else {continue}
            try openLiveAtlas(imported:preview)
            return
        }
    }

    private func geographicSubject()->FlightAlbum.Conditions.Subject? {
        surveySubject.flatMap { subject in
            geoAnchor?.coordinates(at:subject.point).map {
                FlightAlbum.Conditions.Subject(location:$0,fov:subject.fov,elevation:subject.elevation)
            }
        }
    }
    private func activateSourceAlpine(reset:Bool) {
        sourceAlpineOpening=SourceAlpineEntry.OpeningStep(initial:!reset)
        flybySun=SourceAlpineEntry.sun;flybyCoverage=SourceAlpineEntry.coverage
        surveySubject = .init(point:SourceAlpineEntry.landmark,elevation:SourceAlpineEntry.landmarkHeight,
                              fov:SourceAlpineEntry.landmarkFOV)
        restartLiveCloudCoordinates(anchor:surfaceViewAnchor,knownLocation:SourceAlpineEntry.reference,
                                    arrival:reset ? .restoredWeather:.geographicOnly,preserveSourceChart:true)
    }

    private var strictRenderCloudChart:StrictRenderCloudPhase.Chart? {
        guard offlineRenderer == .strictHDR,scenery==nil,showcase==nil,framedMotion==nil,
              pairedRolling==nil,mapzenRolling==nil,terrainCascade==nil,
              let source=surfaceInput,source.acceptsFramingWindow,let surface,surface.heights === samples
        else {return nil}
        return source.anchor
    }

    private func restartStrictRenderCloudPhase(anchor:GeoAnchor?,arrival:LiveCloudCoordinates.Arrival) {
        guard offlineRenderer == .strictHDR else {return}
        strictCloudStormGlow.invalidate()
        guard let anchor else {return}
        let style=weather.style
        if strictRenderCloudPhase.install(anchor:anchor,installed:strictRenderCloudChart,
            local:SIMD2(flight.position.x,flight.position.z),origin:cloudOrigin,
            wind:SIMD2(style.windX,style.windZ),arrival:arrival,column:.init(weather:weather,coverage:flybyCoverage ?? 0.51)) {
            strictExposureObserver.geographic()
        } else {strictExposureObserver.invalidate()}
    }

    private func restartLiveCloudCoordinates(anchor:GeoAnchor?,knownLocation:SIMD2<Double>?=nil,
                                             arrival:LiveCloudCoordinates.Arrival,preserveSourceChart:Bool=false,
                                             strictArrival:LiveCloudCoordinates.Arrival?=nil) {
        restartStrictRenderCloudPhase(anchor:anchor,arrival:strictArrival ?? arrival)
        guard liveGeographicWeather else {return}
        let position=SIMD2(flight.position.x,flight.position.z)
        let location:SIMD2<Double>?
        if let knownLocation {location=knownLocation}
        else if let boundary=mapzenCloudBoundary {
            location=poleChart?.coordinates(at:position) ?? anchor.flatMap {
                LiveCloudCoordinates.mapzenOrigin(anchor:$0,local:position,boundary:boundary)
            }
        } else if standalonePolarPhase {location=PolarSurface.cloudLocation(poleChart,at:position)}
        else {location=anchor?.coordinates(at:position)}
        let style=weather.style
        liveCloudCoordinates=location.flatMap {
            LiveCloudCoordinates(location:$0,local:position,renderOrigin:cloudOrigin,
                                 weatherWind:SIMD2(style.windX,style.windZ),arrival:arrival,
                                 preserveSourceChart:preserveSourceChart)
        }
        // Refused/cancelled navigation never reaches this commit point.
        if tracksLiveCamera {liveCameraPreludes.removeAll(keepingCapacity:true)}
        if let phase=liveCloudCoordinates,tracksLiveCamera || liveTurrets != nil {
            let offsets=phase.arrivalSamples(wind:SIMD2(style.windX,style.windZ),renderOrigin:cloudOrigin)
            prepareLiveCameraPrelude(phase,offsets:offsets,reset:true)
        }
        weatherDisplacement = .zero
        invalidateLayerHistory=true
    }

    private func prepareLiveCameraPrelude(_ phase:LiveCloudCoordinates,offsets:[SIMD2<Double>],reset:Bool) {
        let raw=flybyCoverage ?? 0.51
        let styles=offsets.map { _ in
            liveTurrets?.advance(weather:weather,rawCoverage:raw,seconds:phase.seed.timePerStep) ?? weather.style
        }
        if tracksLiveCamera {
            liveCameraPreludes.append(.init(weather:weather,rawCoverage:raw,
                cloudsVisible:layers.clouds,reset:reset,hero:phase.hero,origin:cloudOrigin,offsets:offsets,styles:styles))
        }
        // Sample the admitted camera and source phase before advancing motion.
        last=nil
    }

    private func settleLiveCloudWeather() {
        if offlineRenderer == .strictHDR {
            let chart=strictRenderCloudChart
            let sourceBefore=strictRenderCloudPhase.cameraPhase(chart:chart,origin:cloudOrigin)
            let style=weather.style
            if strictRenderCloudPhase.settle(chart:strictRenderCloudChart,origin:cloudOrigin,
                wind:SIMD2(style.windX,style.windZ),column:.init(weather:weather,coverage:flybyCoverage ?? 0.51)) {
                strictExposureObserver.weather(.init(weather:weather,visible:layers.clouds,cockpit:camera.mode == .cockpit,
                    coverage:flybyCoverage ?? 0.51,sun:(flybySun ?? daylight.anglesDegrees).x))
                let sourceAfter=strictRenderCloudPhase.cameraPhase(chart:chart,origin:cloudOrigin)
                strictCloudStormGlow.manualStorm(from:sourceBefore,to:sourceAfter,elapsed:elapsed,
                    scene:.init(weather:weather,coverage:flybyCoverage ?? 0.51,clouds:layers.clouds,
                                effects:layers.weatherEffects,reduced:reducedFlashes),
                    body:.init(position:flight.position,velocity:flight.velocity))
            } else {strictExposureObserver.invalidate();strictCloudStormGlow.invalidate()}
        }
        guard var phase=liveCloudCoordinates else {return}
        let style=weather.style
        let offsets=phase.settle(wind:SIMD2(style.windX,style.windZ),
                                 observingRenderOrigin:tracksLiveCamera || liveTurrets != nil ? cloudOrigin:nil)
        liveCloudCoordinates=phase
        if tracksLiveCamera || liveTurrets != nil {prepareLiveCameraPrelude(phase,offsets:offsets,reset:false)}
        invalidateLayerHistory=true
    }

    private func liveCameraCloud(eye:SIMD3<Double>,dt:Double,cockpit:Bool,solar:Double,style:WeatherStyle)->Double? {
        guard tracksLiveCamera,let phase=liveCloudCoordinates,
              let field=originalCloudField,let moisture=aircraftMoisture else {return nil}
        var filter=liveCameraLocalCloud
        func measure(_ preset:Weather,_ cover:Double,_ visible:Bool,_ hero:SIMD2<Double>,
                     _ offset:SIMD2<Double>,_ seconds:Double,_ column:WeatherStyle)->Double? {
            let env=FlightAtmosphere(weather:preset,cloudsVisible:visible,weatherEffects:layers.weatherEffects,
                cockpit:cockpit,rawCoverage:cover,altitude:eye.y,sunElevation:solar,styleOverride:column)
            let value=field.flightDensity(at:eye+SIMD3(offset.x,0,offset.y),enabled:env.enabled,style:column,
                coverage:env.coverage,hero:hero,heroStrength:env.heroClearance,moisture:moisture)
            guard (0...1).contains(value) else {return nil}
            return filter.step(weather:preset,enabled:env.enabled,seconds:seconds,measured:value)
        }
        for pending in liveCameraPreludes {
            if pending.reset {filter.resetGeographicPhase()}
            let shift=cloudOrigin-pending.origin
            for (offset,column) in zip(pending.offsets,pending.styles) {
                guard measure(pending.weather,pending.rawCoverage,pending.cloudsVisible,pending.hero,
                              offset+shift,phase.seed.timePerStep,column) != nil else {return nil}
            }
        }
        guard let amount=measure(weather,flybyCoverage ?? 0.51,layers.clouds,phase.hero,weatherTravel,dt,style) else {return nil}
        liveCameraLocalCloud=filter
        liveCameraPreludes.removeAll(keepingCapacity:true)
        return amount
    }

    private func applyFlyby(_ flyby:PreparedFlyby,cloudArrival:LiveCloudCoordinates.Arrival = .restoredWeather,
                            strictArrival:LiveCloudCoordinates.Arrival?=nil) {
        sourceAlpineOpening=SourceAlpineEntry.OpeningStep()
        flight=FixedWing(tuning:profile.tuning,position:flyby.position,yaw:flyby.yaw,altitude:flyby.position.y)
        weather=flyby.weather;flybyCoverage=flyby.coverage;flybySun=flyby.sun
        camera.select(flyby.camera,cockpitPitchDegrees:profile.cockpitPitchDegrees)
        if let orbit=flyby.orbit {camera.restoreFlyby(orbit,mode:flyby.camera)}
        surveySubject=flyby.subject
        restartLiveCloudCoordinates(anchor:flyby.anchor,arrival:cloudArrival,strictArrival:strictArrival)
    }

    private var flashShutterAvailable:Bool {
        stormVisual && hdrPolicy.enabled && layers.plan(weather:weather,coverage:flybyCoverage ?? 0.51,reduceFlashes:reducedFlashes,rain:0).shutter
    }

    private func resetFlight() {
        aircraftEnvironment?.suspend();aircraftLocalCloud=AircraftEnvironment.LocalCloud()
        shutter.cancel();precipitation.resetMotion();rainWeather=nil;rainLocalCloud=0
        if let flightSound {
            flightSound.clearThunder(stop:true)
            _=flightSound.selectStation(.off)
            _=flightSound.changeRadioVolume(0.55)
        }
        flight=profile==initialProfile ? startingFlight : startingFlight.reattached(profile.tuning,preserveRPM:false)
        weather=startingWeather;daylight = .midday
        resetGeneration+=1;atlasTask?.cancel();atlasTask=nil;atlasSequence+=1
        navigationStatus=initialNavigationStatus;atlasWeatherPolicy=AtlasWeatherPolicy();updateNavigationBadge()
        airframeTask?.cancel();mesh=initialMesh;samples=initialSamples
        showMapzenPolarEdge(samples:initialPolarSamples)
        mapzenReturnTask?.cancel();mapzenReturnStage=nil;nextMapzenReturn=0
        if mapzenChartStream != nil {streamTask?.cancel();mapzenChartStream=nil}
        if mapzenWidePolar {polarCoverage=nil;terrainCascade=nil}
        if mapzenChartEntered {
            mapzenChartEntered=false;proceduralPole=nil;startPolarChart=nil;poleRebase=false
        }
        poleChart=startPolarChart;polarPatchChangedChart=false
        worldTask?.cancel()
        if mapzenRolling != nil,let startingAnchor,let initialMesh {
            streamTask?.cancel();mapzenRolling?.reset(anchor:startingAnchor,mesh:initialMesh)
        }
        if let startingAnchor,let initialSurface {pairedRolling?.reset(anchor:startingAnchor,initial:initialSurface.snapshot)}
        renderBasis=TerrainRenderBasis();geoAnchor=startingAnchor;cloudOrigin = .zero
        invalidateLayerHistory=true
        if let initialTerrainCascade,let rollingCascade {
            terrainCascade=initialTerrainCascade;rollingAtlas=startingAtlas;alpineDense=initialAlpineDense;alpinePhoto=initialAlpinePhoto;alpineSurfaceCell=nil
            Task { await rollingCascade.reset(to:initialTerrainCascade.rings) }
        }
        if let initialPolarCoverage {
            polarCoverage=initialPolarCoverage;terrainCascade=initialTerrainCascade;polarPackedMid=initialPolarPackedMid
            polarPackedFar=initialPolarPackedFar;polarPackedShelfPhase = .zero
            polarPackedDetail=initialPolarPackedDetail
            polarLiveIntent=nil;polarDetailAircraft=nil;polarDetailWarp=0;polarAppliedDetailWarp=0
            worldStatus="\nWorld: procedural polar · 220 km coverage"
        }
        surface=initialSurface;oldSurface=nil;surfaceBlend=nil
        terrainIssue=false;nextStreamRequest=0
        flightPaused=false;elapsed=0;flightRate=FlightPlaybackRate.standard;last=nil;weatherDisplacement = .zero;thunder=FlightThunder.Clock();lightningCell=nil
        camera.select(.chase);exterior=ExteriorCamera();cockpitCamera=CockpitCamera()
        survey=SurveyCamera();surveySubject=nil
        clearFlightInput();flybySun=nil;flybyCoverage=nil
        // The original Reset settles weather even after keeping the local
        // opening scene in the strict library. Only render phase uses it.
        if let openingFlyby {applyFlyby(openingFlyby,cloudArrival:openingWeatherArrival,strictArrival:.restoredWeather)}
        else if sourceAlpineEntry != nil {activateSourceAlpine(reset:true)}
        else {
            if offlineRenderer == .strictHDR {seedStrictOfflineSolarDefault()}
            restartLiveCloudCoordinates(anchor:surfaceViewAnchor,arrival:.geographicOnly,strictArrival:.restoredWeather)
        }
    }
    private func cutCamera(_ mode:FlightCameraMode) {
        // Source setShot resets temporal history even for an explicit repeat,
        // but a repeated shot must retain its existing orbit and cameras.
        invalidateLayerHistory=true
        guard camera.cut(to:mode,cockpitPitchDegrees:profile.cockpitPitchDegrees) else {return}
        exterior=ExteriorCamera();cockpitCamera=CockpitCamera();survey=SurveyCamera()
        // A change of shot resets the orbit, not the Flyby/Atlas landmark.
        // Only a world/scene replacement or a rebase changes its coordinates.
    }
    private var acceptsFlightPointer:Bool {
        showcase==nil && framedWarmup==nil && scenery==nil && !quickMenuOpen && albumPresentation==nil
    }
    private func pointerLocation(_ event:NSEvent)->SIMD2<Double> {
        // AppKit window Y grows upward. Browser client Y grows downward.
        let p=event.locationInWindow
        return SIMD2(Double(p.x),-Double(p.y))
    }
    private func clearFlightInput() {keys.clear();cameraGesture.clear()}
    override func mouseDown(with event:NSEvent) {
        // One AppKit primary pointer; other buttons use separate dispatch.
        guard acceptsFlightPointer,event.buttonNumber==0 else {return}
        unlockFlightAudioFromInput();focusFlight()
        cameraGesture.press(id:0,button:0,at:pointerLocation(event),controlled:true)
    }
    override func mouseDragged(with event:NSEvent) {
        guard let delta=cameraGesture.move(id:0,to:pointerLocation(event),controlled:acceptsFlightPointer) else {return}
        camera.drag(horizontal:delta.x,vertical:delta.y,subjectFOV:surveySubject?.fov ?? 26)
    }
    override func mouseUp(with event:NSEvent) {cameraGesture.release(id:0)}
    override func scrollWheel(with event:NSEvent) {
        guard cameraGesture.acceptsWheel(controlled:acceptsFlightPointer,cockpit:camera.mode == .cockpit) else {return}
        camera.scroll(event.scrollingDeltaY,subjectFOV:surveySubject?.fov ?? 26)
    }
    override func keyUp(with event:NSEvent) {if let key=FlightKeyboardMetal.browser[event.keyCode] {keys.release(key)}}
    override func resignFirstResponder()->Bool {clearFlightInput();return super.resignFirstResponder()}
    override func viewWillMove(toWindow newWindow:NSWindow?) {
        if let window {
            NotificationCenter.default.removeObserver(self,name:NSWindow.didResignKeyNotification,object:window)
        }
        clearFlightInput()
        if newWindow==nil {albumPresentation?.cancel();albumShortcut?.cancel()}
        if let newWindow {
            NotificationCenter.default.addObserver(self,selector:#selector(flightWindowResigned(_:)),
                                                   name:NSWindow.didResignKeyNotification,object:newWindow)
        }
        super.viewWillMove(toWindow:newWindow)
    }
    @objc private func flightWindowResigned(_ note:Notification) {clearFlightInput()}
    private var tracksStrictDrawableHistory:Bool {
        offlineRenderer == .strictHDR && scenery==nil && showcase==nil &&
            framedWarmup==nil && framedMotion==nil && framedDrawable==nil
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        guard view === self,tracksStrictDrawableHistory,
              strictDrawableCloudHistory.resized(.init(width:Double(size.width),height:Double(size.height)))
        else {return}
        // An older command can finish, but cannot revalidate its history.
        if hdrPolicy.inFlight {hdr?.resetHistory()}
    }

    /// A frame boundary is the only place where a new world basis becomes visible.
    private func shiftRollingOrigin() {
        if commitMapzenReturn() {return}
        if !mapzenChartEntered,proceduralPole==nil,worldTask==nil,streamTask==nil,!photographInFlight,
           let seed=mapzenChartSeed,let previous=geoAnchor,let mesh,let gpu=device {
            do {
                if let staged=try seed.kind.handoff(anchor:previous,flight:flight,holding:mesh,
                                                    proceduralSamples:mapzenPolarSamples,seed:seed.patch) {
                    let coverage=seed.coverage
                    guard !mapzenWidePolar || coverage != nil else {return}
                    let next=try SurfaceMetal(coverage?.rings.far.surface ?? staged.surface,gpu:gpu)
                    let cascade=try coverage.map {try TerrainCascadeMetal($0.rings,gpu:gpu)}
                    let shift=staged.origin
                    // The old complete all-analytic window remains visible
                    // until the new chart, position, DEM and photo can commit together.
                    proceduralPole=seed.kind;poleChart=staged.chart;poleRebase=true;mapzenChartEntered=true
                    if let coverage,let cascade {polarCoverage=coverage;terrainCascade=cascade}
                    surface=next;self.mesh=next.snapshot.mesh;samples=next.heights;flight=staged.flight;geoAnchor=nil
                    surveySubject=surveySubject.flatMap { subject in
                        staged.reproject(subject.point,from:previous).map {
                            .init(point:$0,elevation:subject.elevation,fov:subject.fov)
                        }
                    }
                    cloudOrigin+=shift;thunder.shiftOrigin(by:shift);precipitation.shiftOrigin(shift)
                    if let center=lightningCell?.center {lightningCell?.center=center-SIMD3(shift.x,0,shift.y)}
                    invalidateLayerHistory=true;nextStreamRequest=0;terrainIssue=false;mapzenCreditButton?.isHidden=true
                    worldStatus="\nWorld: procedural "+seed.kind.title+(coverage != nil ? " · 220 km coverage":" · polar chart")
                    return
                }
            } catch { /* retain the complete previous chart and GPU buffers */ }
        }
        if poleRebase,let kind=proceduralPole,let chart=poleChart {
            guard worldTask==nil,!polarPatchChangedChart,let surface,let gpu=device else {return}
            do {
                if let coverage=polarCoverage {
                    guard let prior=terrainCascade,let stage=try kind.shiftWide(chart:chart,flight:flight,holding:coverage)
                    else {return}
                    let shifted=stage.field,move=stage.origin
                    let heldFar=try surface.relocated(shifted.rings.far.surface,gpu:gpu)
                    let heldCascade=try TerrainCascadeMetal(relocatingPolar:prior,to:shifted.rings,gpu:gpu)
                    let held:(PolarPackedFarMetal,PolarPackedMidMetal,PolarPackedDetailMetal)?
                    if initialPolarPackedFar != nil {
                        guard let far=polarPackedFar,let mid=polarPackedMid,let near=polarPackedDetail
                        else {throw TerrainCascade.Issue.invalid}
                        let seal=try PolarPackedTranslation(from:coverage,to:shifted,shift:move)
                        held=(try far.carrying(kind,seal:seal,gpu:gpu),try mid.carrying(kind,seal:seal,gpu:gpu),
                              try near.carrying(kind,seal:seal,gpu:gpu))
                    } else {
                        guard initialPolarPackedMid==nil,initialPolarPackedDetail==nil
                        else {throw TerrainCascade.Issue.invalid}
                        held=nil
                    }
                    polarCoverage=shifted;terrainCascade=heldCascade;self.surface=heldFar
                    polarPackedFar=held?.0;polarPackedMid=held?.1;polarPackedDetail=held?.2
                    if held != nil {polarPackedShelfPhase+=move}
                    mesh=heldFar.snapshot.mesh;samples=heldFar.heights;flight=stage.flight;poleChart=stage.chart
                    polarPatchChangedChart=true;nextStreamRequest=0
                    surveySubject=surveySubject.map {.init(point:$0.point-move,elevation:$0.elevation,fov:$0.fov)}
                    cloudOrigin+=move;thunder.shiftOrigin(by:move);precipitation.shiftOrigin(move)
                    if let center=lightningCell?.center {lightningCell?.center=center-SIMD3(move.x,0,move.y)}
                    if !sourceCloudHistory || hdr?.rebaseTranslatedHistory(translation:move,scale:1,
                                                                            resetPending:invalidateLayerHistory) != true {
                        invalidateLayerHistory=true
                    }
                    worldStatus="\nWorld: procedural polar · retaining translated 220 km bands"
                    return
                }
                guard let staged=try kind.shift(chart:chart,flight:flight,holding:surface.snapshot) else {return}
                let old=try surface.relocated(staged.surface,gpu:gpu),shift=staged.origin
                self.poleChart=staged.chart;self.surface=old;self.mesh=old.snapshot.mesh
                samples=old.heights;flight=staged.flight;polarPatchChangedChart=true
                surveySubject=surveySubject.map {.init(point:$0.point-shift,elevation:$0.elevation,fov:$0.fov)}
                cloudOrigin+=shift;thunder.shiftOrigin(by:shift);precipitation.shiftOrigin(shift)
                if let center=lightningCell?.center {lightningCell?.center=center-SIMD3(shift.x,0,shift.y)}
                // This held raster and flight moved by one pure translation.
                // Scheduling the new chart-native raster is a distinct event.
                if !sourceCloudHistory || hdr?.rebaseTranslatedHistory(translation:shift,scale:1,
                                                                        resetPending:invalidateLayerHistory) != true {
                    invalidateLayerHistory=true
                }
                nextStreamRequest=0
                worldStatus="\nWorld: procedural "+kind.title+" · chart recentered"
            } catch {worldStatus="\nWorld: procedural "+kind.title+" · retaining prior chart"}
            return
        }
        if let pairedRolling {
            guard showcase==nil,worldTask==nil,surfaceBlend==nil,!photographInFlight,let gpu=device,let surface else {return}
            do {
                guard let staged=try pairedRolling.rebase(flight) else {return}
                let next=try surface.relocated(staged.rolling.snapshot,gpu:gpu),shift=staged.shift
                // No suspension or fallible operation between these visible changes.
                self.pairedRolling=staged.rolling;geoAnchor=staged.rolling.anchor
                self.surface=next;mesh=next.snapshot.mesh;samples=next.heights;flight=staged.flight
                surveySubject=surveySubject.map {.init(point:shift.point($0.point),elevation:$0.elevation,fov:$0.fov)}
                cloudOrigin+=shift.origin;thunder.shiftOrigin(shift);precipitation.shiftOrigin(shift.origin)
                if let center=lightningCell?.center {lightningCell?.center=shift.translated(center)}
                if !sourceCloudHistory || hdr?.rebaseTranslatedHistory(shift,resetPending:invalidateLayerHistory) != true {
                    invalidateLayerHistory=true
                }
                worldStatus="\nWorld: paired terrain origin rebased"
            } catch {worldStatus="\nWorld: paired origin held · retaining current terrain"}
            return
        }
        if let mapzenRolling {
            guard showcase==nil,worldTask==nil,streamTask==nil,!photographInFlight,samples != nil else {return}
            do {
                guard let staged=try mapzenRolling.rebase(flight) else {return}
                let shift=staged.shift
                // No throwing operation or await after staging. Raw GPU height bytes are unchanged.
                self.mapzenRolling=staged.rolling;geoAnchor=staged.rolling.anchor
                mesh=staged.rolling.mesh;flight=staged.flight
                surveySubject=surveySubject.map {.init(point:shift.point($0.point),elevation:$0.elevation,fov:$0.fov)}
                cloudOrigin+=shift.origin;thunder.shiftOrigin(shift);precipitation.shiftOrigin(shift.origin)
                if let center=lightningCell?.center {lightningCell?.center=shift.translated(center)}
                invalidateLayerHistory=true
                worldStatus="\nWorld: Mapzen flight origin rebased"
            } catch {worldStatus="\nWorld: Mapzen origin held · retaining current terrain"}
            return
        }
        guard rollingCascade != nil,showcase==nil,worldTask==nil,!photographInFlight,
              let gpu=device,let current=terrainCascade?.rings,
              let shift=geoAnchor?.rebase(at:SIMD2(flight.position.x,flight.position.z))
        else {return}
        do {
            let rings=try shift.stage(current)
            let far:SurfaceMetal
            if tierPhotoMips {
                guard let original=surface,original.photography != nil else {throw TerrainCascade.Issue.invalid}
                far=try original.relocated(rings.far.surface,gpu:gpu)
            } else {far=try SurfaceMetal(rings.far.surface,gpu:gpu)}
            let previous=sourceTierMacroNormals || tierPhotoMips ? terrainCascade:nil
            let composite=try TerrainCascadeMetal(rings,gpu:gpu,sourcePhotography:tierPhotoMips,relocatedFrom:previous)
            // All fallible allocations happen before the transaction.
            renderBasis.shift(shift);geoAnchor=shift.anchor
            flight.shiftOrigin(shift)
            surveySubject=surveySubject.map { .init(point:shift.point($0.point),elevation:$0.elevation,fov:$0.fov) }
            cloudOrigin+=shift.origin
            thunder.shiftOrigin(shift);precipitation.shiftOrigin(shift.origin)
            if let center=lightningCell?.center {lightningCell?.center=shift.translated(center)}
            terrainCascade=composite;surface=far;mesh=far.snapshot.mesh;samples=far.heights
            invalidateLayerHistory=true
        } catch {
            worldStatus="\nWorld: origin shift unavailable · keeping last complete scene"
        }
    }

    private func prepareRollingCascade(around point:SIMD2<Double>,direction:SIMD2<Double>,now:Double,lens:(SIMD2<Double>,Double)?) {
        guard let rollingCascade,worldTask==nil,now>=nextStreamRequest,let gpu=device else {return}
        nextStreamRequest=now+(adaptiveCascades ? 0.18:1.5)
        let token=resetGeneration
        let basis=renderBasis
        let latitude=adaptiveCascades ? geoAnchor.flatMap {$0.coordinates(at:$0.center)?.x}:nil
        let movement:RollingTerrainCascade.Movement
        if sourceAlpineEntry != nil {
            let stepped=SIMD2(flight.position.x,flight.position.z)
            movement=SourceAlpineEntry.terrainMovement(at:basis.source(stepped),camera:direction,
                effectiveAltitude:flight.effectiveAltitude,lens:lens.map {(basis.source($0.0),$0.1)},latitude:latitude)
        } else {
            movement=RollingTerrainCascade.Movement(position:basis.source(point),forward:direction,altitude:flight.position.y,
                width:adaptiveCascades ? lens?.1 ?? .infinity:.infinity,latitude:latitude,
                survey:adaptiveCascades ? lens.map {basis.source($0.0)}:nil)
        }
        worldTask=Task { [weak self] in
            defer {self?.worldTask=nil}
            do {
                guard let candidate=try await rollingCascade.prepare(movement),
                      let self,self.resetGeneration==token,!Task.isCancelled else {return}
                let stagedAtlas:RollingAtlasSource.Staged<TerrainBaseAtlasMetal.Texture>?
                if let source=self.rollingAtlasSource {
                    let staged=try await TerrainBaseAtlasMetal.stage(source,rings:candidate.rings,device:gpu,packedDEM:self.rollingPackedDEM,adaptive:self.adaptiveCascades,previous:self.rollingAtlas)
                    guard self.resetGeneration==token,!Task.isCancelled,staged.matches(candidate.rings,adaptive:self.adaptiveCascades) else {return}
                    stagedAtlas=staged
                } else {stagedAtlas=nil}
                let stagedDense:RollingAtlasSource.Staged<AlpineDenseTexture>?
                if let source=self.alpineDenseSource {
                    let next=try await AlpineDenseTexture.stage(source,rings:candidate.rings,device:gpu,previous:self.alpineDense)
                    guard self.resetGeneration==token,!Task.isCancelled,next.matches(candidate.rings,adaptive:source.moving) else {return}
                    stagedDense=next
                } else {stagedDense=nil}
                let stagedPhoto:RollingAtlasSource.Staged<TerrainBaseAtlasMetal.Texture>?
                if let source=self.alpinePhotoSource {
                    let next=try await source.stageGPU(candidate.rings,device:gpu,previous:self.alpinePhoto)
                    guard self.resetGeneration==token,!Task.isCancelled,next.matches(candidate.rings,adaptive:source.moving) else {return}
                    stagedPhoto=next
                } else {stagedPhoto=nil}
                let rings=try basis.convert(candidate.rings)
                let far=try SurfaceMetal(rings.far.surface,gpu:gpu,sourcePhotography:self.tierPhotoMips)
                let composite=try TerrainCascadeMetal(rings,gpu:gpu,sourcePhotography:self.tierPhotoMips,
                    sourceNormals:self.sourceTierMacroNormals ? candidate.rings:nil)
                let here=SIMD2(self.flight.position.x,self.flight.position.z)
                guard await rollingCascade.admit(candidate,at:basis.source(here),
                    completedAt:stagedAtlas == nil && stagedDense == nil && stagedPhoto == nil ? nil:ProcessInfo.processInfo.systemUptime),
                      self.resetGeneration==token,!Task.isCancelled else {return}
                // No await between the complete GPU-buffer tuple assignments.
                self.terrainCascade=composite;self.surface=far;self.mesh=far.snapshot.mesh;self.samples=far.heights
                self.rollingAtlas=stagedAtlas;self.alpineDense=stagedDense;self.alpinePhoto=stagedPhoto
                self.worldStatus="\nWorld: updated complete local rings"
            } catch {
                if let self,self.resetGeneration==token,!Task.isCancelled {
                    self.worldStatus="\nWorld: keeping last complete local rings"
                }
            }
        }
    }
    private func prepareMapzenReturn(_ point:SIMD2<Double>,now:Double) {
        guard mapzenChartEntered,mapzenReturnStage==nil,mapzenReturnTask==nil,now>=nextMapzenReturn,
              let chart=poleChart,let mesh,let source=mapzenChartStream ?? terrainStream,let gpu=device,
              let intent=PolarSurface.ReturnIntent(chart:chart,holding:mesh,at:point) else {return}
        let token=resetGeneration
        nextMapzenReturn=now+1.5
        mapzenReturnTask=Task { [weak self] in
            defer {self?.mapzenReturnTask=nil}
            do {
                let stage=try await intent.prepare(from:source)
                guard let self,self.resetGeneration==token,!Task.isCancelled,self.mapzenChartEntered,
                      self.poleChart?.origin==chart.origin else {return}
                let buffer=stage.window.mesh.heights.withUnsafeBytes {
                    gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)
                }
                if let buffer {self.mapzenReturnStage=(stage,buffer)}
            } catch { /* keep the admitted analytic chart, including missing real tiles */ }
        }
    }

    private func commitMapzenReturn()->Bool {
        guard let ready=mapzenReturnStage,worldTask==nil,streamTask==nil,!photographInFlight else {return false}
        mapzenReturnStage=nil
        let stage=ready.stage,intent=stage.intent
        guard mapzenChartEntered,poleChart?.origin==intent.previous.origin,let mesh,
              let shifted=stage.admit(flight,holding:mesh) else {return false}
        let shift=SIMD2(flight.position.x-shifted.position.x,flight.position.z-shifted.position.z)
        let here=SIMD2(flight.position.x,flight.position.z)
        if let wide=polarCoverage {
            guard let ground=wide.rings.flightHeight(at:here),flight.position.y>max(0,ground) else {return false}
        }
        mapzenChartStream=stage.stream
        if mapzenWidePolar {polarCoverage=nil;terrainCascade=nil}
        self.mesh=stage.window.mesh;samples=ready.buffer;flight=shifted;geoAnchor=intent.anchor
        surface=nil;oldSurface=nil;surfaceBlend=nil
        mapzenChartEntered=false;proceduralPole=nil;startPolarChart=nil;poleChart=nil;poleRebase=false
        polarPatchChangedChart=false
        surveySubject=surveySubject.flatMap { subject in
            intent.project(subject.point).map {.init(point:$0,elevation:subject.elevation,fov:subject.fov)}
        }
        cloudOrigin+=shift;thunder.shiftOrigin(by:shift);precipitation.shiftOrigin(shift)
        if let center=lightningCell?.center {lightningCell?.center=center-SIMD3(shift.x,0,shift.y)}
        showMapzenPolarEdge(samples:0)
        invalidateLayerHistory=true;terrainIssue=false;nextStreamRequest=0
        return true
    }

    private func preparePole(_ kind:PolarSurface,around point:SIMD2<Double>,now:Double) {
        prepareMapzenReturn(point,now:now)
        guard let surface,worldTask==nil,now>=nextStreamRequest,let gpu=device else {return}
        let mesh=surface.snapshot.mesh
        let oldCenter=mesh.origin+SIMD2(repeating:Double(mesh.count-1)*mesh.spacing/2)
        let delta=point-oldCenter,chartShifted=polarPatchChangedChart
        guard chartShifted || max(abs(delta.x),abs(delta.y))>=PolarSurface.strideMeters else {return}
        let nextCenter=PolarSurface.center(near:point),token=resetGeneration
        let nextID=surface.snapshot.generation &+ 1
        nextStreamRequest=now+1
        worldTask=Task { [weak self] in
            defer {self?.worldTask=nil}
            do {
                let next=try await Task.detached(priority:.userInitiated) {
                    try kind.generate(at:nextCenter,generation:nextID)
                }.value
                guard let self,self.resetGeneration==token,!Task.isCancelled else {return}
                guard kind.admitsReplacement(next,after:surface.snapshot,flight:self.flight,chartShifted:chartShifted)
                else {throw PolarSurface.Issue.launch}
                // Both arrays move together on the same anchored lattice.
                let uploaded=try SurfaceMetal(next,gpu:gpu)
                self.surface=uploaded;self.samples=uploaded.heights;self.mesh=next.mesh
                // Re-synthesizing in the new geographic chart changes real
                // depth support. Do not reuse an old camera's cloud resolve
                // across that replacement, even though the field continues.
                if chartShifted,self.sourceCloudHistory {self.invalidateLayerHistory=true}
                self.polarPatchChangedChart=false
                self.worldStatus="\nWorld: procedural "+kind.title
            } catch {
                if let self,self.resetGeneration==token,!Task.isCancelled {
                    self.worldStatus="\nWorld: procedural "+kind.title+" · retaining previous patch"
                }
            }
        }
    }

    private func preparePolarCoverage(around point:SIMD2<Double>,direction:SIMD2<Double>,now:Double,
                                      lens:(SIMD2<Double>,Double)?) {
        if polarDetailProfile {
            if let old=polarDetailAircraft,hypot(point.x-old.x,point.y-old.y)>1200 {polarDetailWarp &+= 1}
            polarDetailAircraft=point
            polarLiveIntent=PolarSurface.DetailIntent(point:point,look:direction,altitude:flight.position.y,lens:lens)
        }
        let intent=polarLiveIntent
        guard (!polarDetailProfile || intent != nil),let kind=proceduralPole,
              let prior=polarCoverage,let surface,let gpu=device,
              worldTask==nil,now>=nextStreamRequest else {return}
        let token=resetGeneration,rebuild=polarPatchChangedChart,warp=polarDetailWarp
        let dueToWarp=warp != polarAppliedDetailWarp,highMid=initialPolarPackedMid != nil
        let highDetail=initialPolarPackedDetail != nil,highFar=initialPolarPackedFar != nil
        nextStreamRequest=now+1
        worldTask=Task { [weak self] in
            defer {self?.worldTask=nil}
            do {
                let stage=Task.detached(priority:.userInitiated) {
                    () throws -> (PolarSurface.Wide?,PolarPackedMidBand?,PolarPackedDetailBand?,PolarPackedFarBand?) in
                    let next=try kind.expanded(point:point,direction:direction,previous:prior,rebuildChart:rebuild,
                                               detailIntent:intent,warp:dueToWarp)
                    guard let next else {return (nil,nil,nil,nil)}
                    var mid:PolarPackedMidBand?,detail:PolarPackedDetailBand?
                    if highMid {
                        guard let after=next.rings.mid,let before=prior.rings.mid else {throw TerrainCascade.Issue.invalid}
                        if rebuild || !PolarBandReuse.matches(before.surface,ring:after) {mid=try PolarPackedMidBand(kind,mid:after)}
                    }
                    if highDetail,PolarPackedDetailBand.updates(from:prior,to:next,rebuild:rebuild) {
                        detail=try PolarPackedDetailBand(kind,wide:next)
                    }
                    let far:PolarPackedFarBand?=highFar && PolarPackedFarBand.updates(from:prior,to:next,rebuild:rebuild) ?
                        try PolarPackedFarBand(kind,wide:next):nil
                    return (next,mid,detail,far)
                }
                let (next,packed,packedNear,packedBase)=try await withTaskCancellationHandler(operation:{try await stage.value},
                                                                        onCancel:{stage.cancel()})
                guard let self,self.resetGeneration==token,!Task.isCancelled,
                      self.polarPatchChangedChart==rebuild,self.polarDetailWarp==warp else {return}
                guard let next else {self.polarAppliedDetailWarp=warp;return}
                guard !self.polarDetailProfile || self.polarLiveIntent?.admits(next)==true else {return}
                let here=SIMD2(self.flight.position.x,self.flight.position.z)
                guard let ground=next.rings.flightHeight(at:here),self.flight.position.y>max(0,ground),
                      prior.rings.flightHeight(at:here) != nil else {return}
                let retainedFar=rebuild ? nil:TerrainCascadeMetal.retainedPolarSurface(surface,for:next.rings.far,gpu:gpu)
                let far=try retainedFar ?? SurfaceMetal(next.rings.far.surface,gpu:gpu)
                let cascade:TerrainCascadeMetal
                if !rebuild,let previous=self.terrainCascade {
                    cascade=try TerrainCascadeMetal(refreshingPolar:previous,to:next.rings,gpu:gpu,polarNormals:self.polarNormals)
                } else {
                    cascade=try TerrainCascadeMetal(next.rings,gpu:gpu,polarNormals:self.polarNormals)
                }
                let packedMid:PolarPackedMidMetal?
                if highMid {
                    guard let mid=next.rings.mid else {throw TerrainCascade.Issue.invalid}
                    let staged:PolarPackedMidMetal?
                    if let packed {staged=try PolarPackedMidMetal(packed,gpu:gpu)}
                    else {staged=self.polarPackedMid}
                    guard let staged,staged.matches(kind:kind,mid:mid,gpu:gpu) else {throw TerrainCascade.Issue.invalid}
                    packedMid=staged
                } else {packedMid=nil}
                let packedDetail:PolarPackedDetailMetal?
                if highDetail {
                    let staged:PolarPackedDetailMetal?
                    if let packedNear {staged=try PolarPackedDetailMetal(packedNear,gpu:gpu)}
                    else {staged=self.polarPackedDetail}
                    guard let staged,staged.matches(kind,coverage:next,gpu:gpu) else {throw TerrainCascade.Issue.invalid}
                    packedDetail=staged
                } else {packedDetail=nil}
                let packedFar:PolarPackedFarMetal?
                if highFar {
                    let staged:PolarPackedFarMetal?
                    if let packedBase {staged=try PolarPackedFarMetal(packedBase,gpu:gpu)}
                    else {staged=self.polarPackedFar}
                    guard let staged,staged.matches(kind,coverage:next,gpu:gpu) else {throw TerrainCascade.Issue.invalid}
                    packedFar=staged
                } else {packedFar=nil}
                // The actual renderer sees one complete old or new tuple.
                self.polarCoverage=next;self.terrainCascade=cascade;self.surface=far;self.polarPackedMid=packedMid
                self.polarPackedFar=packedFar;self.polarPackedDetail=packedDetail
                self.mesh=far.snapshot.mesh;self.samples=far.heights
                self.polarAppliedDetailWarp=warp
                if rebuild {self.polarPatchChangedChart=false;self.polarPackedShelfPhase = .zero}
                if PolarSurface.invalidatesCloudHistory(rebuild:rebuild,detail:self.polarDetailProfile,
                                                        original:self.sourceCloudHistory) {
                    self.invalidateLayerHistory=true
                }
                self.worldStatus="\nWorld: procedural polar · 220 km coverage"
            } catch { /* preserve all three last admitted bands */ }
        }
    }

    private func prepareWorldSurface(around point:SIMD2<Double>,now:Double) {
        if let proceduralPole {
            if polarCoverage==nil {preparePole(proceduralPole,around:point,now:now)}
            else {prepareMapzenReturn(point,now:now)}
            return
        }
        if surfaceBlend != nil,now-surfaceStart>=0.45 {surfaceBlend=nil;oldSurface=nil}
        guard let input=surfaceInput,let surface,worldTask==nil,surfaceBlend==nil,now>=nextStreamRequest else {return}
        nextStreamRequest=now+1.5
        let token=resetGeneration,gpu=device,detail=flight.position.y<=6500 ? input.detail : nil
        let request=pairedRolling?.begin(at:point)
        let view=openingFlyby?.subject?.point
        let framedSubject=request==nil && input.acceptsFramingWindow && (camera.mode == .survey || camera.mode == .formation) &&
            view==surveySubject?.point ? view:nil
        let lead=point+SIMD2(flight.velocity.x,flight.velocity.z)*2
        worldTask=Task { [weak self] in
            defer {self?.worldTask=nil}
            do {
                let framed:SurfaceStream.Result?
                if let framedSubject {
                    framed=try await input.framingWindow(around:point,subject:framedSubject,lead:lead,detail:detail)
                } else {framed=nil}
                let result:SurfaceStream.Result
                if let framed {result=framed}
                else {result=try await input.stream.request(at:request?.point ?? point,base:input.base,detail:detail)}
                guard let self,let gpu,self.resetGeneration==token,!Task.isCancelled else {return}
                if framed != nil {
                    let here=SIMD2(self.flight.position.x,self.flight.position.z)
                    guard result.surface.mesh.height(at:here) != nil else {return}
                }
                if result.status == .retained {
                    self.worldStatus="\nWorld: retained loaded terrain · replacement unavailable"
                    return
                }
                self.worldStatus="\nWorld: "+result.status.rawValue+" tiles · local"
                let transition:SurfaceTransition,paired:PairedRollingFlight?
                if let request {
                    let here=SIMD2(self.flight.position.x,self.flight.position.z)
                    guard let stage=try self.pairedRolling?.stage(result,for:request,at:here) else {return}
                    transition=stage.transition;paired=stage.rolling
                } else {
                    guard surface.snapshot.generation != result.surface.generation else {return}
                    guard let aligned=SurfaceTransition.reproject(from:surface.snapshot,to:result.surface) else {
                        self.worldStatus="\nWorld: next coverage does not overlap · keeping last surface"
                        return
                    }
                    transition=aligned;paired=nil
                }
                let previous=try SurfaceMetal(transition.from,gpu:gpu,sourcePhotography:self.livePhotoMips)
                let next=try SurfaceMetal(transition.to,gpu:gpu,sourcePhotography:self.livePhotoMips)
                self.surfaceBlend=transition;self.surfaceStart=ProcessInfo.processInfo.systemUptime
                self.oldSurface=previous;self.surface=next;self.mesh=next.snapshot.mesh;self.samples=next.heights
                if let paired {self.pairedRolling=paired}
            } catch {
                if let self,self.resetGeneration==token,!Task.isCancelled {
                    self.worldStatus="\nWorld: local data missing · keeping last surface"
                }
            }
        }
    }

    private func prepareRollingTerrain(around p:SIMD2<Double>,now:Double) {
        guard proceduralPole==nil,let terrainStream=mapzenChartStream ?? terrainStream,let mesh,
              streamTask==nil,now>=nextStreamRequest else { return }
        let span=Double(mesh.count-1)*mesh.spacing,center=mesh.origin+SIMD2(repeating:span/2)
        let d=p-center
        guard max(abs(d.x),abs(d.y))>=span*0.23 else { return }
        nextStreamRequest=now+1.5
        let generation=resetGeneration,request=mapzenRolling?.begin(at:p)
        streamTask=Task { [weak self] in
            defer { self?.streamTask=nil }
            do {
                let window=try await terrainStream.update(around:request?.point ?? p)
                guard let self,self.resetGeneration==generation,!Task.isCancelled,let gpu=self.device else {return}
                let here=SIMD2(self.flight.position.x,self.flight.position.z)
                let next:GroundMesh,admitted:MapzenRollingFlight?
                if let request {
                    guard let active=self.mapzenRolling else {return}
                    let stage=try active.admit(window,for:request,at:here)
                    next=stage.mesh;admitted=stage
                } else {
                    guard let height=window.mesh.height(at:here),
                          let previous=self.mesh?.height(at:here),abs(height-previous)<1e-6 else {
                        self.terrainIssue=true
                        return
                    }
                    next=window.mesh;admitted=nil
                }
                let buffer=next.heights.withUnsafeBytes {
                    gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)
                }
                if let buffer {
                    self.mesh=next;self.samples=buffer
                    if let admitted {self.mapzenRolling=admitted}
                    self.showMapzenPolarEdge(samples:window.proceduralPolarSamples)
                    self.terrainIssue=false
                } else {self.terrainIssue=true}
            } catch {
                if let self,self.resetGeneration==generation,!Task.isCancelled {self.terrainIssue=true}
            }
        }
    }

    private func prepareShowcaseCut(_ index:Int,snapshot:LocalCaptureTerrain.Result,writer:ShowcaseVideoMetal) {
        guard showcaseCutTask==nil,let gpu=device else {return}
        showcaseCutTask=Task { [weak self,weak writer] in
            defer {self?.showcaseCutTask=nil}
            do {
                try await snapshot.ensure()
                let tex=try await TerrainBaseAtlasMetal.stage(snapshot.source,rings:snapshot.rings,device:gpu,
                                                                packedDEM:true,captureSpan:snapshot.plan.profile.window)
                guard tex.matches(snapshot.rings,captureSpan:snapshot.plan.profile.window) else {throw ShowcasePlan.Issue.detail}
                let far=try SurfaceMetal(snapshot.rings.far.surface,gpu:gpu)
                let cascade=try TerrainCascadeMetal(snapshot.rings,gpu:gpu)
                let ancillary:CaptureAncillaryMetal?
                if let assets=self?.showcase?.ancillary[index] {
                    ancillary=try CaptureAncillaryMetal(assets,device:gpu,anchor:snapshot.anchor)
                } else {ancillary=nil}
                try await snapshot.ensure()
                guard let self,let writer,self.showcaseWriter===writer,writer.next==index,!Task.isCancelled else {return}
                self.rollingAtlas=tex;self.mesh=far.snapshot.mesh;self.samples=far.heights;self.surface=far
                self.terrainCascade=cascade;self.stagedShowcaseCut=index;self.directedAncillary=ancillary
                // Each prepared scene owns this provider basis; no live rebasing during a take.
                self.geoAnchor=snapshot.anchor
                self.hdr?.resetHistory()
            } catch {writer?.fail(error)}
        }
    }

    func draw(in view: MTKView) {
        if framedWarmup != nil,photographInFlight || motionIOInFlight {return}
        showcaseWriter?.deadline()
        if let writer=showcaseWriter,!writer.ready {return}
        let plannedFrame=showcaseWriter?.next
        guard !hdrPolicy.inFlight,!(hdrPolicy.enabled && hdr?.canEncode==false) else {return}
        if let index=plannedFrame,let snapshot=showcase?.cutTerrain[index],stagedShowcaseCut != index,let writer=showcaseWriter {
            prepareShowcaseCut(index,snapshot:snapshot,writer:writer)
            return
        }
        if warmupForShowcaseFrame != plannedFrame {
            warmupForShowcaseFrame=plannedFrame;showcaseWarmupIndex=0
        }
        let warmup:ShowcasePreflight.Warmup?
        if let index=plannedFrame,let frames=showcase?.frames,frames.indices.contains(index),
           frames[index].warmup.indices.contains(showcaseWarmupIndex) {warmup=frames[index].warmup[showcaseWarmupIndex]}
        else {warmup=nil}
        let captureIndex=warmup == nil ? plannedFrame:nil
        if framedMotion == nil,scenery==nil {shiftRollingOrigin()}
        let strictWeatherChart=strictRenderCloudChart
        if offlineRenderer != .strictHDR && invalidateLayerHistory {
            hdr?.resetHistory();invalidateLayerHistory=false
        }
        guard let samples, let cloudTexture, let skyPipeline, let drawable = currentDrawable, let pass = currentRenderPassDescriptor,
              let pipeline, let queue, let command = queue.makeCommandBuffer() else {
            if offlineRenderer == .strictHDR {
                strictExposureObserver.invalidate();strictCloudStormGlow.invalidate()
            }
            return
        }
        let strictRaster:StrictDrawableCloudHistory.Raster?
        if tracksStrictDrawableHistory {
            strictRaster = .init(width:Double(drawable.texture.width),height:Double(drawable.texture.height))
            strictDrawableCloudHistory.seed(strictRaster)
        } else {strictRaster=nil}
        if let locked=framedDrawable {
            let texture=drawable.texture
            guard locked.matches(width:texture.width,height:texture.height),
                  drawableSize==CGSize(width:CGFloat(locked.width),height:CGFloat(locked.height)),
                  texture.pixelFormat == .bgra8Unorm,pass.colorAttachments[0].texture === texture else {
                abortCapture("Frozen HDR requested \(locked.width)×\(locked.height), acquired \(texture.width)×\(texture.height) or an unmatched render target.")
            }
        }
        if framedWarmup != nil {
            framedProgress="encoding the matching HDR frame"
            command.label="Tailfin frozen HDR frame"
        }
        let now = ProcessInfo.processInfo.systemUptime
        let dt:Double
        var alpineOpeningTick=false
        let motionStep:FramedMotion.Step?
        if framedWarmup==0, let mover=framedMotion {
            guard mover.steps.indices.contains(motionFrames.count) else {abortCapture("Motion frame index exceeds the pinned plan.")}
            motionStep=mover.steps[motionFrames.count]
        } else {motionStep=nil}
        directedCloudSample=nil
        if let motionStep {
            guard camera.restore(motionStep.orbit,mode:.formation) else {abortCapture("Motion camera is outside the pinned plan.")}
            dt=1/Double(FramedMotion.fps);elapsed=motionStep.time
        } else if let take=showcase,let index=plannedFrame {
            guard take.frames.indices.contains(index) else {return}
            let frame=take.frames[index]
            if let phase=take.cloudPhase {
                guard phase.indices.contains(index),phase[index].warmup.count==frame.warmup.count else {
                    showcaseWriter?.fail(ShowcasePlan.Issue.detail);return
                }
                directedCloudSample=warmup == nil ? phase[index].picture:phase[index].warmup[showcaseWarmupIndex]
            }
            flight=warmup?.flight ?? frame.flight;camera=frame.camera
            dt=warmup?.dt ?? frame.director?.dt ?? 1/Double(take.clock)
            elapsed=warmup?.elapsed ?? frame.director?.elapsed ?? Double(index+1)/Double(take.clock)
            if let f=frame.director {
                if showcaseWarmupIndex==0 {
                    if f.cameraReset {
                        exterior=ExteriorCamera();cockpitCamera=CockpitCamera();survey=SurveyCamera()
                        hdr?.resetHistory()
                    } else if (take.cloudPhase?[index].manualSettles ?? 0)>0 ||
                                take.cloudPhase?[index].explicitHistoryReset==true {
                        // A same-shot cue, material solar change or weather
                        // settle invalidates only history at the first draw.
                        hdr?.resetHistory()
                    }
                    if let aim=frame.cockpitSnap,camera.mode == .cockpit {cockpitCamera.snapLook(aim)}
                }
                weather=Weather(rawValue:f.weather) ?? weather
                flybyCoverage=f.coverage;flybySun=SIMD2(f.heading[0],f.heading[1]);surveySubject=frame.subject
                if f.relocate && index>0 && showcaseWarmupIndex==0 {
                    weatherDisplacement = .zero;thunder=FlightThunder.Clock();lightningCell=nil
                }
            }
        } else if sourceAlpineOpening.pending {
            let covered=SourceAlpineEntry.covers(flight,seconds:SourceAlpineEntry.OpeningStep.seconds,
                                                  rings:terrainCascade?.rings)
            let first=sourceAlpineOpening.take(paused:flightPaused,covered:covered)
            alpineOpeningTick=first != nil
            dt=first ?? 0
            // The opening integration advances physical time dt, not
            // the event/animation clock passed to the source first tick.
            elapsed=0
        } else {
            dt=FlightPlaybackRate.delta(seconds:now-(last ?? now),rate:flightRate,paused:flightPaused);elapsed+=dt
        }
        if showcase==nil,hdrPolicy.enabled,!flightPaused,let previous=last {
            let old=renderQuality.level
            _=renderQuality.observe((now-previous)*1000)
            if renderQuality.level != old {
                if offlineRenderer == .strictHDR {invalidateLayerHistory=true}
                else {hdr?.resetHistory()}
            }
        }
        last=now
        let axes=FlightKeyboard.axes(keys.sample(dt:dt,paused:flightPaused))
        let rawCoverage=flybyCoverage ?? 0.51
        // A covered original take already advanced the source style once.
        // Never tick the interactive turret clock again for that same draw.
        let adjustedStyle:WeatherStyle?
        if let directedCloudSample {adjustedStyle=weather.style.withCloudTop(directedCloudSample.cloudTop)}
        else {adjustedStyle=liveTurrets?.advance(weather:weather,rawCoverage:rawCoverage,seconds:dt)}
        let style=adjustedStyle ?? weather.style
        let visible=layers.plan(weather:weather,coverage:rawCoverage,reduceFlashes:reducedFlashes,rain:style.rainIntensity)
        let coverage=visible.clouds ? min(0.98,max(0.06,rawCoverage*style.coverageScale+style.coverageBias)) : 0
        let inCloud: Double
        if let originalCloudField {
            let alpineBody:Double?
            if alpineOpeningTick,let moisture=aircraftMoisture {
                alpineBody=SourceAlpineEntry.openingDensity(at:flight.position,weather:weather,raw:rawCoverage,
                    visible:layers.clouds,offset:weatherTravel,hero:weatherHero,field:originalCloudField,moisture:moisture)
            } else {alpineBody=nil}
            if let motionStep {weatherDisplacement=SIMD2(style.windX,style.windZ)*motionStep.time}
            else if liveCloudCoordinates != nil {
                liveCloudCoordinates?.advance(seconds:dt,wind:SIMD2(style.windX,style.windZ))
            } else if directedCloudSample==nil {weatherDisplacement+=SIMD2(style.windX,style.windZ)*dt}
            let sample=flight.position+SIMD3(weatherTravel.x,0,weatherTravel.y)
            inCloud=alpineBody ?? (coverage>0 ? originalCloudField.sample(sample,style:style,coverage:coverage,hero:weatherHero).w : 0)
        } else {
            inCloud=visible.clouds ? cloudVolume.density(at:flight.position+SIMD3(cloudOrigin.x,0,cloudOrigin.y),elapsed:elapsed,weather:weather) : 0
        }
        let point=SIMD2(flight.position.x,flight.position.z)
        if framedMotion == nil,scenery==nil {
            prepareRollingTerrain(around:point,now:now)
            prepareWorldSurface(around:point,now:now)
        }
        let blend=surfaceBlend,time=now-surfaceStart
        let activeRings=terrainCascade?.rings,physical=adaptiveCascades || polarCoverage != nil || sourceAlpineEntry != nil
        let terrainHeight:(SIMD2<Double>)->Double? = {p in
            physical ? activeRings?.flightHeight(at:p):activeRings?.height(at:p)
        }
        let localHeight=terrainHeight(point) ?? blend?.height(at:point,elapsed:time) ?? mesh?.height(at:point) ?? 0
        let elevation: (SIMD2<Double>) -> Double = { [mesh,terrainStream,surfaceInput] p in
            terrainHeight(p) ?? blend?.height(at:p,elapsed:time) ?? mesh?.height(at:p)
                ?? (mesh == nil ? Scene.height(p.x,p.y) : (terrainStream == nil && surfaceInput == nil ? 0 : localHeight))
        }
        let travel=SIMD2(flight.velocity.x,flight.velocity.z)
        // Leave a safety margin for heading changes and never feed a new ground
        // step an unloaded cell. A missing window cannot reset height to zero.
        let nextPoint=point+travel*max(0.1,dt)
        let waitingForTerrain=sourceAlpineEntry != nil
            ? !SourceAlpineEntry.covers(flight,seconds:dt,rings:activeRings)
            : (terrainStream != nil || surfaceInput != nil || terrainCascade != nil || proceduralPole != nil) && mesh?.height(at:nextPoint)==nil
        if !waitingForTerrain,showcase==nil,framedWarmup==nil {
        flight.step(.init(dt:dt,elapsed:elapsed,weather:weather,inCloud:inCloud,roll:axes.roll,
                          rudder:axes.rudder, throttle:axes.throttle,responseScale:handling.turnResponse.scale,
                          level:axes.level,autoLevel:handling.autoLevel),
                    ground:{ elevation(SIMD2($0,$1)) },
                    surroundingPeak:{ [mesh] x,z,yaw in
                        TerrainLookahead.peak(at:SIMD2(x,z),yaw:yaw,elevation:elevation,
                            regionalMax:{ point,radius in
                                let a=physical ? activeRings?.flightMaximum(at:point,radius:radius):mesh?.maximum(near:point,radius:radius)
                                let b=blend?.from.mesh.maximum(near:point,radius:radius)
                                if let a,let b {return max(a,b)}
                                return a ?? b
                            })
                    })
        }
        if dt>0,!waitingForTerrain,course?.status.phase=="running",
           let position=geoAnchor?.coordinates(at:SIMD2(flight.position.x,flight.position.z)) {
            do {try course?.step(seconds:dt,position:.init(lat:position.x,lon:position.y))}
            catch {course=nil}
        }
        let cockpit = camera.mode == .cockpit
        let body=SIMD3<Float>(flight.position)
        let eye, forward, right, up: SIMD3<Float>
        let fov: Float
        var terrainLens:(SIMD2<Double>,Double)?
        let aspect=Float(drawableSize.width/max(1,drawableSize.height))
        if let scenery {
            let pose=scenery.shot.camera
            func f(_ a:[Double])->SIMD3<Float> {SIMD3(Float(a[0]),Float(a[1]),Float(a[2]))}
            eye=f(pose.eye);forward=f(pose.forward);right=f(pose.right);up=f(pose.up);fov=Float(pose.verticalFOVDeg)
        } else if cockpit {
            let d=flight.instruments
            let pose=cockpitCamera.step(dt:dt,elapsed:elapsed,turbulence:weather.turbulenceScale,
                inCloud:inCloud,load:d.load,throttle:d.throttle,position:flight.position,yaw:flight.yaw,
                pitch:flight.pitch,bank:flight.bank,input:camera,pilotEye:pilotEye)
            eye=SIMD3<Float>(pose.eye)
            forward=SIMD3<Float>(pose.forward)
            right=SIMD3<Float>(pose.right)
            up=SIMD3<Float>(pose.up)
            fov=profile.cockpitFOV
        } else if camera.mode == .survey || camera.mode == .formation {
            let pose=survey.pose(position:flight.position,yaw:flight.yaw,dt:dt,aspect:Double(aspect),input:camera,
                subject:surveySubject,wingspan:profile == .heavy ? 73.8 : 11.68,elevation:elevation)
            eye=SIMD3<Float>(pose.eye)
            forward=SIMD3<Float>(pose.forward)
            right=SIMD3<Float>(pose.right)
            up=SIMD3<Float>(pose.up)
            fov=Float(pose.fov)
            let focus=pose.eye+pose.forward*pose.focus
            terrainLens=(SIMD2(focus.x,focus.z),2*pose.focus*tan(pose.fov*Double.pi/360)*max(1,Double(aspect)))
        } else {
            let pose=exterior.pose(input:camera,heavy:profile == .heavy,position:flight.position,yaw:flight.yaw,
                pitch:flight.pitch,bank:flight.bank,elapsed:elapsed,dt:dt,elevation:elevation)
            eye=SIMD3<Float>(pose.eye)
            forward=simd_normalize(SIMD3<Float>(pose.target-pose.eye))
            right=simd_normalize(simd_cross(forward,SIMD3<Float>(pose.up)))
            up=simd_cross(right,forward)
            fov=Float(pose.fovDegrees)
        }
        let electrical=visible.electric
        let imc=visible.imc
        var strike:SIMD3<Double>?
        if stormVisual || flightSound != nil {
            let velocity=flight.velocity
            let speed=hypot(velocity.x,velocity.z)
            let direction=speed>1 ? SIMD2(velocity.x/speed,velocity.z/speed) : SIMD2(-0.25,-0.968)
            strike=thunder.step(elapsed:elapsed,active:electrical,inside:imc,
                position:flight.position,velocity:velocity,forward:direction,base:style.cloudBase,top:style.cloudTop)
            if stormVisual,let center=thunder.point {
                if lightningCell?.center != center {
                    var cell=LightningChannel.build(id:thunder.state.id,aircraft:flight.position,forward:direction,
                                                    imc:imc,base:style.cloudBase,top:style.cloudTop)
                    cell.center=center;lightningCell=cell
                }
            } else {lightningCell=nil}
        }
        if let flightSound {
            let d=flight.instruments
            let ahead=SIMD3<Float>(-sin(Float(flight.yaw)),0,-cos(Float(flight.yaw)))
            let listener=eye-body
            let front=max(0,Double(simd_dot(listener,ahead))/max(1,Double(simd_length(listener))))
            let mix=FlightAudio.targets(aircraft:profile,mode:camera.mode,ias:d.indicatedKnots,rpm:d.rpm,throttle:d.throttle,
                bank:d.rollDegrees,inCloud:inCloud,weather:weather,rain:visible.rainInput,front:front)
            let arrival=strike.map { center in
                let offset=SIMD3<Float>(center)-eye
                let pan=simd_dot(offset,right)/max(1,simd_length(offset))
                let distance=simd_length(center-flight.position)
                return FlightThunder.Arrival(distance:distance,pan:Double(pan))
            }
            if let notice=flightSound.takeStreamNotice() {photoStatus="\n"+notice}
            flightSound.stormAudio(event:arrival,cabin:mix.cabin,dt:dt,active:electrical)
            flightSound.update(mix,now:now,dt:dt,aircraft:profile,mode:camera.mode,selectedFlaps:flight.flapsTarget,
                               altitudeFeet:d.altitudeFeet,inCloud:inCloud,weather:weather,stall:d.stallWarning)
        }
        let wing:WingLighting
        if wingSpill {
        let aircraftYaw=flight.yaw,aircraftPitch=flight.pitch,aircraftBank=flight.bank
        let aircraftForward=SIMD3(-sin(aircraftYaw)*cos(aircraftPitch),sin(aircraftPitch),-cos(aircraftYaw)*cos(aircraftPitch))
        let unbankedRight=SIMD3(cos(aircraftYaw),0,-sin(aircraftYaw)),unbankedUp=simd_cross(unbankedRight,aircraftForward)
        let aircraftRight=unbankedRight*cos(aircraftBank)-unbankedUp*sin(aircraftBank)
        let aircraftUp=unbankedUp*cos(aircraftBank)+unbankedRight*sin(aircraftBank)
        wing=WingLighting.sample(aircraft:profile,position:flight.position,
            right:aircraftRight,up:aircraftUp,forward:aircraftForward,elapsed:elapsed)
        } else {wing = .off}
        let effectivePulse=reducedFlashes ? 0 : wing.pulse
        let solarAngles=flybySun ?? daylight.anglesDegrees
        let coveredVolumeKey=sourcePackedLunarCloudShadow ? CloudVolumeKey.originalNight(elevation:solarAngles.x):nil
        let alpineLunarClouds=alpineWaterClouds && sourceCloudVolumeKey
        let alpineVolumeKey=alpineLunarClouds ? CloudVolumeKey.originalNight(elevation:solarAngles.x):nil
        // Weather overlays and the HDR filter see the same actual camera
        // sample. Body motion/instruments retain their own input.
        let liveCameraDensity=liveCameraCloud(eye:SIMD3<Double>(eye),dt:dt,cockpit:cockpit,solar:solarAngles.x,style:style)
        let stagedCameraCloud:ShowcaseCameraCloud?
        if let prior=directedCameraCloud {
            do {
                guard let index=plannedFrame,let phase=showcase?.cloudPhase?[index],let sample=directedCloudSample,
                      let field=originalCloudField,let moisture=aircraftMoisture
                else {throw ShowcaseCameraCloud.Issue.missingEvidence}
                let cues=showcaseWarmupIndex==0 ? phase.cameraCues:[]
                stagedCameraCloud=try prior.stage(ordinal:prior.completedOrdinal+1,cues:cues,
                    eye:SIMD3<Double>(eye),sample:sample,conditions:phase.conditions,seconds:dt,cloudsVisible:layers.clouds) {
                    point,input,conditions in
                    let column=conditions.weather.style.withCloudTop(input.cloudTop)
                    let env=FlightAtmosphere(weather:conditions.weather,cloudsVisible:layers.clouds,
                        weatherEffects:layers.weatherEffects,cockpit:cockpit,rawCoverage:conditions.coverage,
                        altitude:point.y,sunElevation:conditions.sun.x,styleOverride:column)
                    return field.flightDensity(at:point+SIMD3(input.wind.x,0,input.wind.y),enabled:env.enabled,
                        style:column,coverage:env.coverage,hero:input.hero,heroStrength:env.heroClearance,moisture:moisture)
                }
            } catch {showcaseWriter?.fail(error);return}
        } else {stagedCameraCloud=nil}
        let visualCloud:Double?
        if let stagedCameraCloud {
            guard let amount=stagedCameraCloud.amount else {showcaseWriter?.fail(ShowcaseCameraCloud.Issue.missingEvidence);return}
            visualCloud=amount
        } else {visualCloud=CloudCameraResponse.sample(camera:liveCameraDensity,body:inCloud,original:liveCloudCamera)}
        var rainFrame:FlightPrecipitation.Frame?
        var pendingPrecipitation:FlightPrecipitation?
        if rainRenderer != nil {
            var next=precipitation
            if sourceCoveredPrecipitation {
                do {
                    guard let index=plannedFrame,let cloudPhase=showcase?.cloudPhase,cloudPhase.indices.contains(index),
                          stagedCameraCloud != nil,visualCloud != nil,vaporRenderer != nil else {
                        throw FlightPrecipitation.Issue.motion
                    }
                    let cues:[FlightPrecipitation.CoveredMotion]=try (showcaseWarmupIndex==0 ? cloudPhase[index].cameraCues:[]).map { cue in
                        if cue.kind == .geographicReset {return .geographicReset}
                        guard let time=cue.seconds,let weather=cue.conditions?.weather else {throw FlightPrecipitation.Issue.motion}
                        let wind=weather.style
                        return .settle(seconds:time,wind:SIMD2(wind.windX,wind.windZ))
                    }
                    try next.replayCoveredMotion(cues)
                } catch {showcaseWriter?.fail(error);return}
            }
            let jump=rainWeather != weather
            if jump {rainWeather=weather;rainLocalCloud=visible.imc ? 0.96 : 0}
            if (liveCloudCamera || stagedCameraCloud != nil),let visualCloud {rainLocalCloud=visualCloud}
            else if visible.clouds {
                let point=SIMD3<Double>(eye)+SIMD3(weatherTravel.x,0,weatherTravel.y)
                let cloud=originalCloudField?.sample(point,style:style,coverage:coverage,hero:weatherHero).w ?? inCloud
                rainLocalCloud+=(cloud-rainLocalCloud)*(1-exp(-dt*5.8))
            } else {rainLocalCloud=0}
            let amount=FlightPrecipitation.intensity(cameraAltitude:Double(eye.y),style:style,localCloud:rainLocalCloud,imc:visible.imc)
            let rainStep=sourceCoveredPrecipitation ? min(max(dt,0),0.1):dt
            rainFrame=next.step(seconds:rainStep,velocity:flight.velocity,wind:SIMD2(style.windX,style.windZ),
                localCloud:rainLocalCloud,rain:amount,clouds:visible.clouds,imc:visible.imc,effects:layers.weatherEffects,
                cockpit:cockpit,weatherJump:jump,fov:Double(fov),height:Double(drawableSize.height))
            if sourceCoveredPrecipitation {pendingPrecipitation=next}
            else {precipitation=next}
        }
        let horizontal=SIMD2(Double(forward.x),Double(forward.z))
        let divisor=adaptiveCascades && sourceAlpineEntry==nil ? max(0.68,hypot(horizontal.x,horizontal.y)):1
        prepareRollingCascade(around:point,direction:horizontal/divisor,now:now,lens:terrainLens)
        if polarCoverage != nil {
            let subject=polarDetailProfile ? SIMD2(flight.position.x,flight.position.z):point
            preparePolarCoverage(around:subject,direction:horizontal,now:now,lens:terrainLens)
        }
        let alpineMap:AlpineMappedSurface.Active?
        if let surface=alpineMappedSurface {
            let point=SIMD2(flight.position.x,flight.position.z)
            let focus=AlpineMappedSurface.focus(point:point,altitude:flight.position.y,forward:horizontal,lens:terrainLens?.0)
            alpineMap=surface.shelf.active(renderBasis.source(focus),old:alpineSurfaceCell,basis:renderBasis)
            alpineSurfaceCell=surface.shelf.retainedCenter(renderBasis.source(focus),previous:alpineSurfaceCell,admitted:alpineMap)
        } else {alpineMap=nil}
        let alpineWetPass=AlpineMappedSurfaceMetal.wetPass(mapReady:alpineMap != nil,land:visible.terrain,water:layers.ocean)
        let inferredAlpineReflection:Bool
        if alpineWaterClouds && alpineMap==nil && alpineInferredWater && visible.terrain && layers.ocean &&
            visible.clouds && blend==nil,let surface,surface.heights === samples,
            let rings=terrainCascade?.rings,let relief=alpineDense,let photo=alpinePhoto {
            // Only a frame's measured paired inputs can replace the map as the
            // cache receiver witness. The fragment still needs a supported wet vote.
            inferredAlpineReflection=AlpineMappedSurfaceMetal.admitsInferredCloudReceiver(inferred:alpineInferredWater,
                land:visible.terrain,water:layers.ocean,paired:surface.heights === samples,
                cohesive:AlpineDenseRelief.matchesAerial(relief:relief,photo:photo,rings:rings,basis:renderBasis),settled:blend==nil)
        } else {inferredAlpineReflection=false}
        let alpineReflection=AlpineMappedSurfaceMetal.reflection(enabled:alpineWaterClouds,
            mapped:alpineMap != nil || inferredAlpineReflection,
            wetVisible:layers.ocean && (visible.terrain || alpineWetPass),cloudy:visible.clouds,sun:solarAngles.x,lunar:alpineLunarClouds)
        let projection: Float = 1/tan(fov*Float.pi/360)
        let haze = Float(style.aerialExtinction)
        let light=flybySun.map(Daylight.direction(for:)) ?? daylight.direction
        let tint = Float(max(0.18,0.5+0.5*light.y) * (1-style.stormDarkening*0.4))
        let sun = SIMD4(Float(light.x),Float(light.y),Float(light.z),
                        Float(style.sunVisibility*style.sunIntensityScale*max(0,light.y)))
        let grid = mesh.map { SIMD4(Float($0.origin.x),Float($0.origin.y),Float($0.spacing),Float($0.count)) } ?? .zero
        let oceanElevation=solarAngles.x
        // Match the weather regime as well as the authored cadence across layer toggles.
        let regime=weather.rawValue+(visible.clouds ? ":clouds":":clear")
        let stamp=AircraftEnvironment.Stamp(weather:regime,elevation:solarAngles.x,azimuth:solarAngles.y,elapsed:elapsed)
        let committedAircraftCube:MTLTexture?
        var environmentStrength:Float=1
        var coatKey=SIMD4<Float>(SIMD3<Float>(light),0),coatRadiance=SIMD4<Float>.zero
        let exteriorAirbus=airbusExteriorOptics && materialOptics && profile == .heavy && !cockpit && visible.aircraft && visiblePaintModel != nil
        var exteriorLighting:AirbusExteriorLighting?
        if let aircraftEnvironment,visible.aircraft,visiblePaintModel != nil,
           let weatherTexture,let detailTexture,let field=originalCloudField,let moisture=aircraftMoisture {
            let eyes=SIMD3<Double>(eye)
            let env=FlightAtmosphere(weather:weather,cloudsVisible:visible.clouds,weatherEffects:layers.weatherEffects,
                                    cockpit:cockpit,rawCoverage:rawCoverage,altitude:eyes.y,sunElevation:solarAngles.x,styleOverride:adjustedStyle)
            let offset=SIMD3(weatherTravel.x,0,weatherTravel.y),hero=weatherHero
            let density:(SIMD3<Double>)->Double={ p in
                field.flightDensity(at:p+offset,enabled:env.enabled,style:style,coverage:env.coverage,
                                    hero:hero,heroStrength:env.heroClearance,moisture:moisture)
            }
            let local=aircraftLocalCloud.step(weather:weather,enabled:env.enabled,seconds:dt,measured:density(eyes))
            let sunKey=AircraftEnvironment.lightDirection(elevation:solarAngles.x,sun:light)
            let transmission=env.enabled ? AircraftEnvironment.transmission(origin:flight.position,key:sunKey,top:style.cloudTop,density:density):1
            environmentStrength=Float(AircraftEnvironment.intensity(transmission:transmission,localInCloud:local))
            coatKey=SIMD4(SIMD3<Float>(sunKey),0)
            let direct=min(transmission,1-local*0.88)
            let t=min(1,max(0,(solarAngles.x+11)/7)),moon=1-t*t*(3-2*t)
            let rgb=moon>0 ? SIMD3(0.52,0.68,1.0)*(0.41*moon*style.sunVisibility*direct)
                : env.palette.sun*(env.palette.sunIntensity*direct)
            coatRadiance=SIMD4(SIMD3<Float>(rgb),0)
            if exteriorAirbus {
                exteriorLighting=AirbusExteriorLighting(env.palette,elevation:solarAngles.x,sun:light,
                    sunVisibility:style.sunVisibility,transmission:transmission,localCloud:local)
            }
            let r=AircraftEnvironment.Radiance(weather:weather,enabled:env.enabled,effects:layers.weatherEffects,
                cockpit:cockpit,coverage:rawCoverage,camera:eyes,elevation:solarAngles.x,
                azimuth:solarAngles.y,elapsed:elapsed,wind:weatherTravel,styleOverride:adjustedStyle)
            aircraftEnvironment.update(stamp:stamp,radiance:r,weather:weatherTexture,detail:detailTexture)
            committedAircraftCube=aircraftEnvironment.ready(for:stamp)
        } else {
            aircraftEnvironment?.suspend()
            aircraftLocalCloud=AircraftEnvironment.LocalCloud()
            committedAircraftCube=nil
            if exteriorAirbus {
                let env=FlightAtmosphere(weather:weather,cloudsVisible:visible.clouds,weatherEffects:layers.weatherEffects,
                    cockpit:false,rawCoverage:rawCoverage,altitude:Double(eye.y),sunElevation:solarAngles.x,styleOverride:adjustedStyle)
                exteriorLighting=AirbusExteriorLighting(env.palette,elevation:solarAngles.x,sun:light,
                    sunVisibility:style.sunVisibility,transmission:1,localCloud:0)
            }
        }
        let displays:(pfd:MTLTexture?,mfd:MTLTexture?)
        if materialOptics,profile == .light,visible.aircraft,let gpu=device {
            let primary=aircraftDraws.contains(where:{$0.optics.pfd})
            let multi=aircraftDraws.contains(where:{$0.optics.mfd})
            let radarDensity:((SIMD3<Double>)->Double)?
            if let field=originalCloudField,visible.clouds,layers.weatherEffects {
                let travel=SIMD3(weatherTravel.x,0,weatherTravel.y),hero=weatherHero
                radarDensity={field.sample($0+travel,style:style,coverage:coverage,hero:hero).w}
            } else {radarDensity=nil}
            let p=SIMD2(flight.position.x,flight.position.z)
            let terrainKey=mesh.flatMap { m in m.height(at:p).map { _ in
                "\(resetGeneration):\(surface?.snapshot.generation ?? 0):\(m.origin.x):\(m.origin.y):\(m.spacing):\(m.count)"
            }}
            let instrument=flight.instruments
            // The procedural poles are not satellite maps. Use only the last
            // committed, georeferenced RGB grid, in the same frame as flight.
            let satellite=multi && proceduralPole == nil && (surfaceInput != nil || geoAnchor != nil)
                ? surface.flatMap { CirrusMFD.Satellite($0.snapshot) } : nil
            let navigation=CirrusNavigation.Nav(position:p,heading:instrument.headingDegrees,route:flight.route,location:navigationStatus.location)
            let overlay=CirrusNavigation.Display(nav:navigation,flight:instrument,elapsed:elapsed,weather:weather,
                knownGround:terrainKey != nil,onGround:false,reducedFlashes:reducedFlashes,autopilot:flight.autopilot,
                selection:flight.selectedAltitude,target:max(flight.selectedAltitude,flight.msaFloor),
                altMode:Altitude.mode(current:flight.position.y,target:flight.effectiveAltitude,verticalSpeed:flight.velocity.y))
            let coords=terrainKey != nil ? surfaceViewAnchor?.coordinates(at:p) : nil
            displays=pfdDisplay.update(gpu:gpu,dt:dt,cockpit:cockpit,instruments:instrument,
                position:p,station:flightSound?.radioStation ?? .off,radioPhase:flightSound?.radioPhase ?? .off,
                overlay:overlay,route:flight.route,coordinates:coords,altitude:flight.position.y,terrainRevision:terrainKey,elapsed:elapsed,weather:weather,location:String(resetGeneration),
                primary:primary,multi:multi,density:radarDensity,satellite:satellite) { [mesh,blend] p in
                    // Use the supplied terrain window only, never the synthetic preview or flight-height fallback.
                    blend?.height(at:p,elapsed:time) ?? mesh?.height(at:p)
                }
        } else {displays=(nil,nil)}
        let readoutTexture:MTLTexture?
        if materialOptics,profile == .heavy,cockpit,visible.aircraft,
           aircraftDraws.contains(where:{$0.optics.airbusReadout}),let gpu=device {
            readoutTexture=airbusPanel.update(gpu:gpu,elapsed:elapsed,state:flight.instruments,
                selectedMeters:flight.selectedAltitude,autopilot:flight.autopilot)
        } else {readoutTexture=nil}
        let panesTexture:MTLTexture?
        if materialOptics,profile == .heavy,cockpit,visible.aircraft,
           aircraftDraws.contains(where:{$0.optics.airbusPanes}),let gpu=device {
            let position=SIMD2(flight.position.x,flight.position.z)
            let coords=mesh?.height(at:position) != nil ? surfaceViewAnchor?.coordinates(at:position) : nil
            panesTexture=airbusPanes.update(gpu:gpu,elapsed:elapsed,frame:.init(flight:flight.instruments,
                selectedMeters:flight.selectedAltitude,autopilot:flight.autopilot,location:navigationStatus.location,
                waypoint:flight.route?.current.name,coordinates:coords,altMode:Altitude.mode(current:flight.position.y,target:flight.effectiveAltitude,verticalSpeed:flight.velocity.y).rawValue))
        } else {panesTexture=nil}
        let capWaterReady=mapzenCapWater && mapzenChartEntered &&
            MapzenCapWaterMetal.admits(kind:proceduralPole,rings:polarCoverage?.rings)
        let oceanPalette=(localOcean || directedAncillary != nil || capWaterReady) ? FlightAtmosphere(weather:weather,cloudsVisible:layers.clouds,
            weatherEffects:layers.weatherEffects,cockpit:cockpit,rawCoverage:rawCoverage,altitude:Double(eye.y),
            sunElevation:oceanElevation,styleOverride:adjustedStyle).palette : nil
        let liveLandGeography=(livePairedLand || terrainBiome) && scenery==nil && framedWarmup==nil && showcase==nil
        let latitude=(localOcean || liveLandGeography) ? surfaceViewAnchor?.coordinates(at:SIMD2(flight.position.x,flight.position.z))?.x : nil
        let nightFrame:(texture:MTLTexture,view:NightEmissionMetal.View)?
        if let capture=directedAncillary {
            nightFrame=(capture.night,.init(transform:capture.nightTransform))
        } else if let nightLights {
            if let anchor=surfaceInput?.anchor ?? geoAnchor {
                nightFrame=nightLights.prepare(anchor:anchor,point:SIMD2(flight.position.x,flight.position.z),sunY:light.y)
            } else {nightFrame=(nightLights.blank,.init(transform:.zero))}
        } else {nightFrame=nil}
        if let scheduled=showcase?.report.plannedMappedNightCuts {
            let needsMosaic=scheduled.contains(stagedShowcaseCut)
            guard let capture=directedAncillary,let nightFrame,nightFrame.texture === capture.night,
                  capture.nightTransform.w==(needsMosaic ? 1:0),
                  nightFrame.texture.pixelFormat == .r8Unorm,
                  nightFrame.texture.width==(needsMosaic ? 768:1),nightFrame.texture.height==nightFrame.texture.width,
                  !(Daylight.direction(for:solarAngles).y<0.064 && !needsMosaic)
            else {showcaseWriter?.fail(CloudRenderGraph.Issue.layout);return}
        }
        let climates=OceanReef.opticalTropics(latitude:latitude,localWater:localOcean,waterOverride:tropicalOverride)
        let packedClimate:(latitude:Double,weight:Double)?
        if sourcePackedLandClimate {
            guard showcase != nil,let latitude=geoAnchor?.coordinates(at:SIMD2(flight.position.x,flight.position.z))?.x,
                  let weight=OceanReef.admittedLandClimate(latitude:latitude)
            else {showcaseWriter?.fail(CloudRenderGraph.Issue.layout);return}
            packedClimate=(latitude,weight)
        } else {packedClimate=nil}
        // Water has its own independent value. Preserve the prior land
        // lighting unless the current covered chart explicitly owns it.
        let landTropical=packedClimate?.weight ?? (liveLandGeography ? climates.land:(terrainBiome ? climates.water:0))
        let surveyProjection=StrictSurveyProjection.select(strictInteractive:tracksStrictDrawableHistory,
            survey:camera.mode == .survey,sharedWriters:strictSurveyProjectionAvailable)
        if surveyProjection.near != strictLastCameraNear {
            strictLastCameraNear=surveyProjection.near;invalidateLayerHistory=true
            if hdrPolicy.inFlight {hdr?.resetHistory()}
        }
        var uniform=Uniforms(eye:SIMD4(eye,surveyProjection.eyeWord),forward:SIMD4(forward,0),right:SIMD4(right,0),
            up:SIMD4(up,0),lens:SIMD4(projection/max(0.1,aspect),projection,haze,tint),grid:grid,sun:sun,
            fog:SIMD4(Float(style.cloudBase),Float(style.cloudTop),Float(visible.clouds ? style.densityMultiplier*style.extinctionSigma : 0),Float(style.coverageBias)),
            wind:SIMD4(Float(originalCloudField == nil ? style.windX : weatherTravel.x),
                       Float(originalCloudField == nil ? style.windZ : weatherTravel.y),Float(elapsed),Float(style.stormDarkening)),
            cloudLayers:SIMD4(Float(style.cloudBase),Float(style.cloudTop),Float(style.stormDarkening),Float(style.overcastMix)),
            cloudStyle:SIMD4(Float(weatherHero.x),Float(weatherHero.y),Float(style.heroClearance),Float(style.imcCoreStrength)),
            cloudCoverage:SIMD4(Float(coverage),1/Float(max(1,drawableSize.height)),Float(style.densityMultiplier),Float(style.extinctionSigma)),
            surface:SIMD4(surface == nil ? 0 : 1,Float(blend == nil ? 1 : SurfaceTransition.weight(time)),0,
                          (framedWaterCoverage || surfaceInput?.hasWaterCoverage==true) ? 1:0),
            ocean:SIMD4(layers.terrain ? 1 : 0,layers.ocean ? 1 : 0,Float(OceanReef.wind(SIMD2(style.windX,style.windZ))),Float(style.rainWetness)),
            waterSun:SIMD4(SIMD3<Float>((oceanPalette?.sun ?? .zero)*OceanReef.sunScale(elevation:oceanElevation,styleScale:style.sunIntensityScale)),0),waterSky:SIMD4(SIMD3<Float>(oceanPalette?.mid ?? .zero),0),
            waterHorizon:SIMD4(SIMD3<Float>(oceanPalette?.horizon ?? .zero),Float(landTropical)),
            waterWarm:SIMD4(SIMD3<Float>(oceanPalette?.warm ?? .zero),Float(climates.water)),
            cloudOrigin:SIMD4(Float(cloudOrigin.x),Float(cloudOrigin.y),0,0),
            localOceanChart:LiveOceanPhaseMetal.uniforms(originalOceanPhase ? pairedRolling?.basis:nil))
        let animated:[AirframeAffine]?
        var materialEffects:AirframeControls.Effects?
        if controlRigEnabled,let animatedAircraft {
            let u=AirframeControls.Input(dt:framedMotion == nil ? dt:0,elapsed:framedMotion == nil ? elapsed:0,rpm:flight.engine.rpm,throttle:flight.engine.throttle,
                    flaps:flight.flapsActual,aileron:flight.lateral.aileron,elevator:flight.elevator,
                    rudder:flight.lateral.rudder,weather:weather,camera:camera.mode)
            materialEffects=controlsRig.step(u,allowFlashes:!reducedFlashes)
            animated=animatedAircraft.controlledPose(profile:profile,input:u,state:controlsRig)
        } else {animated=airframeClip.flatMap {animatedAircraft?.pose(clip:$0,seconds:elapsed)}}
        let yaw=Float(flight.yaw),pitch=Float(flight.pitch),bank=Float(flight.bank)
        let f=SIMD3<Float>(-sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))
        let r=SIMD3<Float>(cos(yaw),0,-sin(yaw)),u=simd_cross(r,f)
        let rolledRight=r*cos(bank)-u*sin(bank),rolledUp=u*cos(bank)+r*sin(bank)
        var model=AircraftPose(origin:SIMD4(body,0),forward:SIMD4(f,0),
            right:SIMD4(rolledRight,0),up:SIMD4(rolledUp,0))
        var encodedDraws=0,encodedOceanSegments=0,encodedAirbus=0,encodedAirbusCoats=0
        var encodedSurface:SurfaceStream.Snapshot?
        var shadowProof:FlightCapture.Shadow?
        var aerialProof:FlightCapture.TerrainAerial?
        var admittedFixedPhotoMips=false,admittedAerial=false,admittedCityAerial=false,admittedLiveNormals=false,admittedLiveWaterReflection=false
        var admittedPolarWaterClouds=false
        var wetSunProof:FlightCapture.WetTerrainSun?
        var photoRasterProof:PairedPhotoRaster.Evidence?
        var outerProof:SceneryOuterRing.Evidence?
        var outerPhotoProof:SceneryOuterPhoto.Evidence?
        var outerSeamProof:SceneryOuterSeam.Evidence?
        var normalProof:PairedTerrainNormalMetal.Evidence?
        var landLightProof:PairedLandLightingMetal.Evidence?
        var skyProof:FlightDaylightSkyMetal.Evidence?
        var fineTerrainProof:SceneryFineTerrain.Evidence?
        var shoreRasterProof:PairedShoreRaster.Evidence?
        var shoreSurveyProof:PairedShoreRaster.SurveyEvidence?
        var waterOpticsProof:SceneryCapture.WaterOpticsEvidence?
        var ridgeWaterProof:RidgeWaterReceiverMetal.Evidence?
        var goldenProof:SceneryCapture.GoldenLightEvidence?
        var packedTerrainSunBound=false,packedLandClimateBound=false,packedGroundLightBound=false
        var packedCloudShadowActive:Bool?,packedMappedReflectionActive:Bool?
        var packedGeometricBumpBound=false,packedThermalBound=false
        var coveredRainEncoded=false,coveredVaporEncoded=false,packedSpectralBound=false
        var packedCityAerialVertices=0,packedCityCurvedVertices=0,packedCityLitVertices=0,packedCityRoofVertices=0,packedCityStreetVertices=0
        var stagedCityShadow:CompletedCityShadow?
        var stagedLiveCityAtlas:LiveAtlasWrite?
        let packedThermalTarget=sourcePackedThermal?[stagedShowcaseCut]
        func cameraAerialSky()->SkyRadiance.Input {
            AircraftEnvironment.Radiance(weather:weather,enabled:layers.clouds,effects:layers.weatherEffects,
                cockpit:cockpit,coverage:rawCoverage,camera:SIMD3<Double>(eye),elevation:solarAngles.x,
                azimuth:solarAngles.y,elapsed:elapsed,wind:weatherTravel,styleOverride:adjustedStyle).sky
        }
        // Original city uses the unmirrored atmosphere uniform. This input
        // is distinct from the mirror-camera ray used by glazing.
        let sharedHarborAerial=sourcePackedHarborAerial==nil ? nil:cameraAerialSky()
        let liveCityDraw:Range<Int>?
        if directedAncillary==nil,surfaceInput?.originalCityAltitude==true,let surface,let buffer=surface.buildingVertices {
            if liveCityUpload?.buffer !== buffer {
                liveCityUpload=(buffer,LiveCityDrawWindow(vertices:surface.snapshot.buildings))
            }
            liveCityDraw=liveCityUpload?.selection?.range(altitude:flight.position.y,stock:true) ?? (0..<0)
        } else {
            liveCityUpload=nil;liveCityDraw=nil
        }
        func prepareCityAtlas(_ buffer:MTLCommandBuffer)throws->CityShadowMetal.Params {
            stagedCityShadow=nil;stagedLiveCityAtlas=nil
            var shadow=CityShadowMetal.Params()
            let caster:MTLBuffer?,casterFirst:Int,casterCount:Int
            if let capture=directedAncillary {
                caster=capture.buildings;casterFirst=0;casterCount=capture.count
            } else {
                caster=surface?.buildingVertices;casterFirst=liveCityDraw?.lowerBound ?? 0
                casterCount=liveCityDraw?.count ?? surface?.snapshot.buildings.count ?? 0
            }
            let cityFocus=sourcePackedCityFocus?[stagedShowcaseCut]
            if sourcePackedCityFocus != nil,
               (directedAncillary==nil || (casterCount>0) != (cityFocus != nil)) {throw CloudRenderGraph.Issue.layout}
            let liveRefresh=directedAncillary==nil && surfaceInput?.originalCityShadowCadence==true
            if !liveRefresh && liveCityAtlasBuffer != nil {
                liveCityAtlasHistory.reset();liveCityAtlasBuffer=nil;completedLiveCityAtlas=nil
            }
            let cityLight=sourcePackedCityShadowCadence || liveRefresh ? light:SIMD3(Double(sun.x),Double(sun.y),Double(sun.z))
            let shadowFocus:SIMD3<Double>?
            if let cityFocus {shadowFocus=cityFocus}
            else if directedAncillary==nil,surfaceInput?.originalCityShadowFocus==true {
                // Do not borrow the aircraft's height or an unknown atlas
                // point when the camera look falls outside the admitted pair.
                shadowFocus=LiveCityShadowFocus.point(aircraft:flight.position,direction:SIMD3<Double>(forward),
                    opticalAim:terrainLens?.0).flatMap { target in
                        surface.flatMap {LiveCityShadowFocus.admit(target,mesh:$0.snapshot.mesh)}
                    }
            } else {shadowFocus=SIMD3(flight.position.x,localHeight,flight.position.z)}
            let projection=cityShadow != nil && caster != nil && casterCount>0 ? shadowFocus.flatMap {
                CityShadowProjection(focus:$0,sun:cityLight,terrainVisible:visible.terrain && blend==nil,hasCaster:true)
            }:nil
            if sourcePackedCityShadowCadence,cityFocus != nil {
                // Stock advances the geometry eye each picture, but preserves
                // its last successfully rendered atlas and mapping until due.
                guard let cityShadow,let caster,casterCount>0,let projection,
                      visible.terrain,blend==nil,
                      let chosen=CityShadowCadence.action(previous:completedCityShadow?.stamp,cut:stagedShowcaseCut,
                          elapsed:elapsed,sun:cityLight,terrainVisible:true,hasCaster:true)
                else {throw CloudRenderGraph.Issue.layout}
                switch chosen {
                case .dormant:
                    guard !projection.active else {throw CloudRenderGraph.Issue.layout}
                case .reuse(let stamp):
                    guard projection.active,let completedCityShadow,completedCityShadow.stamp==stamp,
                          completedCityShadow.params.curvedEye.z==1
                    else {throw CloudRenderGraph.Issue.layout}
                    shadow=completedCityShadow.params
                    shadow.origin.w=1
                case .draw(let stamp,let active):
                    guard active==projection.active,eye.x.isFinite,eye.z.isFinite else {throw CloudRenderGraph.Issue.layout}
                    let params=CityShadowMetal.Params(projection,curvedEye:SIMD2(eye.x,eye.z))
                    guard cityShadow.encode(command:buffer,positions:caster,count:casterCount,first:casterFirst,params:params)
                    else {throw CloudRenderGraph.Issue.layout}
                    shadow=params
                    stagedCityShadow=(stamp,params)
                }
            } else if liveRefresh {
                // The actual immutable buffer and admitted draw range own the
                // lease, not merely the terrain request's generation number.
                let admitted=projection != nil && visible.terrain && blend==nil && casterCount>0 ? caster:nil
                if liveCityAtlasBuffer !== admitted {
                    liveCityAtlasRevision &+= 1
                    liveCityAtlasBuffer=admitted;completedLiveCityAtlas=nil
                }
                let key=admitted.map {_ in LiveCityAtlasCadence.Geometry(buffer:liveCityAtlasRevision,reset:resetGeneration,
                    draw:casterFirst..<(casterFirst+casterCount))}
                switch liveCityAtlasHistory.action(geometry:key,elapsed:elapsed,sun:cityLight) {
                case .some(.reuse(let token)):
                    if let complete=completedLiveCityAtlas,complete.token==token {shadow=complete.params}
                    else {liveCityAtlasHistory.reset();completedLiveCityAtlas=nil}
                case .some(.draw(let token)):
                    completedLiveCityAtlas=nil
                    if let cityShadow,let admitted,let projection,projection.active {
                        let params=CityShadowMetal.Params(projection)
                        if cityShadow.encode(command:buffer,positions:admitted,count:casterCount,first:casterFirst,params:params) {
                            stagedLiveCityAtlas=(token,params);shadow=params
                        } else {liveCityAtlasHistory.finish(token,success:false)}
                    } else {liveCityAtlasHistory.finish(token,success:false)}
                case .none,.some(.dormant):
                    if key==nil {completedLiveCityAtlas=nil}
                }
            } else if let cityShadow,let caster,casterCount>0,let projection,projection.active {
                let curveEye=sourcePackedCityCurvature != nil ? SIMD2(eye.x,eye.z):nil
                let params=CityShadowMetal.Params(projection,curvedEye:curveEye)
                if cityShadow.encode(command:buffer,positions:caster,count:casterCount,first:casterFirst,params:params) {shadow=params}
            }
            if !sourcePackedCityShadowCadence,sourcePackedCityCurvature != nil,casterCount>0,visible.terrain,blend==nil,sun.y>0.035,
               (shadow.origin.w<0.5 || shadow.curvedEye != SIMD4(eye.x,eye.z,1,0)) {
                throw CloudRenderGraph.Issue.layout
            }
            if cityFocus != nil,visible.terrain,blend==nil,cityLight.y>0.035 {
                guard let projection,projection.active,
                      shadow.origin==SIMD4(SIMD3<Float>(projection.origin),1)
                else {throw CloudRenderGraph.Issue.layout}
            }
            return shadow
        }
        // Renderer-only values: the body, instruments, weather controls and
        // physical coast/terrain continue to consume weatherTravel/weatherHero.
        var renderWeatherWind=weatherTravel,renderWeatherHero=weatherHero
        var renderCloudStyle=adjustedStyle
        var strictDryShadowBasis:StrictDryCloudShadow.Basis?
        func render(_ buffer:MTLCommandBuffer,_ target:MTLRenderPassDescriptor,
                    _ land:MTLRenderPipelineState,_ sky:MTLRenderPipelineState,
                    _ modelPipeline:MTLRenderPipelineState?,_ palette:SkyLighting?,_ cloudSurface:CloudNativeCaches.View?=nil,_ harborView:HarborReflectionMetal.View?=nil,
                    prepareReflected:((HarborReflectionMetal.SunAtlas)throws->HarborReflectionMetal.View?)?=nil,
                    preparedAtlas:CityShadowMetal.Params?=nil,strictBackground:StrictSkyFrame?=nil) throws {
            // Reset on every invocation: an abandoned HDR encoder may already
            // have emitted geometry before the legacy retry uses a new buffer.
            encodedDraws=0;encodedOceanSegments=0;encodedAirbus=0;encodedAirbusCoats=0
            encodedSurface=nil;shadowProof=nil;aerialProof=nil;admittedFixedPhotoMips=false;admittedAerial=false;admittedCityAerial=false;admittedLiveNormals=false;admittedLiveWaterReflection=false;wetSunProof=nil;photoRasterProof=nil;outerProof=nil;outerPhotoProof=nil;outerSeamProof=nil;normalProof=nil;landLightProof=nil;skyProof=nil;fineTerrainProof=nil;shoreRasterProof=nil;shoreSurveyProof=nil;waterOpticsProof=nil;ridgeWaterProof=nil
            goldenProof=nil;packedTerrainSunBound=false;packedLandClimateBound=false;packedGroundLightBound=false;packedCloudShadowActive=nil;packedMappedReflectionActive=nil;packedGeometricBumpBound=false;packedThermalBound=false;coveredRainEncoded=false;coveredVaporEncoded=false;packedSpectralBound=false;packedCityAerialVertices=0;packedCityCurvedVertices=0;packedCityLitVertices=0;packedCityRoofVertices=0;packedCityStreetVertices=0
            admittedPolarWaterClouds=false
            var goldenSunBound=false,goldenReflectionBound=false
            var shadow:CityShadowMetal.Params
            if let preparedAtlas {shadow=preparedAtlas}
            else {shadow=try prepareCityAtlas(buffer)}
            let readyHarbor:HarborReflectionMetal.View?
            if let prepareReflected {
                // Original city.render issues the current caster (or reuses its
                // completed map) before reflecting the same visible material.
                guard let cityShadow,palette != nil else {throw CloudRenderGraph.Issue.layout}
                readyHarbor=try prepareReflected(.init(params:shadow,atlas:cityShadow.atlas))
            } else {readyHarbor=harborView}
            var aircraftShadow=AirbusSelfShadowMetal.Inputs.disabled
            if let airbusSelfShadow,let aircraftBuffer,let exteriorLighting,
               let animated, animated.count==aircraftDraws.count,
               let sunShadow=AirbusSelfShadow(position:flight.position,light:exteriorLighting.keyDirection) {
                let bodyDraws=aircraftDraws.enumerated().filter {$0.element.airbusGroup==1}
                // The original stock exterior is all opaque. Decline unsupported alpha casters as a group.
                if aircraftDraws.contains(where:{$0.airbusGroup==2}),!bodyDraws.isEmpty,
                   bodyDraws.allSatisfy({!$0.element.decal && !$0.element.airbusBlend && !$0.element.optics.canopy && $0.element.options.y<0}) {
                    aircraftShadow=AirbusSelfShadowMetal.Inputs(sunShadow)
                    try airbusSelfShadow.encode(buffer) { caster in
                        caster.setVertexBytes(&aircraftShadow,length:MemoryLayout<AirbusSelfShadowMetal.Inputs>.stride,index:0)
                        caster.setVertexBuffer(aircraftBuffer,offset:0,index:1)
                        caster.setVertexBytes(&model,length:MemoryLayout<AircraftPose>.stride,index:2)
                        for (i,surface) in bodyDraws {
                            // Three r187 non-VSM shadows cast the back faces of one-sided materials.
                            caster.setCullMode(surface.airbusSpecial.doubleSided ? .none:.front)
                            var node=NodePose(animated[i])
                            caster.setVertexBytes(&node,length:MemoryLayout<NodePose>.stride,index:3)
                            caster.drawPrimitives(type:.triangle,vertexStart:surface.start,vertexCount:surface.count)
                        }
                    }
                    shadowProof=FlightCapture.Shadow(mapWidth:airbusSelfShadow.map.width,mapHeight:airbusSelfShadow.map.height,
                        casterDraws:bodyDraws.count,twoSidedCasterDraws:bodyDraws.filter {$0.element.airbusSpecial.doubleSided}.count)
                }
            }
            guard let encoder=buffer.makeRenderCommandEncoder(descriptor:target) else {throw CloudRenderGraph.Issue.encoder}
            if cloudSurfaceShadows {
                let admitted=palette == nil ? nil:cloudSurface
                let daylightKey=SIMD3(sun.x,sun.y,sun.z)
                let sourceReceiver=livePairedWaterSun || sourcePackedLunarCloudShadow || alpineLunarClouds
                let receiverKey=sourceReceiver ? (admitted?.volumeKey.map {SIMD3<Float>($0.direction)} ?? daylightKey):daylightKey
                let active=admitted != nil && receiverKey.y>0
                var receiver=CloudReceiverUniform(eyeBase:SIMD4(eye.x,eye.z,Float(style.cloudBase),0),
                    windTop:SIMD4(Float(weatherTravel.x),Float(weatherTravel.y),Float(style.cloudTop),0),
                    solarActive:SIMD4(receiverKey,active ? 1:0),
                    nearPlacement:admitted?.nearPlacement ?? .zero,farPlacement:admitted?.farPlacement ?? .zero)
                encoder.setFragmentBytes(&receiver,length:MemoryLayout<CloudReceiverUniform>.stride,index:11)
                encoder.setFragmentTexture(admitted?.nearLight ?? cloudTexture,index:16)
                encoder.setFragmentTexture(admitted?.farLight ?? cloudTexture,index:17)
                goldenSunBound=active
                if alpineLunarClouds,let admitted,admitted.volumeKey != alpineVolumeKey {
                    encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                }
                if sourcePackedCloudShadow {
                    let minimumSun:Double=sourcePackedLunarCloudShadow ? -90:-4
                    guard palette != nil,target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                          (minimumSun...90).contains(solarAngles.x),
                          !sourcePackedLunarCloudShadow || sourcePackedMappedCloudKey==(directedAncillary != nil),
                          admitted.map({$0.volumeKey==coveredVolumeKey}) ?? true
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                    packedCloudShadowActive=active
                }
            }
            if livePairedWaterFlash,palette != nil {
                let intensity=electrical && !reducedFlashes && lightningCell != nil ? thunder.state.intensity:0
                var sourceFlash=SIMD4(Float(lightningCell?.center.x ?? 0),Float(lightningCell?.center.y ?? 0),
                     Float(lightningCell?.center.z ?? 0),Float(intensity))
                encoder.setFragmentBytes(&sourceFlash,length:MemoryLayout<SIMD4<Float>>.stride,index:21)
            }
            if livePairedLandFlash,palette != nil {
                var flash=LivePairedLandFlashMetal.state(electrical:electrical,reduced:reducedFlashes,
                    center:lightningCell?.center,intensity:thunder.state.intensity)
                encoder.setFragmentBytes(&flash,length:MemoryLayout<SIMD4<Float>>.stride,index:22)
            }
            if polarLandMaterial,let palette {
                guard proceduralPole == .antarctic,let surface,surface.heights === samples,blend==nil,
                      polarCoverage != nil,terrainCascade?.mid != nil,terrainCascade?.detail != nil,
                      target.colorAttachments[0].texture?.pixelFormat == .rgba16Float
                else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                let direct=palette.sun*OceanReef.sunScale(elevation:solarAngles.x,styleScale:style.sunIntensityScale)
                let flash=lightningCell?.center ?? .zero
                let intensity=stormVisual && electrical && !reducedFlashes ? thunder.state.intensity:0
                var land=BiomeUniform(sun:SIMD4(SIMD3<Float>(direct),0),sky:SIMD4(SIMD3<Float>(palette.mid),0),
                    horizon:SIMD4(SIMD3<Float>(palette.horizon),0),flash:SIMD4(SIMD3<Float>(flash),Float(intensity)),thermal:.zero)
                encoder.setFragmentBytes(&land,length:MemoryLayout<BiomeUniform>.stride,index:PolarLandMaterialMetal.slot)
            }
            if terrainBiome,let palette {
                let flash=lightningCell?.center ?? .zero
                let intensity = stormVisual && electrical && !reducedFlashes ? thunder.state.intensity:0
                let thermal:SIMD2<Double>?
                if let expected=packedThermalTarget {
                    guard showcase != nil,let geoAnchor,let terrainCascade,
                          HydrothermalBasin.coveredOrigin(in:geoAnchor,rings:terrainCascade.rings)==expected,
                          surface?.heights === samples,blend==nil,
                          target.colorAttachments[0].texture?.pixelFormat == .rgba16Float
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                    thermal=expected
                } else {thermal=hydrothermal ? geoAnchor.flatMap {HydrothermalBasin.origin(in:$0)} : nil}
                let rolling=rollingAtlas?.values
                let directScale=sourcePackedGroundLight ?
                    OceanReef.sunScale(elevation:solarAngles.x,styleScale:style.sunIntensityScale) :
                    style.sunIntensityScale*style.sunVisibility
                // Keep the shipped floating-point order for the control arm.
                let direct=sourcePackedGroundLight ? palette.sun*directScale :
                    palette.sun*style.sunIntensityScale*style.sunVisibility
                if sourcePackedGroundLight {
                    guard target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                          (-90...90).contains(solarAngles.x),directScale.isFinite,directScale>=0,
                          direct.x.isFinite,direct.y.isFinite,direct.z.isFinite
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                }
                var biome=BiomeUniform(sun:SIMD4(SIMD3<Float>(direct),0),
                    sky:SIMD4(SIMD3<Float>(palette.mid),0),horizon:SIMD4(SIMD3<Float>(palette.horizon),rolling != nil || terrainFineAtlases != nil ? 2:(terrainBaseAtlas == nil ? 0:1)),
                    flash:SIMD4(SIMD3<Float>(flash),Float(intensity)),
                    thermal:SIMD4(Float(thermal?.x ?? 0),Float(thermal?.y ?? 0),Float(hypot(style.windX,style.windZ)/45),thermal == nil ? 0:1))
                encoder.setFragmentBytes(&biome,length:MemoryLayout<BiomeUniform>.stride,index:13)
                packedGroundLightBound=sourcePackedGroundLight
                encoder.setFragmentTexture(rolling?[0].value ?? terrainBaseAtlas ?? terrainPlaceholder,index:18)
                encoder.setFragmentTexture(rolling?[1].value ?? terrainFineAtlases?.0 ?? terrainPlaceholder,index:19)
                encoder.setFragmentTexture(rolling?[2].value ?? terrainFineAtlases?.1 ?? terrainPlaceholder,index:20)
            }
            func encodeStrictBackdrop()->Bool {
                guard offlineRenderer == .strictHDR,scenery==nil,let backdrop=strictSkyBackdrop,
                      let frame=strictBackground,let palette,let surface,originalCloudField != nil,
                      surface.heights === samples,blend==nil,
                      let color=target.colorAttachments[0].texture,let depth=target.depthAttachment.texture,
                      color.pixelFormat == .rgba16Float,depth.pixelFormat == .depth32Float,
                      color.width==depth.width,color.height==depth.height,depth.device === color.device,
                      frame.weather.device === color.device,frame.detail.device === color.device,
                      frame.weather.mipmapLevelCount==1,frame.detail.mipmapLevelCount==1,
                      StrictOfflineSkyBackdrop.upward(frame.camera),
                      StrictOfflineSkyBackdrop.matches(frame.radiance,palette:palette,
                          sun:Daylight.direction(for:solarAngles),wind:renderWeatherWind,elapsed:elapsed)
                else {return false}
                if strictSkyPeak?.heightBuffer !== surface.heights {
                    guard let peak=surface.snapshot.mesh.heights.max(),peak.isFinite else {return false}
                    strictSkyPeak=(surface.heights,Double(peak))
                }
                let camera=NativeCloudCamera(eye:SIMD3<Double>(eye),right:SIMD3<Double>(right),
                    up:SIMD3<Double>(up),forward:SIMD3<Double>(forward),
                    lens:SIMD2(Double(uniform.lens.x),Double(uniform.lens.y)),near:surveyProjection.near)
                let coverage:StrictOfflineSkyBackdrop.Coverage?
                if visible.terrain,let input=surfaceInput,input.acceptsFramingWindow,
                   surfaceViewAnchor==input.anchor,strictRenderCloudChart==input.anchor,
                   terrainClipmap==nil,terrainCascade==nil,oldSurface==nil,
                   sceneryFineTerrain==nil,sceneryOuter==nil,!localOcean,uniform.surface.z==0,
                   surface.snapshot.mixedLevels==nil,surface.snapshot.buildings.isEmpty,
                   surface.color.pixelFormat == .rgba8Unorm_srgb,
                   surface.color.width==surface.snapshot.mesh.count,surface.color.height==surface.snapshot.mesh.count,
                   surface.color.device === color.device,surface.heights.device === color.device,
                   surface.heights.length==surface.snapshot.mesh.heights.count*MemoryLayout<Float>.stride {
                    coverage=StrictOfflineSkyBackdrop.Coverage(mesh:surface.snapshot.mesh,
                        rgbaCount:surface.snapshot.rgba.count,drawGrid:uniform.grid)
                } else {coverage=nil}
                guard let peak=strictSkyPeak?.maximum,
                      StrictOfflineSkyBackdrop.eligible(strict:true,hdr:true,paired:true,completeInputs:true,
                          transitioning:false,camera:frame.camera,scene:camera,sky:frame.radiance,
                          planetCeiling:SceneryCapture.maximumTerrainHeightMetres,pairCeiling:peak,coverage:coverage)
                else {return false}
                // The exact same source encoder validates all resources
                // before binding anything; a refused background keeps the base.
                do {
                    try backdrop.encode(encoder,camera:frame.camera,sky:frame.radiance,
                        weather:frame.weather,detail:frame.detail)
                    return true
                } catch {return false}
            }
            encoder.setDepthStencilState(skyDepth)
            if let sceneryDaylightSky,palette != nil || scenery != nil {
                guard palette != nil,target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                      let weatherTexture,let detailTexture,(liveSourceSky || framedDrawable != nil) else {
                    encoder.endEncoding()
                    throw CloudRenderGraph.Issue.layout
                }
                let cam=NativeCloudCamera(eye:SIMD3<Double>(eye),right:SIMD3<Double>(right),up:SIMD3<Double>(up),
                    forward:SIMD3<Double>(forward),lens:SIMD2(Double(uniform.lens.x),Double(uniform.lens.y)))
                let p=AircraftEnvironment.Radiance(weather:weather,enabled:layers.clouds,effects:layers.weatherEffects,
                    cockpit:false,coverage:rawCoverage,camera:cam.eye,elevation:solarAngles.x,azimuth:solarAngles.y,
                    elapsed:elapsed,wind:weatherTravel,styleOverride:adjustedStyle)
                do {
                    try sceneryDaylightSky.encode(encoder,camera:cam,sky:p.sky,weather:weatherTexture,detail:detailTexture)
                } catch {encoder.endEncoding();throw error}
                skyProof=FlightDaylightSkyMetal.Evidence(horizonDip:p.sky.dip,cirrusStrength:p.sky.cirrus,sunVisibility:p.sky.visibility)
            } else if !encodeStrictBackdrop() {
            encoder.setRenderPipelineState(sky)
            if palette==nil {encoder.setFragmentTexture(cloudTexture,index:0)}
            if palette==nil,let baseTexture,let weatherTexture,let samplingTexture,let detailTexture {
                encoder.setFragmentTexture(baseTexture,index:1)
                encoder.setFragmentTexture(weatherTexture,index:2)
                encoder.setFragmentTexture(samplingTexture,index:3)
                encoder.setFragmentTexture(detailTexture,index:4)
            }
            encoder.setFragmentBytes(&uniform,length:MemoryLayout<Uniforms>.stride,index:0)
            if let palette {
                var horizon=SIMD4(SIMD3<Float>(palette.horizon),1),zenith=SIMD4(SIMD3<Float>(palette.zenith),1)
                encoder.setFragmentBytes(&horizon,length:MemoryLayout<SIMD4<Float>>.stride,index:1)
                encoder.setFragmentBytes(&zenith,length:MemoryLayout<SIMD4<Float>>.stride,index:2)
            }
            encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
            }
            let drawCapWater=capWaterReady && palette != nil
            if visible.terrain || (palette != nil && alpineWetPass) || ((localOcean || drawCapWater) && layers.ocean) {
            if waterReflections,layers.ocean,cloudSurface != nil,let hdrReflectionPSO,palette != nil {
                encoder.setRenderPipelineState(hdrReflectionPSO)
            } else if harborView != nil,let hdrHarborPSO {encoder.setRenderPipelineState(hdrHarborPSO)}
            else if let dry=strictDryPair,let strictDryPSO,let palette,let surface,let anchor=surfaceViewAnchor,
                let latitude=anchor.coordinates(at:SIMD2(flight.position.x,flight.position.z))?.x,
                let tropical=OceanReef.admittedLandClimate(latitude:latitude),
                StrictOfflineDryMaterial.admitsDraw(strictHDR:offlineRenderer == .strictHDR,
                    actualHDR:target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                    visible:visible.terrain,blend:blend != nil,
                    sameResources:dry.heights === samples && dry.heights === surface.heights && dry.photo === surface.color,
                    sameGrid:dry.pair.matchesGrid(anchor:anchor,mesh:surface.snapshot.mesh)) {
                let sun=palette.sun*OceanReef.sunScale(elevation:oceanElevation,styleScale:style.sunIntensityScale)
                var drySky=BiomeUniform(sun:SIMD4(SIMD3<Float>(sun),0),sky:SIMD4(SIMD3<Float>(palette.mid),0),
                    horizon:SIMD4(SIMD3<Float>(palette.horizon),Float(tropical)),flash:.zero,thermal:.zero)
                var boundCloud:CloudNativeCaches.View?
                if let basis=strictDryShadowBasis,let shadow=cloudSurface,let proof=shadow.strictDry,
                   shadow.volumeKey==nil,
                   proof.matches(command:ObjectIdentifier(buffer),near:ObjectIdentifier(shadow.nearLight),
                                 far:ObjectIdentifier(shadow.farLight),basis:basis) {
                    boundCloud=shadow
                }
                let dryPhotograph=target.colorAttachments[0].texture.flatMap {
                    strictDryPhotograph?.matched(surface,samples:samples,device:$0.device)
                }
                let openingPhoto:MTLTexture?
                if strictDryOpeningPSOs != nil,tracksStrictDrawableHistory,openingFlyby==nil,let input=surfaceInput,
                   let device=target.colorAttachments[0].texture?.device {
                    openingPhoto=strictDryOpeningPhoto?.matched(surface:surface,stream:input.stream,anchor:anchor,
                        grid:uniform.grid,samples:samples,mask:dry.mask,device:device,reset:resetGeneration,
                        rebased:pairedRolling != nil || cloudOrigin != .zero,transitioning:blend != nil || oldSurface != nil)
                } else {openingPhoto=nil}
                func bindDry(_ baseline:MTLRenderPipelineState,photoOption:MTLRenderPipelineState?) {
                    if let openingPhoto,let photoOption,let options=strictDryOpeningPSOs {
                        let area:MTLRenderPipelineState?
                        if photoOption === strictDryPhotoPSO {area=options.base}
                        else if photoOption === strictDryPhotoAerialPSO {area=options.aerial}
                        else if photoOption === strictDryPhotoCloudPSO {area=options.cloud}
                        else if photoOption === strictDryPhotoCloudAerialPSO {area=options.cloudAerial}
                        else {area=nil}
                        if let area {
                            encoder.setRenderPipelineState(area)
                            encoder.setFragmentTexture(openingPhoto,index:StrictDryPhotoFootprint.textureSlot)
                            return
                        }
                    }
                    if let dryPhotograph,let photoOption {
                        encoder.setRenderPipelineState(photoOption)
                        encoder.setFragmentTexture(dryPhotograph,index:StrictDryPhotoFootprint.textureSlot)
                    } else {encoder.setRenderPipelineState(baseline)}
                }
                var cloudBound=false
                if let strictDryAerialPSO,let atmosphere=strictBackground,
                   atmosphere.camera.eye==SIMD3<Double>(eye),
                   StrictOfflineSkyBackdrop.matches(atmosphere.radiance,palette:palette,
                        sun:Daylight.direction(for:solarAngles),wind:renderWeatherWind,elapsed:elapsed),
                   StrictOfflineDryMaterial.admitsAerial(dry:true,hdr:true,globalAerial:sourceTerrainAerial,
                        eye:atmosphere.camera.eye,sky:atmosphere.radiance) {
                    if boundCloud != nil,let strictDryCloudAerialPSO {
                        bindDry(strictDryCloudAerialPSO,photoOption:strictDryPhotoCloudAerialPSO);cloudBound=true
                    } else {bindDry(strictDryAerialPSO,photoOption:strictDryPhotoAerialPSO)}
                    TerrainAerialMetal.bind(encoder,sky:atmosphere.radiance)
                } else if boundCloud != nil,let strictDryCloudPSO {
                    bindDry(strictDryCloudPSO,photoOption:strictDryPhotoCloudPSO);cloudBound=true
                } else {bindDry(strictDryPSO,photoOption:strictDryPhotoPSO)}
                if cloudBound,let basis=strictDryShadowBasis,let shadow=boundCloud {
                    var receiver=CloudReceiverUniform(eyeBase:SIMD4(Float(basis.eye.x),Float(basis.eye.z),Float(basis.base),0),
                        windTop:SIMD4(Float(basis.wind.x),Float(basis.wind.y),Float(basis.top),0),
                        solarActive:SIMD4(SIMD3<Float>(basis.sun),1),
                        nearPlacement:shadow.nearPlacement,farPlacement:shadow.farPlacement)
                    encoder.setFragmentBytes(&receiver,length:MemoryLayout<CloudReceiverUniform>.stride,index:11)
                    encoder.setFragmentTexture(shadow.nearLight,index:16)
                    encoder.setFragmentTexture(shadow.farLight,index:17)
                }
                encoder.setFragmentBytes(&drySky,length:MemoryLayout<BiomeUniform>.stride,index:StrictOfflineDryMaterial.paletteSlot)
                encoder.setFragmentBuffer(dry.heights,offset:0,index:StrictOfflineDryMaterial.heightSlot)
                encoder.setFragmentTexture(dry.mask,index:StrictOfflineDryMaterial.textureSlot)
            } else {encoder.setRenderPipelineState(land)}
            if let pairedPhoto {
                guard palette != nil,target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                      framedDrawable != nil,visible.terrain,let surface,surface.heights === samples,blend==nil else {
                    encoder.endEncoding()
                    throw CloudRenderGraph.Issue.layout
                }
                encoder.setFragmentTexture(pairedPhoto.texture,index:PairedPhotoRaster.textureSlot)
            }
            if let sceneryShore {
                guard palette != nil,target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                      framedDrawable != nil,visible.terrain,layers.ocean,framedWaterCoverage,
                      let surface,surface.heights === samples,blend==nil else {
                    encoder.endEncoding()
                    throw CloudRenderGraph.Issue.layout
                }
                encoder.setFragmentTexture(sceneryShore.texture,index:PairedShoreRaster.textureSlot)
            }
            if livePairedNormals || livePairedLand || livePairedWetTerrainSun {
                let actualHDR=palette != nil && target.colorAttachments[0].texture?.pixelFormat == .rgba16Float
                let paired=surface.map {$0.heights === samples}==true
                let aligned:Bool
                if let a=surface?.snapshot.mesh,let b=oldSurface?.snapshot.mesh {
                    aligned=a.count==b.count && a.spacing==b.spacing && a.origin==b.origin
                } else {aligned=false}
                switch LivePairedTerrainNormalMetal.admission(hdr:actualHDR,paired:paired,
                    visibleLand:visible.terrain || (livePairedWetTerrainSun && layers.ocean),
                    blending:blend != nil,previousAligned:aligned) {
                case .inactive:
                    // The HDR ocean-only draw still declares both resources.
                    // They are not sampled for a legacy retry or synthetic apron.
                    if actualHDR {
                        encoder.setFragmentBuffer(samples,offset:0,index:LivePairedTerrainNormalMetal.currentSlot)
                        encoder.setFragmentBuffer(samples,offset:0,index:LivePairedTerrainNormalMetal.previousSlot)
                    }
                case .refuse:encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                case .bind:
                    encoder.setFragmentBuffer(samples,offset:0,index:LivePairedTerrainNormalMetal.currentSlot)
                    encoder.setFragmentBuffer(blend == nil ? samples:(oldSurface?.heights ?? samples),
                                              offset:0,index:LivePairedTerrainNormalMetal.previousSlot)
                    admittedLiveNormals=visible.terrain && (livePairedNormals || livePairedLand)
                }
            }
            if livePhotoMips,palette != nil {
                guard target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                      let surface,surface.heights === samples,let texture=surface.photography,
                      let prior=blend == nil ? texture:oldSurface?.photography,
                      prior.width==texture.width,prior.height==texture.height,
                      prior.mipmapLevelCount==texture.mipmapLevelCount,
                      texture.mipmapLevelCount>1,
                      texture.pixelFormat == .rgba8Unorm_srgb,prior.pixelFormat == .rgba8Unorm_srgb
                else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                encoder.setFragmentTexture(texture,index:25)
                encoder.setFragmentTexture(prior,index:26)
            }
            if scenery?.normals==true {
                guard palette != nil,target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                      framedDrawable != nil,visible.terrain,let surface,surface.heights === samples,blend==nil else {
                    encoder.endEncoding()
                    throw CloudRenderGraph.Issue.layout
                }
                encoder.setFragmentBuffer(samples,offset:0,index:19)
            }
            if sourceOceanTerrainSun || scenery?.landLighting==true || scenery?.ridgeWaterReceiver==true {
                guard palette != nil,target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                      framedDrawable != nil,framedWaterCoverage,layers.ocean,visible.terrain,
                      let surface,surface.heights === samples,blend==nil else {
                    encoder.endEncoding()
                    throw CloudRenderGraph.Issue.layout
                }
                encoder.setFragmentBuffer(samples,offset:0,index:18)
            }
            if sourceTerrainAerial {
                let directMapzen=mapzenAerial && surface==nil && terrainStream != nil && blend==nil &&
                    mesh.map { $0.count*$0.count*MemoryLayout<Float>.stride==samples.length }==true
                // Elevation-only input cannot borrow an unrelated texture;
                // the exact held DEM buffer owns its finite depth instead.
                let hasPairedBuffer=surface.map {$0.heights === samples}==true || directMapzen
                let actualHDR=palette != nil && target.colorAttachments[0].texture?.pixelFormat == .rgba16Float
                if liveTerrainAerial,actualHDR,rollingCascade != nil {
                    // A prepared partial or stale tuple is never a valid HDR
                    // receiver. Use only the currently committed complete pair.
                    guard hasPairedBuffer,terrainCascade?.mid != nil,terrainCascade?.detail != nil,
                          terrainCascade?.rings.mid?.opacity==1,terrainCascade?.rings.detail?.opacity==1,blend==nil else {
                        encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                    }
                }
                if polarAerial,actualHDR {
                    guard hasPairedBuffer,polarCoverage != nil,terrainClipmap != nil,blend==nil,
                          terrainCascade?.mid != nil,terrainCascade?.detail != nil else {
                        encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                    }
                }
                if liveTerrainAerial,actualHDR,sourceAlpineLand {
                    guard let rings=terrainCascade?.rings,let alpineDense,let alpinePhoto,
                          AlpineDenseRelief.matchesAerial(relief:alpineDense,photo:alpinePhoto,rings:rings,basis:renderBasis)
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                }
                switch TerrainAerialMetal.admission(live:liveTerrainAerial,hdr:actualHDR,paired:hasPairedBuffer,
                    visibleLand:visible.terrain,blending:blend != nil) {
                case .inactive:break // Explicit live legacy fallback, shown in the HUD.
                case .refuse:encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                case .bind:
                    TerrainAerialMetal.bind(encoder,sky:sharedHarborAerial ?? cameraAerialSky())
                    admittedAerial=true
                }
            }
            if waterReflections || directedAncillary != nil ||
                ((livePairedWaterReflection || goldenReflection || polarWaterClouds || alpineWaterClouds) && palette != nil) {
                let pairAligned=surface.map {$0.heights === samples}==true
                let mappedVolumeKey=sourcePackedMappedCloudKey && directedAncillary != nil
                let paired=livePairedWaterReflection || goldenReflection || mappedVolumeKey || polarWaterClouds || alpineWaterClouds
                let admitted=layers.ocean && palette != nil && (!paired || pairAligned) &&
                    (!alpineWaterClouds || alpineReflection) ? cloudSurface:nil
                if alpineReflection {
                    guard blend==nil,alpineMap != nil || inferredAlpineReflection,pairAligned,
                          terrainCascade?.mid != nil,terrainCascade?.detail != nil,
                          target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                          let gpu=device,let admitted,admitted.volumeKey==alpineVolumeKey else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                    func aligned(_ t:MTLTexture,_ layout:CloudCascade.Layout)->Bool {
                        t.device === gpu && t.textureType == .type3D && t.pixelFormat == .rgba8Unorm &&
                            t.width==layout.side && t.height==layout.side && t.depth==layout.layers
                    }
                    guard aligned(admitted.nearField,.near),aligned(admitted.nearLight,.near),
                          aligned(admitted.farField,.far),aligned(admitted.farLight,.far)
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                }
                admittedLiveWaterReflection=livePairedWaterReflection && admitted != nil
                if polarWaterClouds {
                    guard proceduralPole == .arctic,pairAligned,blend==nil,polarCoverage != nil,
                          terrainCascade?.mid != nil,terrainCascade?.detail != nil,
                          target.colorAttachments[0].texture?.pixelFormat == .rgba16Float
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                    if let cache=admitted {
                        func matches(_ tex:MTLTexture,_ layout:CloudCascade.Layout)->Bool {
                            tex.textureType == .type3D && tex.pixelFormat == .rgba8Unorm &&
                            tex.width==layout.side && tex.height==layout.side && tex.depth==layout.layers
                        }
                        guard cache.volumeKey==nil,matches(cache.nearField,.near),matches(cache.nearLight,.near),
                              matches(cache.farField,.far),matches(cache.farLight,.far)
                        else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                        admittedPolarWaterClouds=true
                    }
                }
                if sourcePackedMappedCloudKey {
                    guard mappedVolumeKey,pairAligned,blend==nil,palette != nil,
                          target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                          admitted.map({ cache in cache.volumeKey==coveredVolumeKey &&
                              [cache.nearField,cache.farField,cache.nearLight,cache.farLight].allSatisfy {$0.textureType == .type3D} }) ?? true
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                    packedMappedReflectionActive=admitted != nil
                }
                // Source ocean cloud reflection shares the actual volume key.
                // Preserve the geometric solar direction and radiance in the
                // rest of the water shader (including direct sun/glint).
                let reflectedVolumeKey=(admittedLiveWaterReflection || mappedVolumeKey || (alpineLunarClouds && alpineReflection)) ? admitted?.volumeKey:nil
                func v(_ rgb:SIMD3<Double>)->SIMD4<Float> {SIMD4(SIMD3<Float>(rgb),0)}
                var reflected=WaterCloudUniform(camera:SIMD4(eye,admitted == nil ? 0:1),
                    layer:SIMD4(Float(style.cloudBase),Float(style.cloudTop),Float(style.densityMultiplier),Float(style.extinctionSigma)),
                    wind:SIMD4(Float(weatherTravel.x),Float(weatherTravel.y),0,0),
                    nearPlacement:admitted?.nearPlacement ?? .zero,farPlacement:admitted?.farPlacement ?? .zero,
                    tint:v((palette?.cloudBase ?? .zero)*0.55+(palette?.ground ?? .zero)*0.11),
                    lightColor:v(reflectedVolumeKey?.color ?? palette?.sun ?? .zero),
                    lightDir:v(reflectedVolumeKey?.direction ?? light))
                encoder.setFragmentBytes(&reflected,length:MemoryLayout<WaterCloudUniform>.stride,index:3)
                encoder.setFragmentTexture(admitted?.nearField ?? cloudTexture,index:7)
                encoder.setFragmentTexture(admitted?.farField ?? cloudTexture,index:8)
                encoder.setFragmentTexture(admitted?.nearLight ?? cloudTexture,index:9)
                encoder.setFragmentTexture(admitted?.farLight ?? cloudTexture,index:10)
                goldenReflectionBound=goldenReflection && admitted != nil
            }
            if readyHarbor != nil || directedAncillary != nil {
                var map=readyHarbor ?? HarborReflectionMetal.View(matrix:matrix_identity_float4x4,state:.zero)
                encoder.setFragmentBytes(&map,length:MemoryLayout<HarborReflectionMetal.View>.stride,index:4)
                encoder.setFragmentTexture(harborRenderer?.texture ?? terrainPlaceholder,index:11)
            }
            encoder.setDepthStencilState(depth)
            encoder.setVertexBytes(&uniform,length:MemoryLayout<Uniforms>.stride,index:0)
            encoder.setVertexBuffer(samples,offset:0,index:1)
            encoder.setVertexBuffer(oldSurface?.heights ?? samples,offset:0,index:2)
            if localOcean {
                // The base terrain does not read the arc list, but this
                // pipeline declares it even when no distant apron is drawn.
                var unused:UInt16=0
                encoder.setVertexBytes(&unused,length:MemoryLayout<UInt16>.stride,index:10)
            }
            if let cityShadow {
                encoder.setFragmentTexture(cityShadow.atlas,index:15)
                encoder.setFragmentBytes(&shadow,length:MemoryLayout<CityShadowMetal.Params>.stride,index:10)
            }
            if (visible.terrain || alpineWetPass),let surface,surface.heights === samples {
                encodedSurface=surface.snapshot
            }
            encoder.setFragmentTexture(surface?.color ?? terrainPlaceholder,index:5)
            encoder.setFragmentTexture(oldSurface?.color ?? surface?.color ?? terrainPlaceholder,index:6)
            if let capture=directedAncillary {
                var map=capture.placement
                if let packedClimate {map.geography.x=Float(packedClimate.latitude)}
                else if let coordinate=geoAnchor?.coordinates(at:SIMD2(flight.position.x,flight.position.z)) {
                    map.geography.x=Float(coordinate.x)
                }
                encoder.setFragmentBytes(&map,length:MemoryLayout<CaptureAncillaryMetal.Placement>.stride,index:14)
                encoder.setFragmentTexture(capture.surface,index:24)
            }
            if let nightFrame {
                var placement=nightFrame.view
                encoder.setFragmentBytes(&placement,length:MemoryLayout<NightEmissionMetal.View>.stride,index:9)
                encoder.setFragmentTexture(nightFrame.texture,index:14)
            }
            if let local=alpineNightLights {
                let t=local.alpha
                guard nightFrame==nil,let gpu=device,t.device === gpu,t.pixelFormat == .r8Unorm,
                      t.width==768,t.height==768,t.mipmapLevelCount==1,
                      target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,palette != nil,blend==nil
                else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                let gate=AlpineNightMetal.activeGroundAtlas(requested:alpineUnmappedNight,solar:Double(sun.y),
                    land:visible.terrain,shore:alpineWetPass && alpineNightWater,mapReady:alpineMap != nil)
                var placement=gate ? local.scene.transform(renderBasis):SIMD4<Float>.zero
                encoder.setFragmentBytes(&placement,length:MemoryLayout<SIMD4<Float>>.stride,index:9)
                encoder.setFragmentTexture(t,index:14)
            }
            if mapzenCapWater,palette != nil {
                // This HDR pipeline declares the slots on both charts.
                // The measured/narrow/Antarctic branch returns before reading.
                var farDEM=samples,midDEM=samples,nearDEM=samples
                if drawCapWater {
                    let bytes=MapzenCapWaterMetal.heightBytes
                    guard let surface,surface.heights === samples,blend==nil,
                          let mid=terrainCascade?.mid,let near=terrainCascade?.detail,
                          surface.heights.length==bytes,mid.heights.length==bytes,near.heights.length==bytes,
                          target.colorAttachments[0].texture?.pixelFormat == .rgba16Float
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                    farDEM=surface.heights;midDEM=mid.heights;nearDEM=near.heights
                }
                encoder.setFragmentBuffer(farDEM,offset:0,index:PolarWaterMetal.slot)
                encoder.setFragmentBuffer(midDEM,offset:0,index:PolarWaterMetal.slot+1)
                encoder.setFragmentBuffer(nearDEM,offset:0,index:PolarWaterMetal.slot+2)
            }
            // Use one verified near resource for vertex height and opted-in
            // dry slopes. An unsupported frame cannot silently mix sources.
            let packedFarTexture,packedDetailTexture:MTLTexture?
            if initialPolarPackedFar != nil {
                guard let polarPackedFar,let kind=proceduralPole,let coverage=polarCoverage,
                      let surface,surface.heights === samples,blend==nil,let gpu=device,
                      PolarBandReuse.matches(surface.snapshot,ring:coverage.rings.far),
                      polarPackedFar.matches(kind,coverage:coverage,gpu:gpu)
                else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                packedFarTexture=polarPackedFar.texture
                var phase=SIMD2<Float>(polarPackedShelfPhase)
                encoder.setVertexBytes(&phase,length:MemoryLayout<SIMD2<Float>>.stride,index:PolarPackedFarShader.phaseSlot)
                encoder.setFragmentBytes(&phase,length:MemoryLayout<SIMD2<Float>>.stride,index:PolarPackedFarShader.phaseSlot)
            } else {packedFarTexture=nil}
            if initialPolarPackedDetail != nil {
                guard let polarPackedDetail,let kind=proceduralPole,let coverage=polarCoverage,
                      let near=coverage.rings.detail,let actual=terrainCascade?.rings.detail,
                      let gpu=device,blend==nil,PolarBandReuse.matches(near.surface,ring:actual),
                      polarPackedDetail.matches(kind,coverage:coverage,gpu:gpu)
                else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                packedDetailTexture=polarPackedDetail.texture
            } else {packedDetailTexture=nil}
            if let terrainCascade {
                if polarNormals,palette != nil {
                    guard let surface,surface.heights === samples,blend==nil,
                          let textures=terrainCascade.sourceNormalTextures,textures.count==3,
                          textures.allSatisfy({$0.width==PolarSurface.side && $0.height==PolarSurface.side &&
                                                $0.pixelFormat == .rgba16Float})
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                    var middleNormal=textures[1]
                    if initialPolarPackedMid != nil {
                        guard let polarPackedMid,let kind=proceduralPole,let mid=terrainCascade.rings.mid,
                              let gpu=device,polarPackedMid.matches(kind:kind,mid:mid,gpu:gpu)
                        else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                        // Share the admitted vertex texture: G/B supply the
                        // source slopes and R supplies the optional sun probes.
                        middleNormal=polarPackedMid.texture
                    }
                    for (texture,slot) in zip([packedFarTexture ?? textures[0],middleNormal,packedDetailTexture ?? textures[2]],PolarMacroNormalMetal.slots) {
                        encoder.setFragmentTexture(texture,index:slot)
                    }
                }
                if polarArcticWater,palette != nil {
                    guard let surface,surface.heights === samples,let mid=terrainCascade.mid,let near=terrainCascade.detail,
                          blend==nil,target.colorAttachments[0].texture?.pixelFormat == .rgba16Float
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                    encoder.setFragmentBuffer(surface.heights,offset:0,index:PolarWaterMetal.slot)
                    encoder.setFragmentBuffer(mid.heights,offset:0,index:PolarWaterMetal.slot+1)
                    encoder.setFragmentBuffer(near.heights,offset:0,index:PolarWaterMetal.slot+2)
                }
                var placement=terrainCascade.placement
                encoder.setVertexBuffer(terrainCascade.mid?.heights ?? samples,offset:0,index:3)
                encoder.setVertexBuffer(terrainCascade.detail?.heights ?? samples,offset:0,index:4)
                encoder.setVertexBytes(&placement,length:MemoryLayout<TerrainCascadeMetal.Placement>.stride,index:5)
                encoder.setFragmentBytes(&placement,length:MemoryLayout<TerrainCascadeMetal.Placement>.stride,index:5)
                if terrainHorizonShadows {
                    encoder.setFragmentBuffer(terrainCascade.mid?.heights ?? samples,offset:0,index:12)
                }
                encoder.setFragmentTexture(terrainCascade.mid?.color ?? terrainPlaceholder,index:12)
                encoder.setFragmentTexture(terrainCascade.detail?.color ?? terrainPlaceholder,index:13)
            } else if mapzenWidePolar {
                // The measured chart has one real band. Bind inert optional
                // inputs, not a second layer or fabricated data.
                var placement=TerrainCascadeMetal.Placement(mid:.zero,detail:.zero)
                encoder.setVertexBuffer(samples,offset:0,index:3)
                encoder.setVertexBuffer(samples,offset:0,index:4)
                encoder.setVertexBytes(&placement,length:MemoryLayout<TerrainCascadeMetal.Placement>.stride,index:5)
                encoder.setFragmentBytes(&placement,length:MemoryLayout<TerrainCascadeMetal.Placement>.stride,index:5)
                encoder.setFragmentTexture(terrainPlaceholder,index:12)
                encoder.setFragmentTexture(terrainPlaceholder,index:13)
            }
            if tierPhotoMips,palette != nil,visible.terrain {
                guard target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,blend==nil,
                      let surface,surface.heights===samples,let terrainCascade,
                      let far=surface.photography,let mid=terrainCascade.mid?.photography,let detail=terrainCascade.detail?.photography,
                      [far,mid,detail].allSatisfy({$0.mipmapLevelCount>1 && $0.pixelFormat == .rgba8Unorm_srgb})
                else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                for (texture,slot) in zip([far,mid,detail],TerrainImageTapsMetal.fixedMipSlots) {
                    encoder.setFragmentTexture(texture,index:slot)
                }
                admittedFixedPhotoMips=true
            }
            if sourceTierMacroNormals,palette != nil,visible.terrain {
                guard target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,blend==nil,
                      let surface,surface.heights===samples,let terrainCascade,
                      let normals=terrainCascade.sourceNormalTextures,normals.count==3,
                      let mid=terrainCascade.mid,let detail=terrainCascade.detail else {
                    encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                }
                let sizes=[surface.snapshot.mesh.count,mid.snapshot.mesh.count,detail.snapshot.mesh.count]
                guard zip(normals,sizes).allSatisfy({t,n in t.width==n && t.height==n && t.pixelFormat == .rgba16Float}) else {
                    encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                }
                for (texture,slot) in zip(normals,TerrainPackedDEMMetal.fixedNormalSlots) {
                    encoder.setFragmentTexture(texture,index:slot)
                }
            }
            if initialAlpinePhoto != nil {
                let layout=[(TerrainBaseAtlas.side,TerrainBaseAtlas.levels),
                            (TerrainFineAtlas.side,TerrainFineAtlas.levels),(TerrainFineAtlas.side,TerrainFineAtlas.levels)]
                guard palette != nil,target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,blend==nil,
                      encodedSurface != nil,let alpinePhoto,let terrainCascade,let gpu=device,
                      AlpineDenseRelief.matchesView(alpinePhoto,rings:terrainCascade.rings,basis:renderBasis),
                      zip(alpinePhoto.values,layout).allSatisfy({ input,shape in
                          let t=input.value
                          return input.dem==nil && t.device === gpu && t.textureType == .type2D &&
                              t.pixelFormat == .rgba8Unorm_srgb && t.width==shape.0 && t.height==shape.0 && t.mipmapLevelCount==shape.1
                      })
                else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                for (band,slot) in zip(alpinePhoto.values,AlpinePhotoShader.slots) {
                    encoder.setFragmentTexture(band.value,index:slot)
                }
            }
            var terrainUniform=uniform
            if palette==nil {terrainUniform.localOceanChart.w=0}
            if mapzenCapWater {terrainUniform.localOceanChart.w=drawCapWater ? 1:0}
            encoder.setFragmentBytes(&terrainUniform,length:MemoryLayout<Uniforms>.stride,index:0)
            if let terrainClipmap {
                if initialPolarPackedMid != nil {
                    guard let polarPackedMid,let kind=proceduralPole,let mid=terrainCascade?.rings.mid,
                          let gpu=device,blend==nil,polarPackedMid.matches(kind:kind,mid:mid,gpu:gpu)
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                    encoder.setVertexTexture(polarPackedMid.texture,index:PolarPackedMidShader.slot)
                }
                if let packedFarTexture {
                    encoder.setVertexTexture(packedFarTexture,index:PolarPackedFarShader.slot)
                }
                if let packedDetailTexture {
                    encoder.setVertexTexture(packedDetailTexture,index:PolarPackedDetailShader.slot)
                }
                if initialAlpineDense != nil {
                    let sizes=TerrainPackedDEM.sizes
                    guard palette != nil,target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                          encodedSurface != nil,blend==nil,let alpineDense,let terrainCascade,let gpu=device,
                          AlpineDenseRelief.matchesView(alpineDense,rings:terrainCascade.rings,basis:renderBasis),
                          zip(alpineDense.values,sizes).allSatisfy({ item,n in
                              let t=item.value
                              return t.device === gpu && t.textureType == .type2D &&
                                  t.pixelFormat == (sourceAlpineLand ? .rgba16Float:.r16Float) &&
                                  t.width==n && t.height==n && t.mipmapLevelCount==1
                          })
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                    for (i,band) in alpineDense.values.enumerated() {encoder.setVertexTexture(band.value,index:21+i)}
                    if sourceAlpineLand {
                        guard let palette,cloudSurfaceShadows,cloudSurface != nil || !visible.clouds,
                              initialAlpinePhoto != nil
                        else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                        let direct=palette.sun*OceanReef.sunScale(elevation:solarAngles.x,styleScale:style.sunIntensityScale)
                        let flash=lightningCell?.center ?? .zero
                        let intensity=stormVisual && electrical && !reducedFlashes ? thunder.state.intensity:0
                        guard direct.x.isFinite,direct.y.isFinite,direct.z.isFinite else {
                            encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                        }
                        var stock=BiomeUniform(sun:SIMD4(SIMD3<Float>(direct),0),sky:SIMD4(SIMD3<Float>(palette.mid),0),
                            horizon:SIMD4(SIMD3<Float>(palette.horizon),0),
                            flash:SIMD4(SIMD3<Float>(flash),Float(intensity)),thermal:.zero)
                        encoder.setFragmentBytes(&stock,length:MemoryLayout<BiomeUniform>.stride,index:13)
                        for (i,band) in alpineDense.values.enumerated() {encoder.setFragmentTexture(band.value,index:21+i)}
                        if let mapped=alpineMappedSurface {
                            guard directedAncillary==nil,mapped.texture.device === gpu,
                                  mapped.texture.pixelFormat == .rgba8Unorm,mapped.texture.textureType == .type2DArray,
                                  mapped.texture.width==1024,mapped.texture.height==1024,mapped.texture.mipmapLevelCount==11,
                                  mapped.texture.arrayLength==mapped.shelf.files.count
                            else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                            var layout=AlpineMappedSurfaceTexture.Uniform(alpineMap)
                            encoder.setFragmentTexture(mapped.texture,index:24)
                            encoder.setFragmentBytes(&layout,length:MemoryLayout<AlpineMappedSurfaceTexture.Uniform>.stride,index:14)
                        }
                    }
                }
                if (skirtDem != nil || rollingPackedDEM), palette != nil {
                    var terrainPose=uniform
                    terrainPose.cloudOrigin.w=1
                    encoder.setVertexBytes(&terrainPose,length:MemoryLayout<Uniforms>.stride,index:0)
                }
                let length=max(0.68,hypot(forward.x,forward.z))
                let planar=SIMD2(forward.x,forward.z)/length
                let shifted=SIMD2(eye.x,eye.z)+planar*Float(TerrainClipmap.forwardBias)
                var focus=SIMD4<Float>(shifted.x,shifted.y,0,0)
                encoder.setVertexBuffer(terrainClipmap.grid,offset:0,index:6)
                encoder.setVertexBuffer(terrainClipmap.meta,offset:0,index:7)
                encoder.setVertexBytes(&focus,length:MemoryLayout<SIMD4<Float>>.stride,index:8)
                if let skirtDem {encoder.setVertexBuffer(skirtDem,offset:0,index:9)}
                var boundPackedGeometricBump=false
                if rollingPackedDEM,let values=rollingAtlas?.values {
                    if sourcePackedSpectralWater {
                        let colors=[(TerrainBaseAtlas.side,TerrainBaseAtlas.levels),
                                    (TerrainFineAtlas.side,TerrainFineAtlas.levels),
                                    (TerrainFineAtlas.side,TerrainFineAtlas.levels)]
                        guard directedAncillary != nil,zip(values,colors).allSatisfy({ item,size in
                            item.value.pixelFormat == .rgba8Unorm_srgb && item.value.width==size.0 &&
                                item.value.height==size.0 && item.value.mipmapLevelCount==size.1
                        }) else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                    }
                    if sourcePackedGeometricBump || packedThermalTarget != nil || sourcePackedSpectralWater {
                        let sizes=TerrainPackedDEM.sizes
                        guard palette != nil,target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                              encodedSurface != nil,blend==nil,values.count==sizes.count,
                              zip(values,sizes).allSatisfy({ item,n in
                                  guard let dem=item.dem else {return false}
                                  return dem.textureType == .type2D && dem.pixelFormat == .rgba16Float &&
                                      dem.width==n && dem.height==n
                              })
                        else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                        boundPackedGeometricBump=true
                    }
                    if sourcePackedTerrainSun {
                        guard palette != nil,target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                              encodedSurface != nil,blend==nil,values.count==3,let mid=values[1].dem,
                              mid.pixelFormat == .rgba16Float,mid.width==TerrainPackedDEM.sizes[1],mid.height==TerrainPackedDEM.sizes[1]
                        else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                    }
                    for index in values.indices {
                        encoder.setVertexTexture(values[index].dem,index:21+index)
                        if palette != nil {encoder.setFragmentTexture(values[index].dem,index:21+index)}
                    }
                    if sourcePackedTerrainSun {packedTerrainSunBound=true}
                    if sourcePackedLandClimate {
                        guard let packedClimate,palette != nil,target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                              encodedSurface != nil,blend==nil,terrainBiome,values.count==3,
                              terrainUniform.waterHorizon.w==Float(packedClimate.weight)
                        else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                        packedLandClimateBound=true
                    }
                }
                encoder.drawIndexedPrimitives(type:.triangle,indexCount:terrainClipmap.count,indexType:.uint32,
                    indexBuffer:terrainClipmap.indices,indexBufferOffset:0)
                packedGeometricBumpBound=sourcePackedGeometricBump && boundPackedGeometricBump
                packedThermalBound=packedThermalTarget != nil && boundPackedGeometricBump
                packedSpectralBound=sourcePackedSpectralWater && boundPackedGeometricBump
            } else if let sceneryFineTerrain {
                guard let sceneryFineTerrainPSO,palette != nil,encodedSurface != nil,
                      target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                      framedDrawable != nil,blend==nil,localOcean,layers.ocean,visible.terrain else {
                    encoder.endEncoding()
                    throw CloudRenderGraph.Issue.layout
                }
                sceneryFineTerrain.encode(encoder,pipeline:sceneryFineTerrainPSO)
                fineTerrainProof=sceneryFineTerrain.evidence
            } else {
                encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:(mesh.map { ($0.count-1)*($0.count-1) } ?? (160*160))*6)
            }
            if let sceneryOuter {
                guard palette != nil,let sceneryOuterPSO,encodedSurface != nil,framedDrawable != nil,
                      blend==nil,layers.ocean,visible.terrain else {
                    encoder.endEncoding()
                    throw CloudRenderGraph.Issue.layout
                }
                let fineSeam:MTLTexture?
                if scenery?.outerSeam==true {
                    guard let surface,surface.heights === samples,
                          surface.color.width==257,surface.color.height==257,
                          surface.color.pixelFormat == .rgba8Unorm_srgb else {
                        encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                    }
                    fineSeam=surface.color
                } else {fineSeam=nil}
                sceneryOuter.encode(encoder,sceneryOuterPSO,fineSeam:fineSeam)
                if fineSeam != nil {outerSeamProof = .init()}
                outerProof=sceneryOuter.evidence;outerPhotoProof=sceneryOuter.photoEvidence
            }
            if encodedSurface != nil {
                if scenery?.pairedWaterOptics==true {
                    guard let scene=scenery,scene.daylightSky,
                          scene.shot.id=="inlet-shore" || (scene.heldSurface && ["ridge-light","golden-sky"].contains(scene.shot.id)),
                          palette != nil,framedDrawable != nil,blend==nil,visible.terrain,
                          target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                          localOcean,layers.ocean,framedWaterCoverage,uniform.surface.w>0,
                          let surface,surface.heights === samples,
                          surface.color.width==257,surface.color.height==257,
                          surface.color.pixelFormat == .rgba8Unorm_srgb else {
                        encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                    }
                    if scenery?.inletTransition != nil {
                        guard scenery?.landLighting==true,sourceTerrainAerial,sceneryShore==nil,
                              pairedPhoto==nil,sceneryFineTerrain==nil,sceneryOuter==nil else {
                            encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                        }
                    }
                    if let factor=scene.goldenLight {
                        // CloudScenePipeline only passes this View after the
                        // current near/far caches are ready in this command.
                        func validCache(_ texture:MTLTexture,_ layout:CloudCascade.Layout)->Bool {
                            texture.textureType == .type3D && texture.pixelFormat == .rgba8Unorm &&
                                texture.width==layout.side && texture.height==layout.side && texture.depth==layout.layers
                        }
                        guard let cache=cloudSurface,sun.y>0,scene.heldSurface,
                              goldenSunBound==factor.directSun,goldenReflectionBound==factor.reflectedClouds,
                              validCache(cache.nearField,.near),validCache(cache.nearLight,.near),
                              validCache(cache.farField,.far),validCache(cache.farLight,.far) else {
                            encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                        }
                        goldenProof=factor.evidence
                    }
                    waterOpticsProof=scene.waterEvidence
                }
                photoRasterProof=pairedPhoto?.evidence
                if let s=scenery,s.ridgeWaterReceiver {
                    guard s.shot.id=="ridge-light",weather == .skyClear,s.daylightSky,
                          target.colorAttachments[0].texture?.pixelFormat == .rgba16Float,
                          framedDrawable != nil,framedWaterCoverage,uniform.surface.w>0,
                          let surface,surface.heights === samples,surface.color.width==257,
                          surface.color.height==257,surface.color.pixelFormat == .rgba8Unorm_srgb,
                          fineTerrainProof != nil,photoRasterProof != nil,blend==nil,
                          !s.haze,!s.landLighting,!s.pairedWaterOptics else {
                        encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                    }
                    ridgeWaterProof=s.ridgeWaterEvidence
                }
                shoreRasterProof=sceneryShore?.evidence
                if shoreRasterProof != nil,scenery?.shoreSurvey==true {shoreSurveyProof = .init()}
                if let scenery,scenery.landLighting {
                    guard scenery.ridgePhotoLand==nil || (fineTerrainProof != nil && photoRasterProof != nil) else {
                        encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                    }
                    landLightProof=PairedLandLightingMetal.Evidence(continuous:scenery.inletTransition?.continuous==true,
                                                                ridgePhotoUsesAuthoredTint:scenery.ridgePhotoLand.map {$0 == .original})
                }
                if scenery?.normals==true {
                    normalProof=PairedTerrainNormalMetal.Evidence(sampleGrid:257,heightSHA256:FramedMotion.heightDigest)
                }
            }
            if admittedAerial,let encodedSurface {
                aerialProof=FlightCapture.TerrainAerial(sampleGrid:encodedSurface.mesh.count)
            }
            if sourceOceanTerrainSun,let encodedSurface {
                wetSunProof=FlightCapture.WetTerrainSun(sampleGrid:encodedSurface.mesh.count)
            }
            if distantOcean,layers.ocean,let surface {
                let cells=surface.snapshot.mesh.count-1
                let arcs:[UInt16]
                if surface.admitsOcean,blend==nil || oldSurface?.admitsOcean==true {
                    arcs=(0..<(cells*4)).map(UInt16.init)
                } else if uniform.surface.w>0,blend==nil {
                    // Classified continuation is strictly outside the
                    // supplied mesh and non-authoritative for physics.
                    arcs=surface.classifiedOceanSegments
                } else {arcs=[]}
                if !arcs.isEmpty {
                    var apron=uniform;apron.surface.z=Float(arcs.count)
                    encoder.setVertexBytes(&apron,length:MemoryLayout<Uniforms>.stride,index:0)
                    encoder.setFragmentBytes(&apron,length:MemoryLayout<Uniforms>.stride,index:0)
                    arcs.withUnsafeBytes {
                        encoder.setVertexBytes($0.baseAddress!,length:$0.count,index:10)
                    }
                    encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:arcs.count*OceanHorizon.rings*6)
                    encodedOceanSegments=arcs.count
                    encoder.setVertexBytes(&uniform,length:MemoryLayout<Uniforms>.stride,index:0)
                    encoder.setFragmentBytes(&uniform,length:MemoryLayout<Uniforms>.stride,index:0)
                }
            }
            }
            if visible.terrain,liveCityDraw?.isEmpty != true,(!localOcean || cityReflections),blend==nil,let surface,let vertices=directedAncillary?.buildings ?? surface.buildingVertices,
               let building=vectorBuildingPipelines {
                let hdrTarget=target.colorAttachments[0].texture?.pixelFormat == .rgba16Float
                if hdrTarget,liveCityAerial || sourcePackedCityAerial != nil {
                    // The paired terrain pass bound this exact view's aerial
                    // state. Never encode a city shader with missing uniforms.
                    guard admittedAerial,surface.heights === samples,
                          sourcePackedCityAerial==nil || (directedAncillary?.buildings === vertices)
                    else {
                        encoder.endEncoding();throw CloudRenderGraph.Issue.layout
                    }
                    if liveCityAerial {admittedCityAerial=true}
                }
                if sourcePackedCityIrradiance != nil {
                    guard hdrTarget,packedGroundLightBound,surface.heights === samples,
                          directedAncillary?.buildings === vertices
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                }
                if sourcePackedCityRoof != nil {
                    guard hdrTarget,palette != nil,surface.heights === samples,directedAncillary?.buildings === vertices,
                          let cascade=terrainCascade,let atlas=rollingAtlas,
                          let footprint=showcase?.cutTerrain[stagedShowcaseCut]?.plan.profile.window,
                          atlas.matches(cascade.rings,captureSpan:footprint),
                          cascade.rings.mid?.opacity==1,cascade.rings.detail?.opacity==1,atlas.values.count==3,
                          atlas.values.dropFirst().allSatisfy({$0.value.mipmapLevelCount==TerrainFineAtlas.levels &&
                              $0.value.width==TerrainFineAtlas.side && $0.value.height==TerrainFineAtlas.side &&
                              $0.value.pixelFormat == .rgba8Unorm_srgb})
                    else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                }
                if hdrTarget,let palette,let facade=building.facade,let photoFacadeStage,
                   directedAncillary==nil,let image=photoFacadeStage.resolved(for:surface.color,on:queue) {
                    let scale=OceanReef.sunScale(elevation:oceanElevation,styleScale:style.sunIntensityScale)
                    let flash=stormVisual && electrical && !reducedFlashes ? thunder.state.intensity:0
                    var lighting=CityFacadeReflectionMetal.Lighting(mesh:surface.snapshot.mesh,palette:palette,sunScale:scale,flash:flash)
                    encoder.setRenderPipelineState(facade)
                    encoder.setFragmentBytes(&lighting,length:MemoryLayout<CityFacadeReflectionMetal.Lighting>.stride,index:12)
                    encoder.setFragmentTexture(image,index:23)
                } else {encoder.setRenderPipelineState(hdrTarget ? building.hdr:building.standard)}
                encoder.setDepthStencilState(depth)
                encoder.setVertexBytes(&uniform,length:MemoryLayout<Uniforms>.stride,index:0)
                encoder.setFragmentBytes(&uniform,length:MemoryLayout<Uniforms>.stride,index:0)
                encoder.setVertexBuffer(vertices,offset:0,index:1)
                let curve=sourcePackedCityCurvature != nil
                if curve {
                    guard hdrTarget,surface.heights === samples,directedAncillary?.buildings === vertices,
                          eye.x.isFinite,eye.z.isFinite else {encoder.endEncoding();throw CloudRenderGraph.Issue.layout}
                }
                var flags=SIMD4<Float>(localOcean && cityReflections ? 1:0,curve ? 1:0,directedAncillary?.restY==true ? 1:0,0)
                encoder.setVertexBytes(&flags,length:MemoryLayout<SIMD4<Float>>.stride,index:2)
                let vertexCount=directedAncillary?.count ?? liveCityDraw?.count ?? surface.snapshot.buildings.count
                encoder.drawPrimitives(type:.triangle,vertexStart:liveCityDraw?.lowerBound ?? 0,vertexCount:vertexCount)
                if sourcePackedCityAerial != nil,hdrTarget {packedCityAerialVertices=vertexCount}
                if sourcePackedCityIrradiance != nil,hdrTarget {packedCityLitVertices=vertexCount}
                if sourcePackedCityRoof != nil,hdrTarget {packedCityRoofVertices=vertexCount}
                if sourcePackedCityStreet != nil,hdrTarget {packedCityStreetVertices=vertexCount}
                if curve {packedCityCurvedVertices=vertexCount}
            }
            if scenery==nil,visible.aircraft,(!cockpit || materialOptics), let aircraftBuffer, let aircraftPipeline=modelPipeline {
                encoder.setRenderPipelineState(aircraftPipeline)
                if let airbusSelfShadow {
                    encoder.setFragmentBytes(&aircraftShadow,length:MemoryLayout<AirbusSelfShadowMetal.Inputs>.stride,index:3)
                    encoder.setFragmentTexture(airbusSelfShadow.map,index:7)
                }
                if let aircraftEnvironment {
                    encoder.setFragmentTexture(committedAircraftCube ?? aircraftEnvironment.fallback,index:5)
                    encoder.setFragmentTexture(aircraftEnvironment.dfg,index:6)
                }
                encoder.setDepthStencilState(depth)
                encoder.setVertexBuffer(aircraftBuffer,offset:0,index:1)
                encoder.setVertexBytes(&model,length:MemoryLayout<AircraftPose>.stride,index:2)
                let encoderTargetIsHDR=target.colorAttachments[0].texture?.pixelFormat == .rgba16Float
                let cirrusRoot=materialOptics && profile == .light && visiblePaintModel != nil
                // The source Cirrus uses one actual aircraft root in and out of cockpit.
                // Never substitute the preview shell for an absent licensed interior.
                let originalAirbus=materialOptics && profile == .heavy && aircraftDraws.contains {$0.airbusGroup==1} &&
                    aircraftDraws.contains {$0.airbusGroup==2}
                func relativeLamp(_ local:SIMD4<Float>)->SIMD4<Float> {
                    let relative=(body-eye)+rolledRight*local.x+rolledUp*local.y-f*local.z
                    return SIMD4(relative,local.w)
                }
                let cool=originalAirbus && cockpit ? relativeLamp(AirframeOptics.airbusLampPositions.cool):.zero
                let warm=originalAirbus && cockpit ? relativeLamp(AirframeOptics.airbusLampPositions.warm):.zero
                let indexed=Array(aircraftDraws.enumerated()).filter {
                    if originalAirbus {
                        let surface=$0.element
                        guard AirframeOptics.airbusDraw(group:surface.airbusGroup,inside:cockpit) else {return false}
                        return (!surface.optics.airbusReadout || readoutTexture != nil) &&
                            (!surface.optics.airbusPanes || panesTexture != nil)
                    }
                    if $0.element.airbusBlend {return false}
                    return ((!cockpit || cirrusRoot) && !(profile == .heavy && ($0.element.optics.airbusReadout || $0.element.optics.airbusPanes))) || $0.element.optics.prop != .none || $0.element.optics.canopy || ($0.element.optics.pfd && displays.pfd != nil) || ($0.element.optics.mfd && displays.mfd != nil) || ($0.element.optics.airbusReadout && readoutTexture != nil) || ($0.element.optics.airbusPanes && panesTexture != nil) }
                let opaque=indexed.filter {!$0.element.decal && $0.element.optics.prop == .none && !$0.element.optics.canopy && !(originalAirbus && $0.element.airbusBlend)}
                let decals=indexed.filter {$0.element.decal}
                let props=indexed.filter { !$0.element.decal && ($0.element.optics.prop != .none || $0.element.optics.canopy || (originalAirbus && $0.element.airbusBlend)) }
                func propDepth(_ entry:(offset:Int,element:AirframePaintMetal.Draw))->Float {
                    let center=entry.element.center
                    let transformed=animated?[entry.offset].point(SIMD3<Double>(center)) ?? SIMD3<Double>(center)
                    let q=SIMD3<Float>(transformed)
                    func v(_ value:SIMD4<Float>)->SIMD3<Float>{SIMD3(value.x,value.y,value.z)}
                    let world=body+v(model.right)*q.x+v(model.up)*q.y-v(model.forward)*q.z
                    return simd_dot(world-eye,forward)
                }
                let ordered=opaque+decals+props.sorted { a,b in
                    let da=propDepth(a),db=propDepth(b)
                    return CirrusDrawOrder.before(layer:cirrusRoot ? a.element.cirrusLayer:0,depth:da,index:a.offset,
                        otherLayer:cirrusRoot ? b.element.cirrusLayer:0,otherDepth:db,otherIndex:b.offset)
                }
                for (index,surface) in ordered {
                    let prop=surface.optics.prop
                    if prop == .blur && surface.options.x<0.5 {continue}
                    let canopy=AirframeOptics.canopyLook(inside:cockpit,wetness:style.rainWetness)
                    let alpha=surface.optics.canopy ? Float(canopy.opacity) : (materialEffects.map {surface.optics.opacity($0)} ?? 1)
                    if alpha<=0.001 {continue}
                    let airbusBlend=originalAirbus && surface.airbusBlend
                    if surface.decal || prop != .none || surface.optics.canopy || airbusBlend {
                        let pass=encoderTargetIsHDR ? hdrDecalPipeline : decalPipeline
                        guard let pass,let decalDepth else {throw AirframeMesh.Issue.geometry}
                        encoder.setRenderPipelineState(pass)
                        encoder.setDepthStencilState(decalDepth)
                        // Keep the existing signed decal offset, never apply it to prop surfaces.
                        encoder.setDepthBias(surface.decal ? 2 : 0,slopeScale:surface.decal ? 2 : 0,clamp:0)
                        encoder.setFrontFacing(.counterClockwise)
                        encoder.setCullMode(surface.decal ? .back : .none)
                    }
                    var node=NodePose(animated?[index])
                    encoder.setVertexBytes(&node,length:MemoryLayout<NodePose>.stride,index:3)
                    var paint=surface.options
                    if airbusBlend {paint.y = -2}
                    encoder.setFragmentTexture(surface.texture,index:0)
                    encoder.setFragmentSamplerState(surface.sampler,index:0)
                    encoder.setFragmentBytes(&paint,length:MemoryLayout<SIMD2<Float>>.stride,index:1)
                    let display=surface.optics.pfd ? displays.pfd : surface.optics.mfd ? displays.mfd : surface.optics.airbusReadout ? readoutTexture : surface.optics.airbusPanes ? panesTexture : nil
                    let panelLight=CirrusAvionics.light(sun:oceanElevation,wetness:style.rainWetness)
                    let defaultGlow=display != nil ? Float(surface.optics.airbusReadout ? AirbusReadout.gain(sun:oceanElevation) : surface.optics.airbusPanes ? AirbusPanes.gain(sun:oceanElevation) : panelLight.display) : surface.optics.backlight ? Float(panelLight.backlight) :
                        (materialEffects.map {surface.optics.intensity($0)} ?? surface.optics.baseIntensity)
                    let special=originalAirbus ? surface.airbusSpecial:AirframeOptics.AirbusSpecial.none
                    let glow=special.glow(sun:oceanElevation,inside:cockpit,base:defaultGlow,elapsed:elapsed,allowFlashes:!reducedFlashes)
                    let data=surface.data
                    let maps=data?.inputs
                    let stage=originalAirbus && surface.airbusGroup==1 && !surface.decal && prop == .none ? exteriorLighting:nil
                    let wetRough=originalAirbus && !cockpit ? special.wetRoughness(style.rainWetness):nil
                    let circuit=materialOptics && !surface.decal && prop == .none && (maps != nil || stage != nil || wetRough != nil)
                    var pbr=maps?.factors(cirrus:cirrusRoot,wet:Float(style.rainWetness)) ?? .zero
                    if stage != nil && maps==nil {
                        pbr.z=surface.airbusRoughness
                        pbr.w=surface.airbusMetalness
                    }
                    if let wetRough {
                        pbr.z=wetRough
                        if maps==nil {pbr.w=surface.airbusMetalness}
                    }
                    let glass=cirrusRoot && surface.optics.canopy
                    let carbon=cirrusRoot && surface.cockpit?.role == .carbon
                    let cabinRole:Float
                    switch cirrusRoot ? surface.cockpit?.role : nil {
                    case .hull?: cabinRole=1
                    case .interior?: cabinRole=2
                    case .trim?: cabinRole=3
                    case .metal?: cabinRole=4
                    default: cabinRole=0
                    }
                    let deckCoating=originalAirbus && cockpit ? surface.airbusCoating:0
                    let deckLamp=originalAirbus && cockpit && !surface.decal
                    let pointLights=deckLamp ? AirframeOptics.airbusCabin(sun:oceanElevation):
                        SIMD2(Float(panelLight.panelBounce),Float(panelLight.mapLight))
                    let scalarCoat=deckLamp ? surface.airbusClearcoat:nil
                    let exteriorCoat=stage != nil ? surface.airbusClearcoat:nil
                    func rgb(_ value:SIMD3<Double>)->SIMD4<Float> {SIMD4(SIMD3<Float>(value),0)}
                    let modelEnv:Float=originalAirbus && deckCoating==0 ? (cockpit ? 0.24:0.86):1
                    let admitted=committedAircraftCube != nil && (circuit || glass || carbon || cabinRole>0 || deckCoating>0)
                    let coatIBL=committedAircraftCube != nil && scalarCoat != nil
                    let acrylicF0=Float(pow((1.49-1)/(1.49+1),2))
                    let materialEnvironment=(glass ? Float(canopy.environment):modelEnv)*(stage.map {Float($0.environment)} ?? environmentStrength)
                    let coatAmount=exteriorCoat?.x ?? (cirrusRoot && circuit && maps?.cirrusFuselage==true ? Float(0.8):0)
                    let coatRoughness=exteriorCoat?.y ?? Float(AircraftIBL.cirrusCoatRoughness(wet:style.rainWetness))
                    var layout=OpticalMaterial(emission:SIMD4(special.emission ?? surface.optics.emission,glow),
                        controls:SIMD4(alpha,Float(surface.optics.prop.rawValue),surface.optics.emissionMap == nil ? 0 : 1,display != nil ? ((surface.optics.airbusReadout || surface.optics.airbusPanes) ? 3 : 2) : surface.optics.canopy ? 1 : 0),
                        cabin:SIMD4(pointLights.x,pointLights.y,
                                    deckLamp ? 2:cirrusRoot && !surface.decal && prop == .none ? 1:0,Float(deckCoating)),
                        pbr:pbr,
                        slots:SIMD4(maps?.normal == nil ? 0:1,maps?.arm == nil ? 0:1,maps?.ao == nil ? 0:1,stage != nil ? 2:circuit ? 1:0),
                        env:SIMD4(admitted || coatIBL ? 1:0,materialEnvironment,Float(canopy.roughness),glass ? acrylicF0:0.04),
                        coat:SIMD4(coatAmount,coatRoughness,surface.airbusRoughness,special.doubleSided ? 1:0),
                        coatLight:stage.map {rgb($0.key)} ?? coatRadiance,
                        coatLightDirection:stage.map {rgb($0.keyDirection)} ?? coatKey,
                        trim:SIMD4(cirrusRoot && circuit && surface.cockpit?.atlas==true ? 1:0,
                                   surface.cockpit?.vertexAO==true ? 1:0,carbon ? 1:0,cabinRole),
                        deckCoat:SIMD4(scalarCoat?.x ?? 0,scalarCoat?.y ?? 0,surface.airbusRoughness,surface.airbusMetalness),
                        deckCool:stage.map {rgb($0.sky)} ?? cool,deckWarm:stage.map {rgb($0.ground)} ?? warm)
                    encoder.setFragmentBytes(&layout,length:MemoryLayout<OpticalMaterial>.stride,index:2)
                    encoder.setFragmentTexture(display ?? surface.emissionMap,index:1)
                    encoder.setFragmentSamplerState(surface.emissionSampler,index:1)
                    encoder.setFragmentTexture(data?.normal ?? surface.emissionMap,index:2)
                    encoder.setFragmentTexture(data?.arm ?? surface.emissionMap,index:3)
                    encoder.setFragmentTexture(data?.ao ?? surface.emissionMap,index:4)
                    encoder.setFragmentSamplerState(data?.normalSampler ?? surface.emissionSampler,index:2)
                    encoder.setFragmentSamplerState(data?.armSampler ?? surface.emissionSampler,index:3)
                    encoder.setFragmentSamplerState(data?.aoSampler ?? surface.emissionSampler,index:4)
                    encoder.drawPrimitives(type:.triangle,vertexStart:surface.start,vertexCount:surface.count)
                    encodedDraws+=1
                    if stage != nil {
                        encodedAirbus+=1
                        if (exteriorCoat?.x ?? 0)>0 {encodedAirbusCoats+=1}
                    }
                }
                encoder.setDepthBias(0,slopeScale:0,clamp:0)
                encoder.setCullMode(.none)
            }
            let rainOrigin=(pendingPrecipitation ?? precipitation).particleOrigin
            let particleOrigin=SIMD4(Float(rainOrigin.x),Float(rainOrigin.y),0,0)
            if let palette,let rainRenderer,let frame=rainFrame,frame.particles {
                let skyOcclusion=FlightAtmosphere(weather:weather,cloudsVisible:layers.clouds,weatherEffects:layers.weatherEffects,
                    cockpit:cockpit,rawCoverage:rawCoverage,altitude:Double(eye.y),sunElevation:oceanElevation,styleOverride:adjustedStyle)
                let light=(palette.cloudBase*0.9+palette.sun*skyOcclusion.sunVisibility*0.15)*1.2
                    + SIMD3(0.48,0.62,0.93)*(stormVisual && electrical && !reducedFlashes ? thunder.state.intensity : 0)
                rainRenderer.encode(encoder,.init(eye:uniform.eye,right:uniform.right,up:uniform.up,forward:uniform.forward,
                    lens:SIMD4(uniform.lens.x,uniform.lens.y,Float(frame.pixelAngle),Float(frame.minDistance)),
                    scroll:SIMD4(SIMD3<Float>(frame.scroll),0),apparent:SIMD4(SIMD3<Float>(frame.apparent),0),
                    color:SIMD4(SIMD3<Float>(light),Float(frame.exteriorRain)),
                    port:SIMD4(SIMD3<Float>(wing.port),Float(effectivePulse)),
                    starboard:SIMD4(SIMD3<Float>(wing.starboard),Float(rainLocalCloud)),origin:particleOrigin))
                coveredRainEncoded=true
            }
            if let palette,let vaporRenderer,let frame=rainFrame,frame.vapor {
                let env=FlightAtmosphere(weather:weather,cloudsVisible:layers.clouds,weatherEffects:layers.weatherEffects,
                    cockpit:cockpit,rawCoverage:rawCoverage,altitude:Double(eye.y),sunElevation:oceanElevation,styleOverride:adjustedStyle)
                vaporRenderer.encode(encoder,.init(eye:uniform.eye,right:uniform.right,up:uniform.up,forward:uniform.forward,
                    lens:SIMD4(uniform.lens.x,uniform.lens.y,Float(frame.vaporNear),0),
                    scroll:SIMD4(SIMD3<Float>(frame.vaporScroll),Float(elapsed)),
                    velocity:SIMD4(SIMD3<Float>(frame.vaporApparent),0),
                    base:SIMD4(SIMD3<Float>(palette.cloudBase),Float(frame.vaporOpacity)),
                    top:SIMD4(SIMD3<Float>(palette.cloudTop),Float(env.imc)),
                    sun:SIMD4(SIMD3<Float>(palette.sun),Float(env.sunVisibility)),
                    port:SIMD4(SIMD3<Float>(wing.port),Float(effectivePulse)),
                    starboard:SIMD4(SIMD3<Float>(wing.starboard),wing.enabled ? 1 : 0),
                    nearCloud:SIMD4(Float(rainLocalCloud),0,0,0),origin:particleOrigin))
                coveredVaporEncoded=true
            }
            encoder.endEncoding()
        }
        var submitted=command
        var presentedLight=0.0
        var useLegacy=true
        var renderedClouds=false
        var outputTransfer:FlightCapture.Output?
        var rasterProof:FlightCapture.Raster?
        var bloomMipSizes:[[Int]]?
        var motionTemporal:FramedMotion.Temporal?
        let strictExposureBefore=offlineRenderer == .strictHDR ?
            strictRenderCloudPhase.cameraPhase(chart:strictWeatherChart,origin:cloudOrigin):nil
        if offlineRenderer == .strictHDR {
            switch strictRenderCloudPhase.advance(chart:strictWeatherChart,origin:cloudOrigin,
                seconds:dt,wind:SIMD2(style.windX,style.windZ),column:.init(weather:weather,coverage:rawCoverage)) {
            case .unchanged:break
            case .source(let frame):
                renderWeatherWind=frame.wind;renderWeatherHero=frame.hero
                renderCloudStyle=strictRenderCloudPhase.renderStyle(chart:strictWeatherChart,origin:cloudOrigin,weather:weather) ?? adjustedStyle
            case .hold:
                // Flight state and sensors have already advanced normally.
                // Do not feed a mismatched coordinate history or submit fallback.
                strictExposureObserver.invalidate()
                strictCloudStormGlow.invalidate()
                return
            }
        }
        if let hdr,let hdrScenePSO,let hdrSkyPSO,let visualCloud,case .experimental(let ticket)=hdrPolicy.begin() {
            let strictBaseHistoryReset:Bool
            let strictResizePending:Bool
            let strictResize:StrictDrawableCloudHistory.Change?
            let strictResizePhase:StrictRenderCloudPhase.CameraPhase?
            if offlineRenderer == .strictHDR {
                let reset=strictRenderCloudPhase.takeHistoryReset(chart:strictWeatherChart,origin:cloudOrigin)
                strictResizePending=tracksStrictDrawableHistory && strictDrawableCloudHistory.needsReset
                strictResizePhase=strictResizePending ? strictRenderCloudPhase.cameraPhase(chart:strictWeatherChart,origin:cloudOrigin):nil
                strictResize=strictResizePhase == nil ? nil:strictDrawableCloudHistory.stage(actual:strictRaster)
                strictBaseHistoryReset=invalidateLayerHistory || reset || strictResizePending
                if strictBaseHistoryReset {hdr.resetHistory();invalidateLayerHistory=false}
            } else {strictBaseHistoryReset=false;strictResizePending=false;strictResize=nil;strictResizePhase=nil}
            let bridge=NativeCloudCamera(eye:SIMD3<Double>(eye),right:SIMD3<Double>(right),up:SIMD3<Double>(up),
                                         forward:SIMD3<Double>(forward),lens:SIMD2(Double(uniform.lens.x),Double(uniform.lens.y)),
                                         near:surveyProjection.near)
            let detailField=originalCloudField,travel=weatherTravel,hero=weatherHero
            let transient:LightningMetal.Frame?=lightningCell.map { cell in
                LightningMetal.Frame(cell:cell,flash:thunder.state,reduced:reducedFlashes,imc:imc,density:{ p in
                    guard visible.clouds,let detailField else {return 0}
                    let sample=p+SIMD3(travel.x,0,travel.y)
                    return detailField.sample(sample,style:style,coverage:coverage,hero:hero).w
                })
            }
            let mistForward:SIMD3<Float>?
            if liveCockpitWisps,cockpit,visible.clouds,visualCloud>0.16 {
                // Source uAircraftFwd uses horizontal motion, not pose pitch
                // or where the pilot happens to turn the cockpit camera.
                let v=flight.velocity,speed=hypot(v.x,v.z)
                mistForward=speed>1 ? SIMD3(Float(v.x/speed),0,Float(v.z/speed)) : SIMD3(-0.25,0,-0.968)
            } else {mistForward=nil}
            let wantsWaterReflection=(waterReflections || livePairedWaterReflection || goldenReflection ||
                directedAncillary != nil || polarWaterClouds || alpineReflection) && layers.ocean
            let wantsCloudSurface=LivePairedWaterSunMetal.needsCloudCache(receiver:cloudSurfaceShadows,
                terrainVisible:visible.terrain || alpineWetPass,waterVisible:localOcean && layers.ocean,waterSun:livePairedWaterSun)
            let strictLunarKey:CloudVolumeKey?
            if offlineRenderer == .strictHDR {
                let chart=strictRenderCloudChart
                strictLunarKey=StrictRenderLunarKey.select(renderer:offlineRenderer,hdr:hdrPolicy.enabled,
                    originalClouds:detailField != nil,cloudy:visible.clouds,
                    preview:scenery != nil || showcase != nil || framedWarmup != nil || framedMotion != nil,
                    sharedCache:wantsWaterReflection || wantsCloudSurface || localOcean || harborRenderer != nil,
                    chart:chart,origin:cloudOrigin,phase:strictRenderCloudPhase.cameraPhase(chart:chart,origin:cloudOrigin),
                    wind:renderWeatherWind,hero:renderWeatherHero,solar:solarAngles) {
                    let shaftAtmosphere=FlightAtmosphere(weather:weather,cloudsVisible:layers.clouds,
                        weatherEffects:layers.weatherEffects,cockpit:cockpit,rawCoverage:rawCoverage,altitude:bridge.eye.y,
                        sunElevation:solarAngles.x,styleOverride:renderCloudStyle)
                    return .init(sunY:Float(Daylight.direction(for:solarAngles).y),
                                 rainColumn:Float(shaftAtmosphere.rain),imc:Float(shaftAtmosphere.imc))
                }
            } else {strictLunarKey=nil}
            let settings=CloudRenderGraph.Conditions(weather:weather,daylight:daylight,solarOverride:flybySun,
                coverage:rawCoverage,visible:layers.clouds,cockpit:cockpit,weatherEffects:layers.weatherEffects,inCloud:visualCloud,
                wind:renderWeatherWind,flashPosition:lightningCell?.center ?? .zero,flashAxis:lightningCell?.axis ?? .zero,
                portPosition:wing.port,starboardPosition:wing.starboard,lightning:transient?.intensity ?? 0,strobe:effectivePulse,wingLights:wing.enabled ? 1 : 0,styleOverride:renderCloudStyle,cockpitWispsForward:mistForward,
                sourceVolumeKey:sourceCloudVolumeKey || sourcePackedLunarCloudShadow || strictLunarKey != nil)
            if offlineRenderer == .strictHDR,strictDryCloudPSO != nil,let dry=strictDryPair,
               let surface,let anchor=strictRenderCloudChart,
               StrictOfflineDryMaterial.admitsDraw(strictHDR:true,actualHDR:hdrPolicy.enabled,
                    visible:visible.terrain,blend:blend != nil,
                    sameResources:dry.heights === samples && dry.heights === surface.heights && dry.photo === surface.color,
                    sameGrid:dry.pair.matchesGrid(anchor:anchor,mesh:surface.snapshot.mesh)) {
                let s=settings.style
                let basis=StrictDryCloudShadow.Basis(eye:bridge.eye,wind:settings.wind,
                    sun:Daylight.direction(for:solarAngles),base:s.cloudBase,top:s.cloudTop,elapsed:elapsed)
                if StrictDryCloudShadow.request(strict:true,hdr:detailField != nil && hdrPolicy.enabled,cloudy:visible.clouds,
                    controlled:scenery != nil || showcase != nil || framedWarmup != nil || framedMotion != nil,
                    shared:wantsWaterReflection || wantsCloudSurface || harborRenderer != nil ||
                        localOcean || settings.sourceVolumeKey,
                    dry:true,chart:anchor,origin:cloudOrigin,phase:strictRenderCloudPhase.cameraPhase(chart:anchor,origin:cloudOrigin),
                    hero:renderWeatherHero,basis:basis) {strictDryShadowBasis=basis}
            }
            let glass:WindshieldMetal.Frame?=rainFrame.flatMap { frame in
                guard frame.windshield > 0.01,frame.wetness > 0.005 else {return nil}
                let yaw=Float(flight.yaw),pitch=Float(flight.pitch),bank=Float(flight.bank)
                let f=SIMD3<Float>(-sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))
                let r=SIMD3<Float>(cos(yaw),0,-sin(yaw)),up=simd_cross(r,f)
                return WindshieldMetal.Frame(wetness:Float(frame.wetness),impact:Float(frame.impact),time:Float(frame.flowTime),
                    strength:Float(frame.windshield),speed:Float(frame.velocityScale),localCloud:Float(rainLocalCloud),strobe:Float(effectivePulse),
                    right:SIMD4(r*cos(bank)-up*sin(bank),0),up:SIMD4(up*cos(bank)+r*sin(bank),0),forward:SIMD4(f,0))
            }
            let displayLocalCloud:Double?
            if outputTransform == .originalBrowser,showcase != nil {
                // Covered movie display uses this drawable's ordered eye
                // sample only, never the legacy/live body proxy.
                guard let amount=stagedCameraCloud?.amount else {
                    showcaseWriter?.fail(ShowcaseCameraCloud.Issue.missingEvidence);return
                }
                displayLocalCloud=amount
            } else if outputTransform == .originalBrowser,let phase=framedCloudPhase,let detailField,let moisture=aircraftMoisture {
                let solar=flybySun ?? daylight.anglesDegrees
                let env=FlightAtmosphere(weather:weather,cloudsVisible:settings.visible,weatherEffects:settings.weatherEffects,
                                         cockpit:cockpit,rawCoverage:rawCoverage,altitude:bridge.eye.y,sunElevation:solar.x)
                let sample:(SIMD2<Double>)->Double = { offset in
                    detailField.flightDensity(at:bridge.eye+SIMD3(offset.x,0,offset.y),enabled:env.enabled,style:style,
                                              coverage:env.coverage,hero:phase.hero,heroStrength:env.heroClearance,moisture:moisture)
                }
                if motionStep != nil {
                    guard let prior=motionDisplayDensity else {abortCapture("Motion has no settled camera-density history.")}
                    let value=sample(weatherTravel)
                    guard (0...1).contains(value) else {abortCapture("Motion camera density was invalid.")}
                    displayLocalCloud=prior+(value-prior)*(1-exp(-dt*5.8))
                    motionDisplayDensity=displayLocalCloud
                } else {
                    displayLocalCloud=phase.settledCameraDensity(windMetresPerSecond:SIMD2(style.windX,style.windZ),sample:sample)
                    if framedMotion != nil {motionDisplayDensity=displayLocalCloud}
                }
            } else if scenery != nil,weather == .skyClear,style.densityMultiplier==0,style.cirrusStrength==0 {
                displayLocalCloud=0
            } else {displayLocalCloud=liveCameraDensity}
            var strictSolarAttempt:StrictSolarCloudHistory.Attempt?
            do {
                func prepareHarbor(palette:SkyLighting?,solar:HarborReflectionMetal.SunAtlas?=nil,
                                   cloud:HarborReflectionMetal.Cloud?=nil)throws->HarborReflectionMetal.View? {
                    let harborView:HarborReflectionMetal.View?
                    if let capture=directedAncillary {
                        let canReflect=layers.terrain && layers.ocean && blend==nil
                        let indexed=HarborReflectionMetal.Indexed(cut:stagedShowcaseCut,vertices:capture.buildings,
                                                                 count:capture.count,restY:capture.restY)
                        if let wet=sourcePackedHarborWet {
                            guard let expected=wet[stagedShowcaseCut],capture.harborWetTiles==expected,
                                  let harborRenderer else {throw CloudRenderGraph.Issue.layout}
                            let enabled=canReflect && expected>0
                            let irradiance:HarborReflectionMetal.Irradiance?
                            if let planned=sourcePackedHarborIrradiance {
                                guard let palette,planned[stagedShowcaseCut]==(expected>0 ? capture.count:0)
                                else {throw CloudRenderGraph.Issue.layout}
                                let directScale=OceanReef.sunScale(elevation:solarAngles.x,styleScale:style.sunIntensityScale)
                                let flash=stormVisual && electrical && !reducedFlashes ? thunder.state.intensity:0
                                irradiance = .init(palette:palette,sunScale:directScale,flash:flash)
                            } else {irradiance=nil}
                            let photos:HarborReflectionMetal.Photos?
                            if let planned=sourcePackedHarborPhoto {
                                guard planned[stagedShowcaseCut]==(expected>0 ? capture.count:0),
                                      let cascade=terrainCascade,let atlas=rollingAtlas,
                                      let footprint=showcase?.cutTerrain[stagedShowcaseCut]?.plan.profile.window,
                                      atlas.matches(cascade.rings,captureSpan:footprint),
                                      cascade.rings.mid?.opacity==1,cascade.rings.detail?.opacity==1,atlas.values.count==3,
                                      atlas.values.dropFirst().allSatisfy({$0.value.mipmapLevelCount==TerrainFineAtlas.levels &&
                                          $0.value.width==TerrainFineAtlas.side && $0.value.height==TerrainFineAtlas.side &&
                                          $0.value.pixelFormat == .rgba8Unorm_srgb})
                                else {throw CloudRenderGraph.Issue.layout}
                                photos = .init(bounds:cascade.placement,mid:atlas.values[1].value,detail:atlas.values[2].value)
                            } else {photos=nil}
                            if let planned=sourcePackedHarborSolar {
                                guard let solar,planned[stagedShowcaseCut]==(expected>0 ? capture.count:0),
                                      !enabled || capture.count==0 || bridge.eye.y>=9600 ||
                                          (solar.params.origin.w>0.5)==(light.y>0.035)
                                else {throw CloudRenderGraph.Issue.layout}
                            } else if solar != nil {throw CloudRenderGraph.Issue.layout}
                            if let planned=sourcePackedHarborAerial {
                                guard let sharedHarborAerial,sharedHarborAerial.camera==bridge.eye,
                                      planned[stagedShowcaseCut]==(expected>0 ? capture.count:0)
                                else {throw CloudRenderGraph.Issue.layout}
                            }
                            if let planned=sourcePackedHarborCloud {
                                guard cloud != nil,planned[stagedShowcaseCut]==(expected>0 ? capture.count:0)
                                else {throw CloudRenderGraph.Issue.layout}
                            } else if cloud != nil {throw CloudRenderGraph.Issue.layout}
                            let view=try harborRenderer.encode(command,camera:bridge,elapsed:elapsed,
                                fov:Double(fov),aspect:Double(aspect),visible:enabled,indexed:indexed,
                                sun:SIMD3(sun.x,sun.y,sun.z),irradiance:irradiance,photos:photos,solar:solar,aerial:sharedHarborAerial,cloud:cloud)
                            guard (view.state.x>0.5)==(enabled && capture.count>0 && bridge.eye.y<9600)
                            else {throw CloudRenderGraph.Issue.layout}
                            harborView=view
                        } else {
                            harborView=try? harborRenderer?.encode(command,camera:bridge,elapsed:elapsed,
                                fov:Double(fov),aspect:Double(aspect),visible:canReflect,indexed:indexed,
                                sun:SIMD3(sun.x,sun.y,sun.z))
                        }
                    } else {
                        guard sourcePackedHarborWet==nil else {throw CloudRenderGraph.Issue.layout}
                        harborView=try harborRenderer?.encode(command,camera:bridge,elapsed:elapsed,
                            fov:Double(fov),aspect:Double(aspect),visible:layers.terrain && layers.ocean && (!cityReflections || blend==nil),
                            surface:cityReflections ? surface:nil,surfaceDraw:cityReflections ? liveCityDraw:nil,sun:SIMD3(sun.x,sun.y,sun.z))
                    }
                    return harborView
                }
                // Original reflected lighting uses this exact HDR graph's palette.
                let harborView=sourcePackedHarborIrradiance==nil ? try prepareHarbor(palette:nil):nil
                let quality:FlightQuality=framedDrawable != nil ? .high:(showcaseWriter?.sceneQuality ?? renderQuality.level)
                let sourceConditions=sourceCloudHistory ? LiveCloudHistoryConditions.Key(
                    aircraft:profile.rawValue,weather:weather.rawValue,camera:camera.mode.rawValue,
                    region:sourceHistoryRegion,cloudActive:visible.clouds,solar:solarAngles):nil
                var beforeBakeHarbor:HarborReflectionMetal.View?,beforeBakeAtlas:CityShadowMetal.Params?
                let beforeBake:((SkyLighting,Bool,SIMD3<Double>,CloudNativeCaches.View?)throws->Void)?
                if sourcePackedHarborCloud != nil {
                    beforeBake={ [self] palette,active,key,prior in
                        guard let cityShadow else {throw CloudRenderGraph.Issue.layout}
                        let shadow=try prepareCityAtlas(command)
                        let base=Float(style.cloudBase-400)
                        var near=prior?.nearPlacement ?? .zero,far=prior?.farPlacement ?? .zero
                        near.w=base;far.w=base
                        let cloud=HarborReflectionMetal.Cloud(params:CloudReceiverUniform(
                            eyeBase:SIMD4(eye.x,eye.z,Float(style.cloudBase),0),
                            windTop:SIMD4(Float(weatherTravel.x),Float(weatherTravel.y),Float(style.cloudTop),0),
                            solarActive:SIMD4(SIMD3<Float>(key),active ? 1:0),nearPlacement:near,farPlacement:far),
                            near:prior?.nearLight ?? cloudTexture,far:prior?.farLight ?? cloudTexture,hasPrior:prior != nil)
                        beforeBakeHarbor=try prepareHarbor(palette:palette,solar:.init(params:shadow,atlas:cityShadow.atlas),cloud:cloud)
                        beforeBakeAtlas=shadow
                    }
                } else {beforeBake=nil}
                let strictSolarPhase:StrictRenderCloudPhase.CameraPhase?
                if offlineRenderer == .strictHDR,scenery==nil,showcase==nil,framedWarmup==nil,framedMotion==nil {
                    let chart=strictRenderCloudChart
                    let appliedSolar=settings.solarOverride ?? settings.daylight.anglesDegrees
                    strictSolarCloudHistory.observe(appliedSolar)
                    strictSolarPhase=strictRenderCloudPhase.cameraPhase(chart:chart,origin:cloudOrigin)
                    strictSolarAttempt=strictSolarCloudHistory.stage(serial:ticket,command:ObjectIdentifier(command),
                        strict:hdrPolicy.enabled,originalClouds:detailField != nil,controlled:false,
                        cloudy:visible.clouds,chart:chart,origin:cloudOrigin,phase:strictSolarPhase,
                        wind:settings.wind,hero:renderWeatherHero,solar:appliedSolar)
                    if strictSolarAttempt != nil,!strictBaseHistoryReset {hdr.resetHistory()}
                } else {strictSolarPhase=nil}
                let strictCloudPreview:CloudScenePipeline.StrictCloudPreview?
                if offlineRenderer == .strictHDR,visible.clouds,let phase=strictSolarPhase {
                    strictCloudPreview={ [self] graph,density in
                        strictExposureObserver.previewCloud(graph:graph,command:ObjectIdentifier(command),
                            drawable:ObjectIdentifier(drawable.texture),camera:StrictRenderCameraExposure.Camera(bridge),
                            before:strictExposureBefore,after:phase,elapsed:elapsed,seconds:dt,density:density)
                    }
                } else {strictCloudPreview=nil}
                let strictWispsVelocity:SIMD3<Double>?
                if strictCloudPreview != nil,cockpit,scenery==nil,showcase==nil,framedWarmup==nil,framedMotion==nil,
                   openingFlyby==nil,sourceAlpineEntry==nil,!photographRequested,!photographInFlight {
                    strictWispsVelocity=flight.velocity
                } else {strictWispsVelocity=nil}
                let stormAttempt:StrictCloudStormGlow.Attempt?
                let stormDrawable=ObjectIdentifier(drawable.texture)
                let strictWetNight:StrictWetNightCloudKey.Request?
                if offlineRenderer == .strictHDR,strictLunarKey==nil,weather == .overcastRain,layers.weatherEffects,
                   !wantsWaterReflection,!wantsCloudSurface,!localOcean,harborRenderer==nil,
                   !cockpit,scenery==nil,showcase==nil,framedWarmup==nil,framedMotion==nil,
                   openingFlyby==nil,sourceAlpineEntry==nil,!photographRequested,!photographInFlight {
                    strictWetNight = .init(command:ObjectIdentifier(command),drawable:stormDrawable,camera:bridge,
                        solar:solarAngles,phase:strictSolarPhase,chart:strictRenderCloudChart,origin:cloudOrigin,
                        wind:settings.wind,hero:renderWeatherHero,elapsed:elapsed)
                } else {strictWetNight=nil}
                if offlineRenderer == .strictHDR,openingFlyby==nil,sourceAlpineEntry==nil,strictSolarPhase != nil,
                   !photographRequested,!photographInFlight {
                    stormAttempt=strictCloudStormGlow.stage(command:ObjectIdentifier(command),drawable:stormDrawable,
                        camera:StrictRenderCameraExposure.Camera(bridge),before:strictExposureBefore,after:strictSolarPhase,
                        elapsed:elapsed,seconds:dt,scene:.init(weather:settings.weather,coverage:settings.coverage,
                            clouds:settings.visible,effects:settings.weatherEffects,reduced:reducedFlashes),
                        body:.init(position:flight.position,velocity:flight.velocity))
                } else {stormAttempt=nil}
                if offlineRenderer == .strictHDR,stormAttempt==nil {strictCloudStormGlow.invalidate()}
                guard let work=try hdr.encode(command:command,drawable:drawable.texture,camera:bridge,conditions:settings,
                                     hero:renderWeatherHero,quality:quality,flash:transient,
                                     waterReflection:wantsWaterReflection,
                                     cloudSurfaceShadow:wantsCloudSurface,glass:glass,elapsed:elapsed,
                                     displayLocalCloud:displayLocalCloud,observeTemporal:framedMotion != nil || scenery != nil || directedCloudSample != nil,
                                     pairedVolumeWater:((sourceCloudVolumeKey && livePairedWaterReflection) || sourcePackedMappedCloudKey ||
                                         (alpineLunarClouds && alpineReflection)) && layers.ocean,
                                     pairedVolumeSurface:((sourceCloudVolumeKey && livePairedWaterSun) || sourcePackedLunarCloudShadow ||
                                         alpineLunarClouds) && wantsCloudSurface,
                                     strictDryCloud:strictDryShadowBasis != nil,
                                     sourceConditions:sourceConditions,strictCloudPreview:strictCloudPreview,
                                     strictCockpitWispsVelocity:strictWispsVelocity,strictWetNight:strictWetNight,
                                     strictRawSceneDepth:offlineRenderer == .strictHDR && strictSolarPhase != nil,
                                     strictSurveyProjection:surveyProjection,
                                     strictStormGlow:stormAttempt?.binding,strictStormReduced:stormAttempt == nil ? nil:reducedFlashes,
                                     beforeBake:beforeBake,renderScene:{ target,palette,cloudSurface in
                    if let writer=showcaseWriter,
                       !writer.admitsHDR(scene:target.colorAttachments[0].texture,depth:target.depthAttachment.texture,
                                         drawable:drawable.texture) {throw ShowcaseExportPolicy.Issue.sequence}
                    if let locked=framedDrawable {
                        guard let color=target.colorAttachments[0].texture,let depth=target.depthAttachment.texture,
                              locked.matches(width:color.width,height:color.height),
                              locked.matches(width:depth.width,height:depth.height) else {
                            throw FramedCapture.Issue("Frozen HDR color/depth was not rendered at the full matched drawable size.")
                        }
                        rasterProof=FlightCapture.Raster(drawableWidth:drawable.texture.width,drawableHeight:drawable.texture.height,
                            sceneWidth:color.width,sceneHeight:color.height,depthWidth:depth.width,depthHeight:depth.height,
                            quality:quality.rawValue,metalDevice:drawable.texture.device.name)
                    }
                    if sourcePackedHarborCloud != nil {
                        guard let beforeBakeAtlas,let beforeBakeHarbor else {throw CloudRenderGraph.Issue.layout}
                        try render(command,target,hdrScenePSO,hdrSkyPSO,hdrAircraftPSO,palette,cloudSurface,
                            beforeBakeHarbor,preparedAtlas:beforeBakeAtlas)
                    } else if sourcePackedHarborSolar != nil {
                        try render(command,target,hdrScenePSO,hdrSkyPSO,hdrAircraftPSO,palette,cloudSurface,
                            prepareReflected:{try prepareHarbor(palette:palette,solar:$0)})
                    } else {
                        let reflected=sourcePackedHarborIrradiance==nil ? harborView:try prepareHarbor(palette:palette)
                        let background:StrictSkyFrame?
                        let upwardSky=strictSkyBackdrop != nil && StrictOfflineSkyBackdrop.upward(bridge) &&
                            (bridge.eye.y>SceneryCapture.maximumTerrainHeightMetres ||
                             (visible.terrain && blend==nil && strictWeatherChart != nil))
                        let dryAerial=strictDryAerialPSO != nil && blend==nil && visible.terrain &&
                            strictDryPair.map {$0.heights === samples}==true
                        if offlineRenderer == .strictHDR,upwardSky || dryAerial {
                            let source=AircraftEnvironment.Radiance(weather:settings.weather,enabled:settings.visible,
                                effects:settings.weatherEffects,cockpit:settings.cockpit,coverage:settings.coverage,
                                camera:bridge.eye,elevation:solarAngles.x,azimuth:solarAngles.y,
                                elapsed:elapsed,wind:settings.wind,styleOverride:settings.styleOverride)
                            let inputs=hdr.backdropTextures
                            background=StrictSkyFrame(camera:bridge,radiance:source.sky,weather:inputs.weather,detail:inputs.detail)
                        } else {background=nil}
                        try render(command,target,hdrScenePSO,hdrSkyPSO,hdrAircraftPSO,palette,cloudSurface,reflected,
                                   strictBackground:background)
                    }
                }) else {throw CloudRenderGraph.Issue.encoder}
                if strictResizePending,strictResize==nil {
                    // An interim drawable may still present, but its raw/resolve
                    // work cannot become valid history for the pending resize.
                    hdr.resetHistory()
                }
                if let exposure=work.displayExposure,let displayLocalCloud {
                    outputTransfer=FlightCapture.Output(exposure:exposure,settledCameraDensity:displayLocalCloud)
                }
                if showcase != nil,outputTransform == .originalBrowser {
                    guard let outputTransfer,let amount=stagedCameraCloud?.amount,outputTransfer.settledCameraDensity==amount
                    else {throw ShowcaseCameraCloud.Issue.missingEvidence}
                }
                if showcase != nil,liveSourceSky,skyProof==nil {
                    throw CloudRenderGraph.Issue.layout
                }
                if showcase != nil,sourceTerrainAerial {
                    // A fog toggle alone is not evidence. The actual HDR
                    // terrain pass must bind haze on this committed packed cut.
                    guard aerialProof != nil,coveredShowcaseReady,rollingAtlas?.values.count==3,
                          terrainCascade?.mid != nil,terrainCascade?.detail != nil
                    else {throw CloudRenderGraph.Issue.layout}
                }
                if showcase != nil,sourcePackedTerrainSun,!packedTerrainSunBound {throw CloudRenderGraph.Issue.layout}
                if sourcePackedSpectralWater,!packedSpectralBound {throw CloudRenderGraph.Issue.layout}
                if let planned=sourcePackedCityCurvature {
                    guard let expected=planned[stagedShowcaseCut],let current=directedAncillary,
                          expected==current.count,packedCityCurvedVertices==expected
                    else {throw CloudRenderGraph.Issue.layout}
                }
                if let planned=sourcePackedCityStreet {
                    guard let expected=planned[stagedShowcaseCut],let current=directedAncillary,
                          expected==current.count,packedCityStreetVertices==expected
                    else {throw CloudRenderGraph.Issue.layout}
                }
                if let planned=sourcePackedCityRoof {
                    guard let expected=planned[stagedShowcaseCut],let current=directedAncillary,
                          expected==current.count,packedCityRoofVertices==expected
                    else {throw CloudRenderGraph.Issue.layout}
                }
                if let planned=sourcePackedCityIrradiance {
                    guard let expected=planned[stagedShowcaseCut],let current=directedAncillary,
                          expected==current.count,packedCityLitVertices==expected
                    else {throw CloudRenderGraph.Issue.layout}
                }
                if let planned=sourcePackedCityAerial {
                    guard let expected=planned[stagedShowcaseCut],let current=directedAncillary,
                          expected==current.count,packedCityAerialVertices==expected
                    else {throw CloudRenderGraph.Issue.layout}
                }
                if showcase != nil,sourcePackedGeometricBump,!packedGeometricBumpBound {throw CloudRenderGraph.Issue.layout}
                if showcase != nil,sourcePackedThermal != nil,packedThermalBound != (packedThermalTarget != nil) {
                    throw CloudRenderGraph.Issue.layout
                }
                if showcase != nil,sourcePackedLandClimate,!packedLandClimateBound {throw CloudRenderGraph.Issue.layout}
                if showcase != nil,sourcePackedGroundLight {
                    guard packedGroundLightBound,coveredShowcaseReady,encodedSurface != nil,blend==nil,
                          rollingAtlas?.values.count==3 else {throw CloudRenderGraph.Issue.layout}
                }
                if showcase != nil,sourcePackedCloudShadow {
                    let expectedKeyY=coveredVolumeKey?.direction.y ?? Double(sun.y)
                    guard let packedCloudShadowActive,packedCloudShadowActive==(work.renderedClouds && expectedKeyY>0),
                          work.volumeKey==(work.renderedClouds ? coveredVolumeKey:nil),
                          coveredShowcaseReady,encodedSurface != nil,blend==nil,rollingAtlas?.values.count==3
                    else {throw CloudRenderGraph.Issue.layout}
                }
                if showcase != nil,sourcePackedMappedCloudKey {
                    guard let packedMappedReflectionActive,
                          packedMappedReflectionActive==(work.renderedClouds && layers.ocean),
                          directedAncillary != nil else {throw CloudRenderGraph.Issue.layout}
                }
                if sourceCoveredPrecipitation {
                    guard showcase != nil,pendingPrecipitation != nil,let rainFrame,
                          coveredRainEncoded==rainFrame.particles,coveredVaporEncoded==rainFrame.vapor
                    else {throw FlightPrecipitation.Issue.motion}
                }
                if let writer=showcaseWriter,!writer.admitsBloom(work.bloomMipSizes) {
                    throw ShowcaseExportPolicy.Issue.sequence
                }
                if let sizes=work.bloomMipSizes {
                    bloomMipSizes=sizes.map {[$0.x,$0.y]}
                }
                if framedMotion != nil || scenery?.cloudPhase != nil {
                    guard let v=work.cloudTemporal,v.rawSize==[1280,832],v.resolveSize==[2000,1300],
                          v.windOffsetMetres==[Float(weatherTravel.x),Float(weatherTravel.y)],
                          v.sample==(motionStep.map{9+$0.index} ?? (9-(framedWarmup ?? 0))) else {
                        throw FramedCapture.Issue("Motion encoded a different cloud sample, weather offset or working raster.")
                    }
                    motionTemporal = .init(sample:v.sample,subpixel:v.subpixel,historyValid:v.historyValid,
                        motionFactor:v.motionFactor,windStepMetres:v.windStepMetres,windOffsetMetres:v.windOffsetMetres,
                        localInCloud:v.localInCloud,rawSize:v.rawSize,resolveSize:v.resolveSize)
                }
                if let directedCloudSample {
                    let expectedWind=[Float(directedCloudSample.wind.x),Float(directedCloudSample.wind.y)]
                    guard detailField != nil,work.renderedClouds==visible.clouds,
                          !work.renderedClouds || (work.cloudTemporal?.windOffsetMetres==expectedWind &&
                                                   work.cloudTemporal?.cloudTop==Float(directedCloudSample.cloudTop))
                    else {throw ShowcasePlan.Issue.detail}
                }
                if let stagedCameraCloud,work.renderedClouds {
                    guard let amount=stagedCameraCloud.amount,work.cloudTemporal?.localInCloud==Float(amount)
                    else {throw ShowcaseCameraCloud.Issue.missingEvidence}
                }
                if offlineRenderer == .strictHDR {
                    guard detailField != nil,work.renderedClouds==visible.clouds,
                          strictLunarKey==nil || strictLunarKey==work.volumeKey,
                          !visible.terrain || encodedSurface != nil
                    else {throw CloudRenderGraph.Issue.layout}
                }
                if let scenery,work.renderedClouds != (scenery.cloudPhase != nil) {
                    throw FramedCapture.Issue("Scenery cloud graph disagreed with the pinned Clear or Golden preset.")
                }
                let strictExposureAttempt:StrictRenderExposureObserver.Attempt?
                let strictExposureDrawable:ObjectIdentifier?
                if offlineRenderer == .strictHDR {
                    // Observe the already encoded scene. The result is not
                    // fed back to this draw or any flight/sensor state.
                    let image=ObjectIdentifier(drawable.texture)
                    strictExposureDrawable=image
                    let graph=work.strictExposure
                    let source=graph.flatMap {hdr.strictCameraDensity(for:$0)}
                    strictExposureAttempt=strictExposureObserver.stage(graph:graph,command:ObjectIdentifier(command),
                        drawable:image,camera:StrictRenderCameraExposure.Camera(bridge),before:strictExposureBefore,
                        after:strictRenderCloudPhase.cameraPhase(chart:strictRenderCloudChart,origin:cloudOrigin),
                        elapsed:elapsed,seconds:dt,density:source)
                } else {strictExposureAttempt=nil;strictExposureDrawable=nil}
                let strictSolarCompletion=strictSolarAttempt,stormBound=work.strictStormGlow
                let temporalSnapshot=motionTemporal,precipitationSnapshot=pendingPrecipitation,cityShadowSnapshot=stagedCityShadow
                renderedClouds=work.renderedClouds
                presentedLight=work.presentedLight;useLegacy=false
                command.addCompletedHandler { [weak self] result in
                    let ok=result.status == .completed
                    let failure=result.error?.localizedDescription ?? "status \(result.status.rawValue)"
                    let completedCommand=(strictExposureAttempt != nil || strictSolarCompletion != nil || stormAttempt != nil) ?
                        ObjectIdentifier(result):nil
                    Task { @MainActor in
                        guard let self else {return}
                        if self.offlineRenderer == .strictHDR,let attempt=strictExposureAttempt,let completedCommand,let image=strictExposureDrawable {
                            let phase=self.strictRenderCloudPhase.cameraPhase(chart:self.strictRenderCloudChart,origin:self.cloudOrigin)
                            self.strictExposureObserver.finish(attempt,command:completedCommand,drawable:image,phase:phase,gpuCompleted:ok)
                        }
                        if let attempt=strictSolarCompletion,let completedCommand,let strictSolarPhase {
                            let phase=self.strictRenderCloudPhase.cameraPhase(chart:self.strictRenderCloudChart,origin:self.cloudOrigin)
                            self.strictSolarCloudHistory.finish(attempt,serial:ticket,command:completedCommand,
                                gpuCompleted:ok,samePhase:phase==strictSolarPhase)
                        }
                        if let stormAttempt,let completedCommand,self.offlineRenderer == .strictHDR {
                            let phase=self.strictRenderCloudPhase.cameraPhase(chart:self.strictRenderCloudChart,origin:self.cloudOrigin)
                            self.strictCloudStormGlow.finish(stormAttempt,command:completedCommand,drawable:stormDrawable,
                                phase:phase,bound:stormBound,ok:ok)
                        }
                        if let stagedCameraCloud {
                            guard ok,self.directedCameraCloud?.completedOrdinal==stagedCameraCloud.completedOrdinal-1 else {
                                self.showcaseWriter?.fail(ShowcaseCameraCloud.Issue.chronology)
                                self.hdrPolicy.finish(ticket,succeeded:false);return
                            }
                            self.directedCameraCloud=stagedCameraCloud
                        }
                        if let precipitationSnapshot,ok {self.precipitation=precipitationSnapshot}
                        if let cityShadowSnapshot,ok {self.completedCityShadow=cityShadowSnapshot}
                        self.hdrPolicy.finish(ticket,succeeded:ok)
                        if self.offlineRenderer == .strictHDR {
                            if let strictResize,let expected=strictResizePhase,
                               let phase=self.strictRenderCloudPhase.cameraPhase(chart:self.strictRenderCloudChart,origin:self.cloudOrigin),
                               phase.chart==expected.chart,phase.origin==expected.origin,phase.revision==expected.revision {
                                self.strictDrawableCloudHistory.finish(strictResize,completed:ok)
                            }
                            guard ok else {self.stopStrictOfflineRenderer(failure);return}
                            self.hdrStatus="\nStrict offline HDR · original cloud field enabled"
                        }
                        if let remaining=self.framedWarmup {
                            guard ok else {self.abortCapture("Frozen HDR command buffer failed: "+failure)}
                            if remaining>0 {
                                if self.framedMotion != nil,let temporalSnapshot {self.motionWarmupSamples.append(temporalSnapshot.sample)}
                                if self.scenery != nil {self.sceneryCompletedWarmups+=1}
                                self.framedWarmup=remaining-1
                                self.framedProgress="warming frame \(9-remaining) of 8"
                            }
                        }
                        if !ok {
                            if self.initialAlpineDense != nil || self.initialAlpinePhoto != nil {self.abortCapture("Alpine source terrain HDR failed: "+failure)}
                            self.hdrStatus="\nExperimental HDR failed · using legacy renderer"
                        }
                    }
                }
            } catch {
                // Never submit a command buffer that may contain a partial HDR frame.
                if framedWarmup != nil {abortCapture("Frozen HDR frame encoding failed: "+error.localizedDescription)}
                if offlineRenderer == .strictHDR {
                    if let attempt=strictSolarAttempt {
                        strictSolarCloudHistory.finish(attempt,serial:ticket,command:ObjectIdentifier(command),
                            gpuCompleted:false,samePhase:false)
                    }
                    hdrPolicy.finish(ticket,succeeded:false)
                    stopStrictOfflineRenderer(error.localizedDescription)
                    return
                }
                if initialAlpineDense != nil || initialAlpinePhoto != nil {abortCapture("Alpine source terrain requires the admitted HDR draw: "+error.localizedDescription)}
                hdrPolicy.finish(ticket,succeeded:false)
                harborRenderer?.invalidate()
                if showcase != nil,(outputTransform == .originalBrowser || liveSourceSky || sourceTerrainAerial ||
                                    sourcePackedTerrainSun || sourcePackedLandClimate || sourcePackedGroundLight || sourcePackedCloudShadow) {
                    showcaseWriter?.fail(error);return
                }
                hdrStatus="\nExperimental HDR failed · using legacy renderer"
                guard let retry=queue.makeCommandBuffer() else {return}
                submitted=retry
            }
        }
        if useLegacy {
            if offlineRenderer.frame(hdrEncoded:false) == .withhold {
                stopStrictOfflineRenderer("the current frame could not enter original-cloud HDR")
                return
            }
            if framedWarmup != nil {abortCapture("Framed capture refuses a legacy renderer fallback.")}
            if initialAlpineDense != nil || initialAlpinePhoto != nil {abortCapture("Alpine source terrain refuses a legacy renderer fallback.")}
            if showcase?.capturedTerrain != nil {showcaseWriter?.fail(ShowcasePlan.Issue.detail);return}
            if photographRequested || captureIndex != nil {pass.colorAttachments[0].storeAction = .store}
            pass.depthAttachment.clearDepth = 0
            pass.colorAttachments[0].clearColor = MTLClearColor(red:0.45*Double(tint),green:0.62*Double(tint),blue:0.79*Double(tint),alpha:1)
            do {try render(submitted,pass,pipeline,skyPipeline,aircraftPipeline,nil)}
            catch {showcaseWriter?.fail(error);return}
        }
        let wasArmed=shutter.armed
        let triggered=shutter.present(intensity:presentedLight,available:flashShutterAvailable,paused:flightPaused,
                                      cleanCapture:showcase != nil,presented:!useLegacy,
                                      busy:photographInFlight || photographRequested)
        if triggered == .capture {photographRequested=true}
        else if triggered == .busy {photoStatus="\nLightning shutter disarmed: a photo is already being saved"}
        else if wasArmed && !shutter.armed {photoStatus="\nLightning shutter disarmed"}
        var motionTick:FramedMotion.Tick?
        if framedWarmup==0 {
            let travelAdjustment=SIMD2(style.windX,style.windZ)*(motionStep?.time ?? 0)
            let subjectAdmitted=scenery == nil ? (encodedDraws>0 && animated != nil):(encodedDraws==0 && animated==nil)
            guard subjectAdmitted,encodedSurface != nil,blend==nil,
                  encodedOceanSegments==framedHorizonSegments,
                  (outputTransform != .originalBrowser || outputTransfer != nil),
                  (framedDrawable == nil || rasterProof != nil),
                  (!sourceBloom || bloomMipSizes?.count == 5),
                  (!sourceTerrainAerial || aerialProof != nil),
                  (!sourceOceanTerrainSun || wetSunProof != nil),
                  (pairedPhoto == nil || photoRasterProof != nil),
                  (airbusSelfShadow == nil || shadowProof != nil),
                  (!airbusExteriorOptics || (encodedAirbus>0 && committedAircraftCube != nil)),
                  framedCloudPhase.map({$0.wind+travelAdjustment==weatherTravel && $0.hero==weatherHero && !useLegacy && renderedClouds}) ?? true else {
                abortCapture("Incomplete aircraft, rig, phase or surface on shutter frame.")
            }
            if let motionStep,let motion=framedMotion {
                guard let snapshot=encodedSurface,let raster=rasterProof,let temporal=motionTemporal,
                      motionWarmupSamples==Array(1...8),localOcean,layers.ocean,uniform.surface.w>0,
                      !cockpit,encodedDraws==81,flight.position==motion.input.view.position,
                      snapshot.generation==motion.input.pair.generation,snapshot.level==motion.input.pair.level,
                      raster.sceneWidth==2000,raster.sceneHeight==1300 else {
                    abortCapture("Motion changed body, exact surface, renderer, or full-size raster.")
                }
                if motionFrames.isEmpty {
                    let staged=FlightCapture.Surface(snapshot)
                    guard staged.heightSHA256==FramedMotion.heightDigest,staged.rgbaSHA256==FramedMotion.rgbaDigest else {
                        abortCapture("The first rendered pair did not match the admitted local terrain.")
                    }
                }
                let p=FramedMotion.Proof(takeID:motion.takeID,index:motionStep.index,time:elapsed,
                    weatherAdvances:motionStep.index+1,inputSHA256:FramedMotion.gridDigest,wind:weatherTravel,hero:weatherHero,
                    hdrScene:[raster.sceneWidth,raster.sceneHeight],temporal:temporal)
                let tick=FramedMotion.Tick(motion:p,eye:eye,forward:forward,up:up,fov:Double(fov),
                    aircraftPosition:flight.position,orbit:[camera.orbitYaw,camera.orbitPitch,camera.zoom])
                motionTick=tick
                photographRequested=motion.mode.saves(motionStep.index)
                framedProgress="completing motion frame " + String(motionStep.index)
                if !photographRequested {
                    motionIOInFlight=true
                    submitted.addCompletedHandler { [weak self] result in
                        let ok=result.status == .completed
                        let failure=result.error?.localizedDescription ?? "noncompleted Metal buffer"
                        Task { @MainActor in
                            guard let self else {return}
                            guard ok else {self.abortCapture("Motion GPU completion failed: "+failure)}
                            self.finishMotionTick(tick,photo:nil)
                        }
                    }
                }
            } else if let scenery {
                guard !useLegacy,dt==0,elapsed==0,sceneryCompletedWarmups==SceneryCapture.warmups,!cockpit,
                      weather==scenery.start.weather,flybySun==scenery.start.sun,localOcean,layers.ocean,uniform.surface.w>0,
                      let raster=rasterProof,let surface=encodedSurface,let transfer=outputTransfer,
                      let bloom=bloomMipSizes,bloom.count==5,(sceneryOuter==nil || outerProof != nil),
                      (scenery.outerPhoto==nil || outerPhotoProof != nil),(!scenery.outerSeam || outerSeamProof != nil),
                      (!scenery.normals || normalProof != nil),(!scenery.landLighting || landLightProof != nil),
                      (!scenery.daylightSky || skyProof != nil),(scenery.fineTerrain==nil || fineTerrainProof != nil),
                      (scenery.photo==nil || photoRasterProof != nil),
                      (scenery.shoreRaster==nil || shoreRasterProof != nil),(!scenery.shoreSurvey || shoreSurveyProof != nil),
                      (!scenery.pairedWaterOptics || waterOpticsProof != nil),
                      (!scenery.ridgeWaterReceiver || ridgeWaterProof != nil),
                      (scenery.goldenLight==nil || (goldenProof != nil && renderedClouds)),
                      let pose=framedDrawable,pose.matches(width:raster.sceneWidth,height:raster.sceneHeight) else {
                    abortCapture("The same-drawable scenery scene, history, water or output proof was incomplete.")
                }
                framedProgress="saving the completed scenery PNG"
                photographInFlight=true
                let pair=FlightCapture.Surface(surface)
                let temporal=motionTemporal,photo=photoRasterProof,outer=outerProof,outerPhoto=outerPhotoProof,outerSeam=outerSeamProof,aerial=aerialProof,sunlight=wetSunProof,normals=normalProof
                let cloud=renderedClouds ? "original":"none"
                let lightEvidence=landLightProof,skyEvidence=skyProof,fineEvidence=fineTerrainProof,shoreEvidence=shoreRasterProof,shoreSurvey=shoreSurveyProof
                let waterOptics=waterOpticsProof,golden=goldenProof,ridgeWater=ridgeWaterProof
                let rowSun=[scenery.start.sun.x,scenery.start.sun.y]
                let completeWarmups=sceneryCompletedWarmups
                let optics=scenery.start.weather.style
                do {
                    try FlightPhotoMetal.enqueueScenery(command:submitted,texture:drawable.texture) {result in
                        do {
                            let png=try result.get()
                            let proof=SceneryCapture.Record(shot:scenery.shot.id,planSHA256:scenery.planSHA256,
                                sha256:LocalDigest.sha256(png),weather:scenery.start.weather.rawValue,cloudField:cloud,
                                fov:Double(fov),eye:[eye.x,eye.y,eye.z],forward:[forward.x,forward.y,forward.z],
                                up:[up.x,up.y,up.z],right:[right.x,right.y,right.z],sun:rowSun,
                                cloudPhase:scenery.cloudPhase,cloudDensityMultiplier:optics.densityMultiplier,cirrusStrength:optics.cirrusStrength,
                                zeroDeltaWarmupDraws:completeWarmups,raster:raster,surface:pair,bloomMipSizes:bloom,
                                outputTransfer:transfer,terrainPhotoRaster:photo,terrainOuter:outer,terrainOuterPhoto:outerPhoto,terrainOuterSeam:outerSeam,terrainAerial:aerial,wetTerrainSun:sunlight,terrainNormals:normals,fineTerrain:fineEvidence,terrainLandLighting:lightEvidence,daylightSky:skyEvidence,skyEnvelope:scenery.skyEnvelope,shoreRaster:shoreEvidence,shoreSurvey:shoreSurvey,pairedWaterOptics:waterOptics,inletTransition:scenery.inletEvidence,heldSurface:scenery.heldEvidence,goldenLight:golden,ridgeWaterReceiver:ridgeWater,cloudTemporal:temporal)
                            try scenery.save(png:png,record:proof)
                            Task { @MainActor in print(scenery.output.path);exit(0) }
                        } catch {
                            let message=error.localizedDescription
                            Task { @MainActor [weak self] in self?.abortCapture(message) }
                        }
                    }
                } catch {abortCapture(error.localizedDescription)}
            } else {
                photographRequested=true
                framedProgress="saving the completed same-drawable original"
            }
        }
        if photographRequested,let album {
            photographRequested=false
            let location=geoAnchor?.coordinates(at:SIMD2(flight.position.x,flight.position.z))
            let conditions=FlightAlbum.Conditions(sun:flybySun ?? daylight.anglesDegrees,coverage:flybyCoverage ?? 0.51,
                                                 subject:geographicSubject())
            let frame=FlightAlbum.Frame(location:location,altM:flight.position.y,headingDeg:flight.instruments.headingDegrees,
                                        aircraft:profile,weather:weather,daylight:daylight,shot:camera.mode,orbit:camera.saved,conditions:conditions,
                                        appearance:encodedDraws>0 ? activeAlbumAppearance:nil)
            photographInFlight=true
            do {
                // Local ocean runs inside the paired terrain pass. A supplied
                // mask alone is not evidence that its shader branch was enabled.
                let encodedOcean=localOcean && layers.ocean && encodedSurface != nil
                let capture=FlightCapture(hdr:!useLegacy,fallback:useLegacy && hdrRequested,
                    cloudy:useLegacy ? visible.clouds : renderedClouds,draws:encodedDraws,
                    modelDigest:visiblePaintModel?.sourceSHA256,paint:paintedAirliner,rig:controlRigEnabled && animated != nil,
                    optics:materialOptics,snapshot:encodedSurface,blending:blend != nil,cockpit:cockpit,
                    ocean:encodedOcean,classifiedWater:encodedOcean && uniform.surface.w>0,
                    proceduralOceanSegments:encodedOceanSegments>0 ? encodedOceanSegments:nil,
                    cloudPhase:!useLegacy && renderedClouds ? framedCloudPhase:nil,
                    outputTransfer:useLegacy ? nil:outputTransfer,
                    airbusExterior:!useLegacy && encodedAirbus>0 ?
                        .init(shadedDraws:encodedAirbus,clearcoatedDraws:encodedAirbusCoats,environmentReady:committedAircraftCube != nil):nil,
                    raster:useLegacy ? nil:rasterProof,bloomMipSizes:useLegacy ? nil:bloomMipSizes,
                    airbusSelfShadow:useLegacy ? nil:shadowProof,terrainAerial:useLegacy ? nil:aerialProof,
                    wetTerrainSun:useLegacy ? nil:wetSunProof,terrainPhotoRaster:useLegacy ? nil:photoRasterProof,
                    eye:eye,forward:forward,up:up,fov:Double(fov),motion:motionTick?.motion)
                let capturedTick=motionTick
                let budget=framedMotion.map {FramedMotion.WriteBudget(remaining:$0.mode.byteBudget-motionWrittenBytes)}
                try FlightPhotoMetal.enqueue(command:submitted,texture:drawable.texture,album:album,frame:frame,capture:capture,motionBudget:budget) { [weak self] result in
                    Task { @MainActor in
                        guard let self else {return}
                        if let capturedTick {
                            switch result {
                            case .success(let photo): self.finishMotionTick(capturedTick,photo:photo);return
                            case .failure(let error): self.abortCapture(error.localizedDescription)
                            }
                        }
                        if self.framedWarmup != nil {
                            switch result {
                            case .success(let photo): print(photo.id.uuidString);exit(0)
                            case .failure(let error): self.abortCapture(error.localizedDescription)
                            }
                        }
                        defer {self.photographInFlight=false}
                        switch result {
                        case .success: self.photoStatus="\nPhoto saved · O opens album"
                        case .failure(let original as FlightPhotoMetal.OriginalOnly): self.photoStatus=original.offerSave()
                        case .failure(let error): self.photoStatus="\nPhoto failed: "+error.localizedDescription
                        }
                    }
                }
            } catch {
                if framedWarmup != nil {abortCapture(error.localizedDescription)}
                photographInFlight=false;photoStatus="\nPhoto unavailable at this drawable size"
            }
        }
        if let writer=showcaseWriter,let captureIndex {
            do {try writer.readback(drawable.texture,command:submitted,frame:captureIndex)}
            catch {writer.fail(error);return}
        }
        if let stagedLiveCityAtlas {
            submitted.addCompletedHandler { [weak self] result in
                let ok=result.status == .completed
                Task { @MainActor in
                    guard let self,self.liveCityAtlasHistory.finish(stagedLiveCityAtlas.token,success:ok) else {return}
                    self.completedLiveCityAtlas=stagedLiveCityAtlas
                }
            }
        }
        submitted.present(drawable)
        submitted.commit()
        if warmup != nil {showcaseWarmupIndex+=1}
        if let writer=showcaseWriter,let captureIndex {writer.consume(frame:captureIndex,command:submitted)}
        let outside = mesh.map { $0.height(at:SIMD2(flight.position.x,flight.position.z)) == nil } ?? false
        let coverageNotice=waitingForTerrain ? (proceduralPole == nil ? "\nFlight paused: no local tiles ahead" : "\nFlight paused: preparing procedural ice") :
            (terrainIssue ? "\nNext terrain window unavailable; keeping last mesh" :
            (outside ? "\nOutside local terrain coverage" : ""))
        let waypoint = flight.route.map { route in
            let delta=route.current.point-SIMD2(flight.position.x,flight.position.z)
            let bearing=(atan2(delta.x,-delta.y)*180 / .pi+360).truncatingRemainder(dividingBy:360)
            let distance=String(format:"%.1f",hypot(delta.x,delta.y)/1852)
            let track=String(format:"%03d",Int(bearing.rounded())%360)
            return " · \(route.index+1)/\(route.waypoints.count) \(route.current.name) \(distance) nm \(track)°"
        } ?? ""
        let d=flight.instruments
        let warning=(d.stallWarning ? " · STALL" : "")+(flightPaused ? " · PAUSED" : "")
        let courseHUD=course.map { c in
            let t=String(format:"%.2f",c.status.elapsedSeconds)
            return "\nCourse \(c.status.phase) · \(c.status.completed)/\(c.status.total) gates · \(t)s"
        } ?? ""
        let display=FlightHUD(tasKnots:d.tasKnots,headingDegrees:d.headingDegrees,altitudeMeters:flight.position.y,
            verticalFeetPerMinute:d.verticalFeetPerMinute,terrainFloor:flight.msaFloor,
            selectedAltitude:flight.selectedAltitude,autopilot:flight.autopilot)
        let locale=FlightLanguage.choose(handling.language,preferred:Locale.preferredLanguages)
        let numeric=Locale(identifier:locale)
        let mode=display.mode == .terrain ? FlightLanguage.text("hud.terrain",locale:locale) :
            display.mode == .autopilot ? "AP" : FlightLanguage.text("flight.manual",locale:locale)
        hud.setAccessibilityLabel(FlightLanguage.text("hud.title",locale:locale))
        let type=profile == .heavy ? "AIRBUS A350-1000" : "CIRRUS SR22T G7"
        updateQuickControls()
        let lead=visiblePlace(navigationStatus.location,id:navigationStatus.destinationID,locale:locale).map {$0+" · "} ?? ""
        let skyStatus=liveSourceSky ? (useLegacy ? "\nOriginal sky inactive on legacy fallback":"\nOriginal sky radiance · native live display"):""
        let aerialStatus=liveTerrainAerial ? (useLegacy ? "\nOriginal terrain haze inactive on legacy fallback" :
            admittedAerial ? "\nOriginal terrain haze · admitted paired surface":""):""
        let cityAerialStatus=liveCityAerial ? (useLegacy ? "\nOriginal city haze inactive on legacy fallback" :
            admittedCityAerial ? "\nOriginal city haze · admitted local buildings":"") : ""
        let photoKind=rollingCascade==nil ? "fixed":"rolling"
        let fixedPhotoStatus=tierPhotoMips ? (useLegacy ? "\nOriginal "+photoKind+" photo filtering inactive on legacy fallback" :
            admittedFixedPhotoMips ? "\nOriginal "+photoKind+" photo filtering · three admitted tiers":"") : ""
        let terrainNormalStatus=livePairedNormals ?
            (useLegacy ? "\nOriginal land normals inactive on legacy fallback" :
                admittedLiveNormals ? "\nOriginal land normal rule · admitted live pair":""):""
        let oceanPhaseStatus=originalOceanPhase && !useLegacy && uniform.localOceanChart.w>0.5 ?
            "\nOriginal water phase · admitted provider chart":""
        let waterReflectionStatus=livePairedWaterReflection && !useLegacy && admittedLiveWaterReflection ?
            "\nOriginal paired water reflection · current cloud field":""
        let landLightStatus=livePairedLand ?
            (useLegacy ? "\nOriginal terrain light inactive on legacy fallback" :
                admittedLiveNormals ? "\nOriginal elevated terrain light · admitted live pair":""):""
        let polarCloudStatus=polarWaterClouds ? (useLegacy ? "\nArctic cloud reflections inactive on legacy fallback" :
            admittedPolarWaterClouds ? "\nArctic water · current cloud reflections":"") : ""
        let polarLandStatus=polarLandMaterial ? (useLegacy ? "\nOriginal Antarctic material inactive on legacy fallback" :
            "\nOriginal Antarctic land material · analytic coverage") : ""
        let displayStatus=liveSourceDisplay ?
            (useLegacy || outputTransfer==nil ? "\nOriginal color inactive · no admitted HDR camera sample" : "\nOriginal HDR color"+(bloomMipSizes==nil ? "":" · bloom")):""
        let cameraWeatherStatus=liveCloudCamera ?
            (useLegacy || visualCloud==nil ? "\nOriginal camera cloud response inactive":"\nOriginal camera cloud response"):""
        let turretStatus=adjustedStyle.map { column in
            useLegacy ? "\nOriginal cloud-top render inactive on legacy fallback" :
                "\nOriginal cloud top · \(Int(column.cloudTop.rounded())) m"
        } ?? ""
        let geographicStatus=liveGeographicWeather ? (liveCloudCoordinates == nil ?
            "\nGeographic cloud phase inactive · no local chart" : "\nOriginal geographic cloud phase"):""
        hud.stringValue="\(lead)\(type) · TAS \(display.tas) kt · HDG \(display.heading)° · ALT \(display.altitude.formatted(.number.locale(numeric))) m · V/S \(display.vertical.formatted(.number.locale(numeric))) fpm · \(mode)\(warning)\n\(weather.rawValue)\(waypoint) · \(Int(d.heightFeet)) ft AGL · ALT SEL \(Int(flight.selectedAltitude)) m\(coverageNotice)\(photoStatus)\(hdrStatus)\(skyStatus)\(aerialStatus)\(cityAerialStatus)\(fixedPhotoStatus)\(terrainNormalStatus)\(landLightStatus)\(polarLandStatus)\(oceanPhaseStatus)\(waterReflectionStatus)\(polarCloudStatus)\(geographicStatus)\(displayStatus)\(turretStatus)\(cameraWeatherStatus)\(rigStatus)\(worldStatus)\(courseHUD)"
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow?
    private var showcaseView: FlightView?
    func windowWillClose(_ notification:Notification) {
        showcaseView?.cancelShowcase()
    }
    func applicationWillTerminate(_ notification:Notification) {
        showcaseView?.cancelShowcase()
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        FlightEditingMenu.install()
        Task { await openFlightWindow() }
    }

    private func openFlightWindow() async {
        do {
            guard let gpu = MTLCreateSystemDefaultDevice() else { throw NSError(domain:"TailfinMetal",code:1) }
            let supplied = Array(CommandLine.arguments.dropFirst())
            if supplied.first=="--capture-scenery-once" {
                try openSceneryInput(await SceneryCapture.prepare(Array(supplied.dropFirst())),gpu:gpu)
                return
            }
            if supplied.first=="--capture-framed-motion" {
                let motion=try await FramedMotion.prepare(Array(supplied.dropFirst()))
                try openFramedInput(motion.input,gpu:gpu,motion:motion)
                return
            }
            if supplied.contains("--capture-framed-once") {
                try await openFramedCapture(supplied,gpu:gpu)
                return
            }
            let args:[String]
            var offlineRenderer:OfflineFlightLibrary.Renderer = .legacy
            let fleetLaunch=supplied.first=="--offline-fleet"
            if fleetLaunch {
                args=try OfflineFleet(Array(supplied.dropFirst())).arguments
            } else if supplied.contains("--offline-library") {
                guard supplied.first=="--offline-library" else {throw OfflineFlightLibrary.Issue.directory}
                let launch=try OfflineFlightLibrary.Launch(Array(supplied.dropFirst()))
                args=launch.arguments
                offlineRenderer=launch.renderer
            } else {args=supplied}
            if ["--record-showcase-experimental","--record-showcase-director-experimental"].contains(args.first ?? "") {
                try await openShowcase(args,gpu:gpu)
                return
            }
            guard args.count%2==0, args.count<=52 else { throw NSError(domain:"TailfinMetal: use --terrain DIRECTORY, --terrain-stream DIRECTORY, --destination-root DIRECTORY with --destination ID, --airframe GLB, --aircraft light|heavy or --cloud-field development|original",code:3) }
            let polarLaunch=try PolarSurface.option(args),polar=polarLaunch?.kind
            var polarWide:PolarSurface.Wide?,initialPackedPolarMid:PolarPackedMidBand?,initialPackedPolarDetail:PolarPackedDetailBand?,initialPackedPolarFar:PolarPackedFarBand?
            var terrain: OfflineTerrain.SceneData?
            var streamInput:TerrainStreamInput?,streamDirectory:URL?,geographicStart:SIMD2<Double>?,mapzenOrigin:SIMD2<Double>?
            var esriOrigin:SIMD2<Double>?,esriImagery:EsriImagery?
            var mapzenRebase=false,pairedRebase=false,explicitStart=false
            var mapzenPolarBoundary=TerrainStream.PolarBoundary.refuse,mapzenPolarChart=false,mapzenCloudPhase=false,mapzenCurvature=false,mapzenWidePolar=false,mapzenCapWater=false
            var mapzenCacheMode=TerrainStreamInput.MapzenCacheMode.mayFetch
            var initialPolarSamples=0
            var packedDEM=false
            var baseAtlasFile:URL?,outerDEMFile:URL?,midAtlasFile:URL?,detailAtlasFile:URL?,rollingAtlasFolder:URL?
            var worldDirectory:URL?,worldInput:LocalSurfaceInput?,worldInitial:SurfaceStream.Snapshot?,tileCacheParent:URL?
            var cascadeDirectory:URL?,cascades:TerrainCascade?,clipmap=false,nasaNight=false,cityShadows=false,cityReflections=false,photoFacades=false,cascadeMotion=false,adaptiveCascades=false,cloudSurfaceShadows=false,terrainHorizonShadows=false,terrainBiome=false,hydrothermal=false
            var rollingCascade:RollingTerrainCascade?
            var alpineRequested=false,sealedAlpineSource=false,sourceAlpine:SourceAlpineEntry?
            var alpineDenseDirectory:URL?,alpinePhotoDirectory:URL?,alpineSurfaceDirectory:URL?,alpineNightDirectory:URL?,movingAlpineDetail=false,sourceAlpineLand=false,alpineWaterClouds=false,alpineNightWater=false,alpineInferredWater=false,alpineUnmappedNight=false
            var cascadeCohesion=false,cascadeProgressive=false,cascadeRevision:String?
            var destinationRoot:URL?,destinationID:String?,hubRoot:URL?,atlasFile:URL?,atlasPlace:String?,atlasState:URL?,atlasMode:LocalAtlas.Mode?
            var launchAtlas:LocalAtlas?,atlasLocaleDirectory:URL?,launchAtlasCatalogs:AtlasLocaleCatalogs?
            var aircraft: AirframeMesh?,album:FlightAlbum?,photoID:UUID?,airframeClip:String?
            var airframeURL:URL?,finishURL:URL?,airbusPlate:URL?
            var paintDirectory:URL?,airlinerPaint:LocalAirlinerPaint?
            var cirrusAtlasDirectory:URL?
            var flybyShareBase:String?
            var hangarURL:URL?,hangarState:URL?,hangarChoice:LocalHangar.Choice?
            var profile: FlightAirframe?
            var originalClouds: Bool?,framed:FlightPlaceCode.Frame?
            var liveSourceSky=false,liveTerrainAerial=false,liveCityAerial=false,liveGeographicWeather=false,livePairedNormals=false,livePairedLand=false,livePhotoMips=false,fixedPhotoMips=false,fixedTerrainNormals=false,rollingTerrainNormals=false,rollingPhotoMips=false,tierGeometricBump=false,sourceCloudHistory=false,originalOceanPhase=false,sourceCloudVolumeKey=false
            var liveSourceDisplay=false,liveSourceBloom=false,liveCloudTurrets=false,liveCloudCamera=false,liveCockpitWisps=false
            var landmarkInput:String?,landmark:LocalLandmarkFlyby?
            var renderingRequested:Bool?,controlRig=false,materialOptics=false,airbusExteriorOptics=false,airbusSelfShadowOptics=false,stormVisual=false,localOcean=false,distantOcean=false,waterReflections=false,livePairedWaterReflection=false,livePairedWaterSun=false,livePairedWetTerrainSun=false,livePairedWaterFlash=false,livePairedLandFlash=false,exteriorRain=false,wingSpill=false,reducedFlashes:Bool?
            var tropicalOverride:Double?,harborFile:URL?
            var courseConfiguration:TimedCourse.Configuration?,handlingURL:URL?
            var enableAudio=false,internetRadio=false,originalAudioUnlock=false,audioDirectory:URL?,radioStation:CabinRadio.Station?
            for i in stride(from:0,to:args.count,by:2) {
                let url=URL(fileURLWithPath:args[i+1])
                switch args[i] {
                case "--thermal-basin" where !hydrothermal && args[i+1]=="experimental":hydrothermal=true
                case "--terrain-biome" where !terrainBiome && args[i+1]=="experimental":terrainBiome=true
                case "--terrain-horizon-shadows" where !terrainHorizonShadows && args[i+1]=="experimental":terrainHorizonShadows=true
                case "--cloud-surface-shadows" where !cloudSurfaceShadows && args[i+1]=="experimental":cloudSurfaceShadows=true
                case "--city-shadows" where !cityShadows && args[i+1]=="experimental":cityShadows=true
                case "--city-facades" where !photoFacades && args[i+1]=="experimental":photoFacades=true
                case "--terrain-cascade-tiers" where !adaptiveCascades && args[i+1]=="experimental":adaptiveCascades=true
                case "--terrain-cascade-progressive" where !cascadeProgressive && args[i+1]=="experimental":cascadeProgressive=true
                case "--terrain-cascade-cohesion" where !cascadeCohesion && args[i+1]=="experimental":cascadeCohesion=true
                case "--terrain-cascade-motion" where !cascadeMotion && args[i+1]=="experimental":cascadeMotion=true
                case "--terrain-clipmap" where !clipmap && args[i+1]=="experimental":
                    clipmap=true
                case "--alpine-entry" where !alpineRequested && args[i+1]=="original-browser":alpineRequested=true
                case "--alpine-source-tiles" where !sealedAlpineSource && args[i+1]=="exact-local":sealedAlpineSource=true
                case "--alpine-dense-relief" where alpineDenseDirectory==nil:alpineDenseDirectory=url
                case "--alpine-source-color" where alpinePhotoDirectory==nil:alpinePhotoDirectory=url
                case "--alpine-moving-detail" where !movingAlpineDetail && args[i+1]=="original-browser":movingAlpineDetail=true
                case "--alpine-land-material" where !sourceAlpineLand && args[i+1]=="original-browser":sourceAlpineLand=true
                case "--alpine-surface-map" where alpineSurfaceDirectory==nil:alpineSurfaceDirectory=url
                case "--alpine-unmapped-water" where !alpineInferredWater && args[i+1]=="original-browser":alpineInferredWater=true
                case "--alpine-water-clouds" where !alpineWaterClouds && args[i+1]=="original-browser":alpineWaterClouds=true
                case "--alpine-night-lights" where alpineNightDirectory==nil:alpineNightDirectory=url
                case "--alpine-unmapped-night" where !alpineUnmappedNight && args[i+1]=="original-browser":alpineUnmappedNight=true
                case "--alpine-night-water" where !alpineNightWater && args[i+1]=="original-browser":alpineNightWater=true
                case "--terrain-cascades-experimental" where cascadeDirectory==nil:
                    cascadeDirectory=url
                case "--hangar" where hangarURL == nil:
                    hangarURL=url
                case "--hangar-state" where hangarState == nil:
                    hangarState=url
                case "--flight-handling" where handlingURL == nil:
                    handlingURL=url
                case "--timed-course" where courseConfiguration == nil:
                    courseConfiguration=try TimedCourse.Configuration.read(url)
                case "--wing-light-spill" where !wingSpill && args[i+1]=="experimental":
                    wingSpill=true
                case "--storm-precipitation" where !exteriorRain && args[i+1]=="experimental":
                    exteriorRain=true
                case "--city-reflections" where !cityReflections && args[i+1]=="experimental":cityReflections=true
                case "--harbor-reflections" where harborFile==nil:
                    harborFile=url
                case "--ocean-reflections" where !waterReflections && !livePairedWaterReflection && args[i+1]=="experimental":
                    waterReflections=true
                case "--ocean-reflections" where !livePairedWaterReflection && !waterReflections && args[i+1]=="original-browser":
                    livePairedWaterReflection=true
                case "--ocean-cloud-sun" where !livePairedWaterSun && args[i+1]=="original-browser":
                    livePairedWaterSun=true
                case "--ocean-terrain-sun" where !livePairedWetTerrainSun && args[i+1]=="original-browser":
                    livePairedWetTerrainSun=true
                case "--ocean-lightning" where !livePairedWaterFlash && args[i+1]=="original-browser":
                    livePairedWaterFlash=true
                case "--land-lightning" where !livePairedLandFlash && args[i+1]=="original-browser":
                    livePairedLandFlash=true
                case "--ocean-tropical" where tropicalOverride==nil:
                    guard let value=Double(args[i+1]),value.isFinite,(0...1).contains(value)
                    else {throw NSError(domain:"Experimental ocean tropical override requires a number from 0 to 1.",code:3)}
                    tropicalOverride=value
                case "--ocean-horizon" where !distantOcean && args[i+1]=="experimental":
                    distantOcean=true
                case "--ocean-phase" where !originalOceanPhase && args[i+1]=="original-browser":
                    originalOceanPhase=true
                case "--ocean-surface" where !localOcean && args[i+1]=="experimental":
                    localOcean=true
                case "--storm-lightning" where !stormVisual && args[i+1]=="experimental":
                    stormVisual=true
                case "--reduce-flashes" where reducedFlashes == nil && ["true","false"].contains(args[i+1]):
                    reducedFlashes=args[i+1]=="true"
                case "--output-transform" where !liveSourceDisplay && args[i+1]=="original-browser":
                    liveSourceDisplay=true
                case "--source-bloom" where !liveSourceBloom && args[i+1]=="original-browser":
                    liveSourceBloom=true
                case "--cloud-cockpit-wisps" where !liveCockpitWisps && args[i+1]=="original-browser":
                    liveCockpitWisps=true
                case "--cloud-history" where !sourceCloudHistory && args[i+1]=="original-browser":
                    sourceCloudHistory=true
                case "--cloud-volume-key" where !sourceCloudVolumeKey && args[i+1]=="original-browser":
                    sourceCloudVolumeKey=true
                case "--cloud-camera-response" where !liveCloudCamera && args[i+1]=="original-browser":
                    liveCloudCamera=true
                case "--cloud-turrets" where !liveCloudTurrets && args[i+1]=="original-browser":
                    liveCloudTurrets=true
                case "--flyby-cloud-phase" where !liveGeographicWeather && args[i+1]=="original-browser":
                    liveGeographicWeather=true
                case "--mapzen-cloud-phase" where !mapzenCloudPhase && args[i+1]=="original-browser":
                    mapzenCloudPhase=true
                case "--mapzen-curvature" where !mapzenCurvature && args[i+1]=="original-browser":
                    mapzenCurvature=true
                case "--terrain-aerial" where !liveTerrainAerial && args[i+1]=="original-browser":
                    liveTerrainAerial=true
                case "--city-aerial" where !liveCityAerial && args[i+1]=="original-browser":
                    liveCityAerial=true
                case "--terrain-normals" where !livePairedNormals && args[i+1]=="original-browser":
                    livePairedNormals=true
                case "--terrain-land-light" where !livePairedLand && args[i+1]=="original-browser":
                    livePairedLand=true
                case "--terrain-photo-filter" where !livePhotoMips && args[i+1]=="original-browser":
                    livePhotoMips=true
                case "--fixed-terrain-photo-filter" where !fixedPhotoMips && args[i+1]=="original-browser":
                    fixedPhotoMips=true
                case "--fixed-terrain-normals" where !fixedTerrainNormals && args[i+1]=="original-browser":
                    fixedTerrainNormals=true
                case "--rolling-terrain-normals" where !rollingTerrainNormals && args[i+1]=="original-browser":
                    rollingTerrainNormals=true
                case "--tier-geometric-bump" where !tierGeometricBump && args[i+1]=="original-browser":
                    tierGeometricBump=true
                case "--rolling-terrain-photo-filter" where !rollingPhotoMips && args[i+1]=="original-browser":
                    rollingPhotoMips=true
                case "--sky-radiance" where !liveSourceSky && args[i+1]=="original-browser":
                    liveSourceSky=true
                case "--renderer" where renderingRequested == nil:
                    guard let requested=LiveHDRPolicy.wantsExperimental(args[i+1]) else {throw CloudRenderGraph.Issue.layout}
                    renderingRequested=requested
                case "--internet-radio" where !internetRadio && args[i+1]=="enabled":
                    internetRadio=true
                case "--radio" where radioStation == nil:
                    guard let station=CabinRadio.Station(rawValue:args[i+1]) else {throw FlightAudioMetal.Issue.asset}
                    radioStation=station
                case "--flight-audio" where !enableAudio && args[i+1]=="enabled":
                    enableAudio=true
                case "--audio-unlock" where !originalAudioUnlock && args[i+1]=="original-browser":
                    originalAudioUnlock=true
                case "--audio-directory" where audioDirectory == nil:
                    audioDirectory=URL(fileURLWithPath:args[i+1],isDirectory:true)
                case "--revisit-photo" where photoID == nil:
                    guard let id=UUID(uuidString:args[i+1]) else {throw FlightAlbum.Issue.badRecord}
                    photoID=id
                case "--album" where album == nil:
                    album=try FlightAlbum(directory:URL(fileURLWithPath:args[i+1],isDirectory:true))
                case "--cloud-field" where originalClouds == nil:
                    switch args[i+1] {
                    case "development": originalClouds=false
                    case "original": originalClouds=true
                    default: throw NSError(domain:"TailfinMetal: --cloud-field accepts development or original",code:3)
                    }
                case "--aircraft" where profile == nil:
                    guard let parsed=FlightAirframe(rawValue:args[i+1]) else {
                        throw NSError(domain:"TailfinMetal: --aircraft accepts light or heavy",code:3)
                    }
                    profile=parsed
                case "--atlas-mode" where atlasMode == nil:
                    guard let parsed=LocalAtlas.Mode(rawValue:args[i+1]) else {throw LocalAtlas.Issue.invalid}
                    atlasMode=parsed
                case "--atlas-state" where atlasState == nil:
                    atlasState=url
                case "--atlas" where atlasFile == nil:
                    atlasFile=url
                case "--atlas-locales" where atlasLocaleDirectory == nil:
                    atlasLocaleDirectory=URL(fileURLWithPath:args[i+1],isDirectory:true)
                case "--atlas-place" where atlasPlace == nil:
                    atlasPlace=args[i+1]
                case "--flight-hub" where hubRoot == nil:
                    hubRoot=URL(fileURLWithPath:args[i+1],isDirectory:true)
                case "--destination-root" where destinationRoot == nil:
                    destinationRoot=URL(fileURLWithPath:args[i+1],isDirectory:true)
                case "--destination" where destinationID == nil:
                    destinationID=args[i+1]
                case "--night-lights" where !nasaNight && args[i+1]=="nasa-viirs":
                    nasaNight=true
                case "--terrain-esri-authorized" where esriOrigin==nil:
                    guard let point=TerrainStart.parse(args[i+1]) else {throw EsriImagery.Issue.configuration}
                    esriOrigin=point
                    esriImagery=try EsriImagery(authorization:ProcessInfo.processInfo.environment)
                case "--mapzen-rebase" where !mapzenRebase && args[i+1]=="experimental":
                    mapzenRebase=true
                case "--mapzen-polar-edge" where !mapzenPolarBoundary.enabled:
                    guard let mode=TerrainStream.PolarBoundary(rawValue:args[i+1]),mode.enabled
                    else {throw TerrainStream.Issue.configuration}
                    mapzenPolarBoundary=mode
                case "--mapzen-polar-chart" where !mapzenPolarChart && args[i+1]=="original-browser":
                    mapzenPolarChart=true
                case "--mapzen-polar-wide" where !mapzenWidePolar && args[i+1]=="original-browser":
                    mapzenWidePolar=true
                case "--mapzen-polar-water" where !mapzenCapWater && args[i+1]=="original-browser":
                    mapzenCapWater=true
                case "--terrain-mapzen" where mapzenOrigin==nil:
                    guard let point=TerrainStart.parse(args[i+1]) else {throw TerrainStream.Issue.configuration}
                    mapzenOrigin=point
                case "--terrain" where terrain == nil && streamDirectory == nil:
                    terrain = try OfflineTerrain.load(directory:url)
                case "--world-tile-cache" where tileCacheParent == nil:
                    tileCacheParent=url
                case TerrainStreamInput.MapzenCacheMode.option where mapzenCacheMode == .mayFetch &&
                        args[i+1]==TerrainStreamInput.MapzenCacheMode.cacheOnly.rawValue:
                    mapzenCacheMode = .cacheOnly
                case "--terrain-packed-dem" where !packedDEM && args[i+1]=="experimental":packedDEM=true
                case "--terrain-rolling-atlases" where rollingAtlasFolder==nil:
                    rollingAtlasFolder=url
                case "--terrain-mid-atlas" where midAtlasFile==nil:
                    midAtlasFile=url
                case "--terrain-detail-atlas" where detailAtlasFile==nil:
                    detailAtlasFile=url
                case "--terrain-skirt-dem" where outerDEMFile==nil:
                    outerDEMFile=url
                case "--terrain-base-atlas" where baseAtlasFile==nil:
                    baseAtlasFile=url
                case "--polar-surface" where i==0 && polar != nil:
                    break
                case "--polar-origin" where polarLaunch?.chart != nil:
                    break
                case "--polar-packed-mid" where polarLaunch?.packedMid==true && args[i+1]=="original-browser":
                    break
                case "--polar-packed-detail" where polarLaunch?.packedDetail==true && args[i+1]=="original-browser":
                    break
                case "--polar-packed-far" where polarLaunch?.packedFar==true && args[i+1]=="original-browser":
                    break
                case "--polar-packed-water" where polarLaunch?.packedWater==true && args[i+1]=="original-browser":
                    break
                case "--polar-cloud-phase" where polarLaunch?.cloudPhase==true && args[i+1]=="original-browser":
                    break
                case "--polar-rebase" where polarLaunch?.rebase==true:
                    break
                case "--polar-coverage" where polarLaunch?.wide==true:
                    break
                case "--polar-arctic-water" where polarLaunch?.water==true:
                    break
                case "--polar-macro-normals" where polarLaunch?.normals==true:
                    break
                case "--polar-terrain-sun" where polarLaunch?.terrainSun==true:
                    break
                case "--polar-land-material" where polarLaunch?.landMaterial==true:
                    break
                case "--polar-detail-profile" where polarLaunch?.detailProfile==true:
                    break
                case "--polar-water-clouds" where polarLaunch?.waterClouds==true:
                    break
                case "--world-rebase" where !pairedRebase && args[i+1]=="experimental":
                    pairedRebase=true
                case "--world-surface" where worldDirectory == nil:
                    worldDirectory=url
                case "--terrain-stream" where terrain == nil && streamDirectory == nil:
                    streamDirectory=url
                case "--landmark-flyby" where landmarkInput == nil:
                    landmarkInput=args[i+1]
                case "--flyby-share-base" where flybyShareBase == nil:
                    flybyShareBase=try FlybyCaption.base(args[i+1]).string
                case "--framed-flyby" where geographicStart == nil:
                    guard let frame=FlightPlaceCode.decodeFrame(args[i+1]) else {throw TerrainStream.Issue.configuration}
                    framed=frame;geographicStart=SIMD2(frame.lat,frame.lon)
                case "--flight-place" where geographicStart == nil:
                    guard let coordinates=FlightPlaceCode.decode(args[i+1]) else {throw TerrainStream.Issue.configuration}
                    geographicStart=coordinates
                case "--start-at" where geographicStart == nil:
                    guard let coordinates=TerrainStart.parse(args[i+1],allowPolar:true) else {throw TerrainStream.Issue.configuration}
                    geographicStart=coordinates;explicitStart=true
                case "--airframe-optics" where !materialOptics && args[i+1]=="experimental":
                    materialOptics=true
                case "--airbus-exterior-optics" where !airbusExteriorOptics && args[i+1]=="experimental":
                    airbusExteriorOptics=true
                case "--airbus-self-shadow" where !airbusSelfShadowOptics && args[i+1]=="experimental":
                    airbusSelfShadowOptics=true
                case "--airframe-rig" where !controlRig && args[i+1]=="enabled":
                    controlRig=true
                case "--airframe-clip" where airframeClip == nil:
                    airframeClip=args[i+1]
                case "--airliner-paint" where paintDirectory == nil:
                    paintDirectory=url
                case "--aircraft-finish" where finishURL == nil:
                    finishURL=url
                case "--cirrus-flight-atlas" where cirrusAtlasDirectory == nil:
                    cirrusAtlasDirectory=url
                case "--a350-plate" where airbusPlate == nil:
                    airbusPlate=url
                case "--airframe" where airframeURL == nil:
                    airframeURL=url
                default: throw NSError(domain:"TailfinMetal: invalid options",code:3)
                }
            }
            if let polar {
                if polarLaunch?.wide==true {
                    let startingDetail=polarLaunch?.detailProfile==true ?
                        PolarSurface.DetailIntent(point:.zero,look:SIMD2(0,-1),altitude:5000):nil
                    guard renderingRequested==true,let expanded=try await Task.detached(priority:.userInitiated,operation:{
                        try polar.expanded(point:.zero,direction:SIMD2(0,-1),detailIntent:startingDetail)
                    }).value else {throw PolarSurface.Issue.launch}
                    polarWide=expanded;cascades=expanded.rings;worldInitial=expanded.rings.far.surface
                    if polarLaunch?.packedMid==true {
                        guard let mid=expanded.rings.mid else {throw PolarSurface.Issue.launch}
                        initialPackedPolarMid=try await Task.detached(priority:.userInitiated) {
                            try PolarPackedMidBand(polar,mid:mid)
                        }.value
                    }
                    if polarLaunch?.packedDetail==true {
                        initialPackedPolarDetail=try await Task.detached(priority:.userInitiated) {
                            try PolarPackedDetailBand(polar,wide:expanded)
                        }.value
                    }
                    if polarLaunch?.packedFar==true {
                        initialPackedPolarFar=try await Task.detached(priority:.userInitiated) {
                            try PolarPackedFarBand(polar,wide:expanded)
                        }.value
                    }
                    if polarLaunch?.water==true {localOcean=true}
                } else {
                    worldInitial=try await Task.detached(priority:.userInitiated) {
                        try polar.generate(at:.zero,generation:1)
                    }.value
                }
                if originalClouds==nil {originalClouds=true}
            }
            if paintDirectory != nil && (airframeURL==nil || hangarURL != nil || finishURL != nil || !materialOptics || !controlRig) {
                throw AirframeLiveFinish.Issue.material
            }
            if let hangarURL {
                guard hubRoot==nil,airframeURL==nil,finishURL==nil,photoID==nil else {throw LocalHangar.Issue.unavailable}
                let hangar=try LocalHangar(root:hangarURL,useFleetPaint:fleetLaunch)
                let saved=try hangarState.map(HangarFinishes.load) ?? HangarFinishes()
                let language=try handlingURL.map(FlightHandling.load)?.language
                let locale=FlightLanguage.choose(language,preferred:Locale.preferredLanguages)
                let inventory=try hangar.inventory(saved)
                guard inventory.contains(where:{!$0.choices.isEmpty}) else {throw LocalHangar.Issue.unavailable}
                guard let pick=LocalHangarPicker.select(inventory,profile:profile,locale:locale,source:hangar)
                else {NSApp.terminate(nil);return}
                let local=try fleetLaunch
                    ? hangar.switching(to:pick.aircraft,id:pick.id,optics:materialOptics)
                    : hangar.board(profile:pick.aircraft,id:pick.id,optics:materialOptics)
                aircraft=local.aircraft;profile=pick.aircraft;hangarChoice=local.choice
                airlinerPaint=local.paint
            } else if hangarState != nil {throw LocalHangar.Issue.directory}
            var initialAtlasLabel:String?,initialAtlasID:String?,pendingRecent:LocalAtlas.Destination?
            if let atlasFile {
                guard streamDirectory != nil || worldDirectory != nil || mapzenOrigin != nil,terrain==nil,destinationRoot==nil,destinationID==nil,hubRoot==nil,
                      geographicStart==nil,photoID==nil else {throw LocalAtlas.Issue.invalid}
                let base=try LocalAtlas(file:atlasFile)
                launchAtlas=base
                if let atlasLocaleDirectory {launchAtlasCatalogs=try AtlasLocaleCatalogs(base:base,directory:atlasLocaleDirectory)}
                let language=try handlingURL.map(FlightHandling.load)?.language
                let locale=FlightLanguage.choose(language,preferred:Locale.preferredLanguages)
                let atlas=launchAtlasCatalogs?.catalog(for:locale) ?? base
                let preferences=try atlasState.map(AtlasPreferences.load) ?? AtlasPreferences()
                let selection:AtlasSelection
                if let landmarkInput {
                    guard atlasPlace==nil,atlasMode==nil else {throw LocalAtlas.Issue.invalid}
                    let selected=try LocalLandmarkFlyby(landmarkInput,atlas:atlas,aircraft:profile ?? .light)
                    guard let value=atlas.destinations.first(where:{$0.id==selected.id}) else {throw LocalAtlas.Issue.invalid}
                    selection = .destination(value,.formation);landmark=selected
                } else if let id=atlasPlace {
                    guard let value=atlas.destinations.first(where:{$0.id==id}) else {throw LocalAtlas.Issue.invalid}
                    selection = .destination(value,atlasMode ?? .formation)
                } else {
                    guard atlasMode==nil else {throw LocalAtlas.Issue.invalid}
                    guard let value=AtlasPicker.choose(atlas,state:preferences,stateFile:atlasState,deployment:flybyShareBase,
                                                       profile:profile ?? .light,allowAircraftChange:profile==nil,
                                                       locale:locale) else {NSApp.terminate(nil);return}
                    selection=value
                }
                let frame:FlightPlaceCode.Frame
                switch selection {
                case .destination(let place,let approach):
                    pendingRecent=place
                    frame=try landmark?.frame ?? place.frame(profile ?? .light,mode:approach)
                    initialAtlasLabel=place.label
                    initialAtlasID=place.id
                case .flyby(let preview):
                    frame=preview.frame;initialAtlasLabel=preview.label;initialAtlasID=preview.destinationID
                }
                framed=frame;geographicStart=SIMD2(frame.lat,frame.lon)
            } else if atlasPlace != nil || atlasState != nil || atlasMode != nil || landmarkInput != nil || atlasLocaleDirectory != nil {throw LocalAtlas.Issue.invalid}
            if let hubRoot {
                guard terrain==nil,streamDirectory==nil,destinationRoot==nil,destinationID==nil,
                      geographicStart==nil,photoID==nil else {throw LocalDestinations.Issue.layout}
                let items=LocalFlightHub.inventory(hubRoot)
                guard items.contains(where:{$0.terrain != nil}) else {throw LocalDestinations.Issue.layout}
                guard let selection=LocalFlightHub.choose(hubRoot,defaultAircraft:profile) else {
                    NSApp.terminate(nil)
                    return
                }
                destinationRoot=hubRoot;destinationID=selection.destination;profile=selection.aircraft
            }
            guard !sealedAlpineSource || (alpineRequested && !adaptiveCascades && !cascadeProgressive && tileCacheParent==nil)
            else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
            guard alpineDenseDirectory==nil || (sealedAlpineSource && !terrainBiome && !packedDEM && !localOcean &&
                  !waterReflections && rollingAtlasFolder==nil && baseAtlasFile==nil && midAtlasFile==nil &&
                  detailAtlasFile==nil && outerDEMFile==nil && !rollingTerrainNormals && !fixedTerrainNormals &&
                  !terrainHorizonShadows) else {throw TerrainCascade.Issue.invalid}
            guard alpinePhotoDirectory==nil || (sealedAlpineSource && !terrainBiome && !packedDEM && !localOcean &&
                  !waterReflections && rollingAtlasFolder==nil && baseAtlasFile==nil && midAtlasFile==nil &&
                  detailAtlasFile==nil && outerDEMFile==nil && !fixedPhotoMips && !rollingPhotoMips && tropicalOverride==nil)
            else {throw TerrainCascade.Issue.invalid}
            guard !movingAlpineDetail || sealedAlpineSource else {throw SourceAlpineEntry.Issue.localCoverage}
            guard !sourceAlpineLand || (sealedAlpineSource && alpineDenseDirectory != nil && alpinePhotoDirectory != nil &&
                  cloudSurfaceShadows && !terrainHorizonShadows && !cityShadows && !nasaNight)
            else {throw SourceAlpineEntry.Issue.localCoverage}
            guard alpineSurfaceDirectory==nil || AlpineMappedSurface.admits(land:sourceAlpineLand,localOcean:localOcean,
                reflection:waterReflections,harbor:cityReflections)
            else {throw AlpineMappedSurface.Issue.invalid}
            guard AlpineMappedSurfaceMetal.admitsInference(requested:alpineInferredWater,source:sourceAlpineLand && alpineRequested,
                hdr:renderingRequested==true,clouds:originalClouds==true)
            else {throw AlpineMappedSurface.Issue.invalid}
            guard !alpineWaterClouds || ((alpineSurfaceDirectory != nil || alpineInferredWater) &&
                !waterReflections && !livePairedWaterReflection &&
                polarLaunch?.waterClouds != true)
            else {throw AlpineMappedSurface.Issue.invalid}
            guard AlpineNightMetal.admitsGroundAtlas(requested:alpineUnmappedNight,source:sourceAlpineLand && alpineRequested,
                mosaic:alpineNightDirectory != nil,mapShelf:alpineSurfaceDirectory != nil,shore:alpineNightWater,
                isolated:!nasaNight,waterInference:alpineInferredWater)
            else {throw AlpineNightLights.Issue.local}
            if alpineRequested {
                guard profile==nil || profile == .light else {throw SourceAlpineEntry.Issue.localCoverage}
                guard cascadeDirectory != nil,clipmap,renderingRequested==true,originalClouds==true,airframeURL != nil,
                      controlRig,materialOptics,geographicStart==nil,atlasFile==nil,photoID==nil,
                      framed==nil,landmarkInput==nil,polar==nil,esriOrigin==nil,mapzenOrigin==nil,
                      destinationRoot==nil,hubRoot==nil,streamDirectory==nil,worldDirectory==nil,
                      !cascadeProgressive,!liveGeographicWeather
                else {throw SourceAlpineEntry.Issue.localCoverage}
                cascadeMotion=true;cascadeCohesion=true
            }
            if (adaptiveCascades || cascadeCohesion) && !cascadeMotion || (clipmap || cascadeMotion) && cascadeDirectory==nil {throw TerrainCascade.Issue.invalid}
            if cascadeProgressive && (!adaptiveCascades || cascadeCohesion || rollingAtlasFolder != nil) {throw TerrainCascade.Issue.invalid}
            if let cascadeDirectory {
                guard terrain==nil,worldDirectory==nil,streamDirectory==nil,destinationRoot==nil,hubRoot==nil,
                      destinationID==nil,atlasFile==nil,photoID==nil,!localOcean,!waterReflections,harborFile==nil
                else {throw TerrainCascade.Issue.invalid}
                let stage=try await LocalTerrainCascade.load(cascadeDirectory,start:geographicStart,cohesive:cascadeCohesion,
                    sourceAlpine:alpineRequested,sealedAlpineSource:sealedAlpineSource)
                if alpineRequested {sourceAlpine=try SourceAlpineEntry(anchor:stage.anchor,rings:stage.rings)}
                terrain=OfflineTerrain.SceneData(anchor:stage.anchor,mesh:stage.rings.far.mesh,spawn:stage.origin,
                    yaw:alpineRequested ? SourceAlpineEntry.yaw:0,route:[],region:alpineRequested ? .swissAlps:nil)
                worldInitial=stage.rings.far.surface;cascades=stage.rings;cascadeRevision=stage.revision
                if cascadeMotion {rollingCascade=try LocalTerrainCascade.rolling(cascadeDirectory,initial:stage,adaptive:adaptiveCascades,cohesive:cascadeCohesion,progressive:cascadeProgressive,
                    movingAlpineDetail:movingAlpineDetail)}
            }
            guard !explicitStart || abs(geographicStart!.x)<=85.05112878 || mapzenPolarBoundary == .originalBrowserContinuation
            else {throw TerrainStream.Issue.configuration}
            guard !mapzenPolarBoundary.enabled || (mapzenOrigin != nil && !mapzenRebase && atlasFile==nil && album==nil &&
                photoID==nil && framed==nil && esriOrigin==nil && worldDirectory==nil && cascadeDirectory==nil &&
                !nasaNight && !localOcean) else {throw TerrainStream.Issue.configuration}
            guard !mapzenPolarChart || (mapzenOrigin != nil && mapzenPolarBoundary == .originalBrowserContinuation)
            else {throw TerrainStream.Issue.configuration}
            guard !mapzenCloudPhase || LiveCloudCoordinates.admitsMapzen(hdr:renderingRequested==true,
                sourceClouds:originalClouds==true,measuredStream:mapzenOrigin != nil,
                otherScene:liveGeographicWeather || esriOrigin != nil || nasaNight || worldDirectory != nil ||
                    cascadeDirectory != nil || atlasFile != nil || album != nil || framed != nil || localOcean)
            else {throw NSError(domain:"Original Mapzen cloud phase requires an elevation-only Mapzen route and original-cloud HDR.",code:3)}
            guard !mapzenCurvature || (mapzenOrigin != nil && esriOrigin==nil && streamDirectory==nil &&
                worldDirectory==nil && cascadeDirectory==nil && atlasFile==nil && !nasaNight &&
                album==nil && framed==nil && !localOcean && !distantOcean)
            else {throw TerrainStream.Issue.configuration}
            guard !mapzenWidePolar || (mapzenPolarChart && mapzenCurvature && renderingRequested==true && originalClouds==true)
            else {throw TerrainStream.Issue.configuration}
            guard !mapzenCapWater || (mapzenWidePolar && !waterReflections && !originalOceanPhase &&
                  !terrainBiome && polarLaunch==nil)
            else {throw TerrainStream.Issue.configuration}
            try MapzenRollingFlight.validate(enabled:mapzenRebase,mapzen:mapzenOrigin != nil,
                sceneryOnly:atlasFile==nil && album==nil && photoID==nil && framed==nil && !nasaNight &&
                    esriOrigin==nil && worldDirectory==nil && cascadeDirectory==nil && !localOcean)
            try PairedRollingFlight.validate(enabled:pairedRebase,local:worldDirectory != nil,
                pairedOnly:atlasFile==nil && album==nil && photoID==nil && framed==nil && !nasaNight &&
                    esriOrigin==nil && mapzenOrigin==nil && cascadeDirectory==nil && harborFile==nil)
            try mapzenCacheMode.validate(cache:tileCacheParent,mapzen:mapzenOrigin != nil,
                otherSource:esriOrigin != nil || worldDirectory != nil || streamDirectory != nil || cascadeDirectory != nil)
            if tileCacheParent != nil && worldDirectory==nil && mapzenOrigin==nil {throw LocalTileDiskCache.Issue.path}
            var strictOpeningRGB:SurfaceStream.OpeningRGB?
            if let worldDirectory {
                guard terrain==nil,streamDirectory==nil,destinationRoot==nil,destinationID==nil,hubRoot==nil,
                      photoID==nil else {throw SurfaceStream.Issue.invalid}
                let opening=try await LocalSurfaceInput.resolveOpening(worldDirectory,position:geographicStart,
                    cache:tileCacheParent,atlasCoverageError:atlasFile != nil,
                    retainOpeningRGB:offlineRenderer == .strictHDR && atlasFile==nil && framed==nil &&
                        geographicStart==nil && !pairedRebase)
                terrain=OfflineTerrain.SceneData(anchor:opening.input.anchor,mesh:opening.result.surface.mesh,spawn:opening.point,
                    yaw:0,route:[],region:nil)
                worldInput=opening.input;worldInitial=opening.result.surface
                strictOpeningRGB=opening.result.openingRGB
            }
            if let esriOrigin,let esriImagery {
                guard terrain==nil,streamDirectory==nil,worldDirectory==nil,cascadeDirectory==nil,mapzenOrigin==nil,
                      destinationRoot==nil,destinationID==nil,hubRoot==nil,photoID==nil,album==nil,
                      !localOcean,!nasaNight,atlasFile==nil,landmarkInput==nil
                else {throw EsriImagery.Issue.configuration}
                let diagnostics=EsriImagery.Diagnostics()
                let input=try AuthorizedDaylight.open(esriOrigin,esri:esriImagery,
                    elevation:{try await MapzenTerrain.readRGB($0)},transport:EsriImagery.download,
                    decode:AuthorizedDaylight.decode,diagnostics:diagnostics)
                let point=try input.origin(geographicStart)
                let first=try await AuthorizedDaylight.initial(input,at:geographicStart,diagnostics:diagnostics)
                terrain=OfflineTerrain.SceneData(anchor:input.anchor,mesh:first.surface.mesh,spawn:point,yaw:0,route:[],region:nil)
                worldInput=input;worldInitial=first.surface
            }
            if geographicStart != nil && streamDirectory == nil && worldDirectory == nil && cascadeDirectory == nil && mapzenOrigin == nil && esriOrigin == nil {throw TerrainStream.Issue.configuration}
            if let mapzenOrigin {
                guard terrain==nil,streamDirectory==nil,worldDirectory==nil,cascadeDirectory==nil,
                      destinationRoot==nil,destinationID==nil,hubRoot==nil,!localOcean
                else {throw TerrainStream.Issue.configuration}
                streamInput=try TerrainStreamInput.mapzenFlight(center:mapzenOrigin,start:geographicStart,
                    cache:tileCacheParent,mode:mapzenCacheMode,polarBoundary:mapzenPolarBoundary)
            }
            if let directory=streamDirectory {
                streamInput=try TerrainStreamInput.open(directory:directory,geographicStart:geographicStart)
            }
            var stream:TerrainStream?
            if destinationRoot != nil || destinationID != nil {
                guard let root=destinationRoot,let id=destinationID,terrain==nil,streamInput==nil
                else {throw LocalDestinations.Issue.layout}
                let (scene,rolling)=try await LocalDestinations.select(root:root,identifier:id).load()
                terrain=scene;stream=rolling
            }
            if let input=streamInput {
                let first:TerrainStream.Window
                do {first=try await input.stream.update(around:input.start)}
                catch {if atlasFile != nil {throw LocalAtlas.Issue.terrain};throw error}
                terrain=OfflineTerrain.SceneData(anchor:input.anchor,mesh:first.mesh,spawn:input.start,yaw:input.yaw,route:input.route,region:input.region)
                initialPolarSamples=first.proceduralPolarSamples
                stream=input.stream
            }
            let flyby:PreparedFlyby?
            if let framed {
                guard let terrain,photoID==nil,originalClouds != false,
                      profile==nil || profile==framed.airframe else {throw TerrainStream.Issue.configuration}
                do {
                    if let landmark {flyby=try landmark.prepare(anchor:terrain.anchor,mesh:terrain.mesh)}
                    else {flyby=try PreparedFlyby.make(framed,anchor:terrain.anchor,mesh:terrain.mesh)}
                }
                catch {if atlasFile != nil {throw LocalAtlas.Issue.terrain};throw error}
                profile=framed.airframe;originalClouds=true
            } else {flyby=nil}
            if let landmark {
                let prompt=NSAlert()
                prompt.messageText="Fly over "+landmark.label+"?"
                let source=worldInput==nil ? "Local elevation checked; no satellite imagery supplied." : "Local elevation and imagery checked."
                let altitude=Int(landmark.frame.altM.rounded())
                prompt.informativeText="\(landmark.region) · Formation view · \(landmark.frame.aircraft) · \(altitude) m\n"+source+"\nNo website is opened."
                prompt.addButton(withTitle:"Fly formation")
                prompt.addButton(withTitle:"Cancel")
                guard prompt.runModal() == .alertFirstButtonReturn else {NSApp.terminate(nil);return}
            }
            let chosenPhoto:FlightAlbum.Photo?
            if let id=photoID {
                guard let album,let terrain else {throw FlightAlbum.Issue.badFrame}
                let photo=try album.photo(id)
                let plan=try FlightAlbum.revisit(photo,anchor:terrain.anchor,mesh:terrain.mesh,aircraft:profile)
                profile=plan.aircraft
                chosenPhoto=photo
            } else {chosenPhoto=nil}
            guard (audioDirectory==nil && radioStation==nil && !internetRadio && !originalAudioUnlock) || enableAudio else {throw FlightAudioMetal.Issue.asset}
            if liveSourceSky && !FlightDaylightSkyMetal.admitsLive(hdr:renderingRequested==true,originalClouds:originalClouds==true) {
                throw NSError(domain:"Original sky radiance requires experimental HDR and the original cloud field.",code:3)
            }
            if (exteriorRain || wingSpill) && renderingRequested != true {throw NSError(domain:"Experimental rain and wing-light spill require experimental HDR.",code:3)}
            let harborScene:LocalHarbor?
            if let harborFile {
                guard let worldInput,localOcean,renderingRequested==true else {
                    throw NSError(domain:"Local harbor reflections require paired world surface, experimental ocean and HDR.",code:3)
                }
                harborScene=try LocalHarbor.read(harborFile,anchor:worldInput.anchor)
            } else {harborScene=nil}
            if waterReflections && (!localOcean || renderingRequested != true) {
                throw NSError(domain:"Ocean cloud reflections require experimental ocean and HDR.",code:3)
            }
            if (distantOcean || tropicalOverride != nil) && !localOcean {throw NSError(domain:"Ocean horizon and tropical overrides require --ocean-surface experimental.",code:3)}
            if localOcean && worldInitial==nil {throw NSError(domain:"Experimental ocean requires paired --world-surface elevation and imagery.",code:3)}
            if stormVisual && renderingRequested != true {throw CloudRenderGraph.Issue.layout}
            if renderingRequested==true {
                guard originalClouds != false else {throw CloudRenderGraph.Issue.layout}
                originalClouds=true
            }
            let sound=enableAudio ? try FlightAudioMetal(localAssets:audioDirectory,internetRadio:internetRadio,originalAudioUnlock:originalAudioUnlock) : nil
            if let cirrusAtlasDirectory {
                guard let airframeURL,profile != .heavy,materialOptics,controlRig,renderingRequested==true,
                      finishURL==nil,paintDirectory==nil,hangarURL==nil,hubRoot==nil
                else {throw NSError(domain:"--cirrus-flight-atlas requires a direct local SR22T, HDR, experimental optics and rig.",code:3)}
                let authored=try CirrusFlightAtlas(directory:cirrusAtlasDirectory)
                aircraft=try authored.prepare(HangarFinishes.read(airframeURL,cap:32*1024*1024))
                profile = .light
            } else if let paintDirectory,let airframeURL {
                guard profile == .heavy else {throw AirframeLiveFinish.Issue.material}
                let painted=try LocalAirlinerPaint.load(paintDirectory,file:airframeURL)
                aircraft=painted.0;airlinerPaint=painted.1
            } else if let airframeURL {
                let finish=try finishURL.map {try AircraftFinish.read($0,aircraft:profile ?? .light)}
                aircraft=try AirframeMesh.read(file:airframeURL,finish:finish,optics:materialOptics)
                if finish != nil,aircraft?.appliedFinishAccents==0 {throw AircraftFinish.Issue.unbound}
            } else if finishURL != nil {throw AircraftFinish.Issue.unbound}
            if let clip=airframeClip,aircraft?.pose(clip:clip,seconds:0)==nil {throw AirframeMesh.Issue.geometry}
            if airbusPlate != nil && (!materialOptics || profile != .heavy || aircraft==nil || hangarURL != nil) {
                throw NSError(domain:"--a350-plate requires an experimental A350 with an explicit local airframe and no Hangar switching.",code:3)
            }
            if airbusSelfShadowOptics && !airbusExteriorOptics {throw AirframeMesh.Issue.geometry}
            if airbusExteriorOptics {
                guard materialOptics,controlRig,let aircraft,
                      (profile == .heavy ? aircraft.admitsSwitch(to:.heavy,optics:true):hangarURL != nil) else {
                    throw NSError(domain:"Experimental exterior optics require the actual A350, or an admitted local fleet, with rig and material optics enabled.",code:3)
                }
            }
            if materialOptics && (aircraft==nil || !controlRig) {
                throw NSError(domain:"Experimental material optics require a local aircraft and --airframe-rig enabled.",code:3)
            }
            if controlRig {
                guard airframeClip==nil,let aircraft else {throw AirframeMesh.Issue.geometry}
                guard !aircraft.rigCoverage(profile ?? .light).bound.isEmpty else {
                    throw NSError(domain:"No compatible source aircraft control nodes. Use --inspect-airframe-rig to see missing nodes.",code:9)
                }
            }
            if nasaNight && (terrain==nil || localOcean || waterReflections || harborFile != nil) {
                throw NSError(domain:"NASA night overlay requires anchored terrain and the ordinary terrain renderer.",code:3)
            }
            if cityReflections && (worldInput?.hasLocalVectors != true || !localOcean || renderingRequested != true ||
                                   harborFile != nil || cascades != nil || !localOcean) {
                throw NSError(domain:"Experimental city reflections require local vector terrain, experimental ocean and HDR, without a custom harbor.",code:3)
            }
            if packedDEM && (rollingAtlasFolder==nil || !clipmap) {throw TerrainBaseAtlas.Issue.layout}
            let photoSource:AlpinePhotoAtlas?,sourcePhoto:RollingAtlasSource.Staged<TerrainBaseAtlasMetal.Texture>?
            if let alpinePhotoDirectory {
                guard let cascades,let revision=cascadeRevision,rollingCascade?.sealedCohesive==true
                else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
                let windows=movingAlpineDetail ? try await AlpineMovingDetail.plan().windows:[]
                let input=try AlpinePhotoAtlas(alpinePhotoDirectory,revision:revision,rings:cascades,moving:windows)
                sourcePhoto=try await input.stageGPU(cascades,device:gpu)
                photoSource=input
            } else {photoSource=nil;sourcePhoto=nil}
            let alpineMappedSurface:AlpineMappedSurfaceTexture?
            if let alpineSurfaceDirectory {
                guard let rev=cascadeRevision else {throw AlpineMappedSurface.Issue.invalid}
                alpineMappedSurface=try AlpineMappedSurfaceTexture(AlpineMappedSurface(alpineSurfaceDirectory,revision:rev),device:gpu)
            } else {alpineMappedSurface=nil}
            let alpineNightLights:AlpineNightTexture?
            if let alpineNightDirectory {
                guard let rev=cascadeRevision,alpineMappedSurface != nil || alpineUnmappedNight
                else {throw AlpineNightLights.Issue.local}
                alpineNightLights=try AlpineNightTexture(AlpineNightLights(alpineNightDirectory,revision:rev),device:gpu)
            } else {alpineNightLights=nil}
            let denseSource:AlpineDenseRelief.Archive?,denseRelief:RollingAtlasSource.Staged<AlpineDenseTexture>?
            if let alpineDenseDirectory {
                guard let cascades,let revision=cascadeRevision,rollingCascade?.sealedCohesive==true
                else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
                let input=try await AlpineDenseRelief.Archive.open(alpineDenseDirectory,revision:revision,
                    initial:cascades,moving:movingAlpineDetail,materialNormals:sourceAlpineLand)
                denseRelief=try await AlpineDenseTexture.stage(input,rings:cascades,device:gpu)
                denseSource=input
            } else {denseSource=nil;denseRelief=nil}
            let atlasSource:RollingAtlasSource?,startingAtlas:RollingAtlasSource.Staged<TerrainBaseAtlasMetal.Texture>?
            if let rollingAtlasFolder {
                guard terrainBiome,renderingRequested==true,cascadeMotion,
                      baseAtlasFile==nil,midAtlasFile==nil,detailAtlasFile==nil,outerDEMFile==nil,
                      let cascades else {throw TerrainBaseAtlas.Issue.layout}
                let input=try RollingAtlasSource(rollingAtlasFolder,revision:cascadeRevision)
                startingAtlas=try await TerrainBaseAtlasMetal.stage(input,rings:cascades,device:gpu,packedDEM:packedDEM,adaptive:adaptiveCascades)
                atlasSource=input
            } else {atlasSource=nil;startingAtlas=nil}
            let baseAtlas=try baseAtlasFile.map { file in
                guard terrainBiome,let cascades,TerrainBaseAtlas.matches(span:cascades.far.span,moving:cascadeMotion)
                else {throw TerrainBaseAtlas.Issue.layout}
                return try TerrainBaseAtlas.read(file)
            }
            let fineAtlases:(mid:Data,detail:Data)?
            if midAtlasFile != nil || detailAtlasFile != nil {
                guard baseAtlas != nil,renderingRequested==true,let midAtlasFile,let detailAtlasFile,
                      let mid=cascades?.mid,let detail=cascades?.detail,
                      TerrainFineAtlas.matches(mid:mid.span,detail:detail.span,moving:cascadeMotion)
                else {throw TerrainBaseAtlas.Issue.layout}
                fineAtlases=try TerrainFineAtlas.read(mid:midAtlasFile,detail:detailAtlasFile)
            } else {fineAtlases=nil}
            let outerDEM=try outerDEMFile.map { file in
                guard baseAtlas != nil,clipmap,renderingRequested==true else {throw TerrainBaseAtlas.Issue.layout}
                return try TerrainOuterSkirt.load(file)
            }
            if hydrothermal && (!terrainBiome || (worldDirectory==nil && cascadeDirectory==nil)) {
                throw NSError(domain:"Experimental thermal basin requires biome HDR and paired, caller-supplied local terrain imagery.",code:3)
            }
            if terrainBiome && (renderingRequested != true || worldInitial==nil || localOcean || cityReflections) {
                throw NSError(domain:"Experimental biome materials require HDR and admitted local land imagery; ocean variants are not yet supported.",code:3)
            }
            if terrainHorizonShadows && (renderingRequested != true || cascades==nil) {throw CloudRenderGraph.Issue.layout}
            if cloudSurfaceShadows && renderingRequested != true {throw CloudRenderGraph.Issue.layout}
            if photoFacades && (worldDirectory==nil || worldInput?.hasLocalVectors != true || worldInitial==nil ||
                               renderingRequested != true || localOcean || cascades != nil) {
                throw NSError(domain:"Experimental city facades require an admitted local vector surface and HDR, without curved ocean or cascades.",code:3)
            }
            if cityShadows && (worldInput?.hasLocalVectors != true || localOcean || cascades != nil) {
                throw NSError(domain:"Experimental city shadows require a local vector surface without experimental curved ocean or terrain cascades.",code:3)
            }
            if liveGeographicWeather && (renderingRequested != true || originalClouds != true ||
                                        worldDirectory==nil || worldInitial==nil || worldInput?.acceptsFramingWindow != true) {
                throw NSError(domain:"Original Flyby cloud phase requires HDR, the original cloud field and a local paired world.",code:3)
            }
            let alpineAtmosphere=(liveSourceDisplay || liveCloudCamera || liveCloudTurrets) &&
                SourceAlpineEntry.admitsLivePhase(entry:sourceAlpine,rings:cascades,
                    surface:worldInitial,sealed:rollingCascade?.sealedCohesive==true,clipmap:clipmap)
            guard CloudCameraResponse.admitsLive(camera:liveCloudCamera,turrets:liveCloudTurrets,wisps:liveCockpitWisps,
                hdr:renderingRequested==true,originalClouds:originalClouds==true,geographic:liveGeographicWeather || alpineAtmosphere)
            else {
                throw NSError(domain:"Live original cloud response requires the admitted geographic cloud phase and HDR; cockpit wisps also require original camera response.",code:3)
            }
            if !FlightDisplayTransform.admitsLive(output:liveSourceDisplay,bloom:liveSourceBloom,hdr:renderingRequested==true,
                originalClouds:originalClouds==true,localPair:worldInput?.acceptsFramingWindow==true && worldInitial != nil,
                geographicWeather:liveGeographicWeather || mapzenCloudPhase || polarLaunch?.cloudPhase==true || alpineAtmosphere,
                mapzenPhase:mapzenCloudPhase && stream != nil && terrain != nil,
                polarPhase:polarLaunch?.cloudPhase==true && polarLaunch?.chart != nil && worldInitial != nil,alpinePhase:alpineAtmosphere) {
                throw NSError(domain:"Live original color requires original-cloud HDR and an admitted local, Mapzen, Alpine or polar phase; bloom also requires original color.",code:3)
            }
            let admittedAlpineAerial=liveTerrainAerial && sourceAlpineLand && sealedAlpineSource &&
                TerrainAerialMetal.admitsSourceAlpine(
                    phase:SourceAlpineEntry.admitsLivePhase(entry:sourceAlpine,rings:cascades,surface:worldInitial,
                        sealed:rollingCascade?.sealedCohesive==true,clipmap:clipmap),
                    material:sourceAlpineLand,dense:denseRelief != nil,photo:sourcePhoto != nil)
            if liveTerrainAerial && !TerrainAerialMetal.admitsLive(hdr:renderingRequested==true,originalClouds:originalClouds==true,
                localPair:worldDirectory != nil && worldInput?.acceptsFramingWindow==true && worldInitial != nil,
                proceduralHorizon:distantOcean,
                fixedCascade:TerrainAerialMetal.admitsFixedCascade(farPair:cascadeDirectory != nil && cascades != nil && worldInitial != nil,
                    midPair:cascades?.mid != nil,detailPair:cascades?.detail != nil,rolling:cascadeMotion,clipmap:clipmap),
                cohesiveCascade:TerrainAerialMetal.admitsCohesiveCascade(farPair:cascadeDirectory != nil && cascades != nil && worldInitial != nil,
                    midPair:cascades?.mid?.opacity==1,detailPair:cascades?.detail?.opacity==1,
                    sealedRolling:cascadeMotion && cascadeCohesion && rollingCascade?.sealedCohesive==true,clipmap:clipmap),
                analyticPolar:TerrainAerialMetal.admitsAnalyticPolar(known:polarWide != nil,clipmap:polarWide != nil,
                    far:worldInitial?.mesh.count,mid:cascades?.mid?.mesh.count,detail:cascades?.detail?.mesh.count),
                mapzenElevation:TerrainAerialMetal.admitsMapzen(curved:mapzenCurvature,
                    measured:mapzenOrigin != nil && terrain != nil,stream:stream != nil,
                    otherSource:worldInitial != nil || worldInput != nil || cascades != nil || nasaNight),
                sourceAlpine:admittedAlpineAerial) {
                throw NSError(domain:"Original terrain haze requires original-cloud HDR and a supported local pair, complete terrain tiers or curved elevation-only Mapzen, without a procedural horizon.",code:3)
            }
            if liveCityAerial && !TerrainAerialMetal.admitsCity(liveAerial:liveTerrainAerial,
                localVectors:worldInput?.hasLocalVectors==true,hasBuildings:worldInitial?.buildings.isEmpty==false,
                drawsBuildings:!localOcean || cityReflections) {
                throw NSError(domain:"Original city haze requires original terrain haze and a visible admitted local building surface.",code:3)
            }
            let admittedPairedLand=LivePairedTerrainNormalMetal.admitsLaunch(hdr:renderingRequested==true,
                originalClouds:originalClouds==true,localPair:worldDirectory != nil &&
                    worldInput?.acceptsFramingWindow==true && worldInitial != nil,
                otherTerrainShader:distantOcean || waterReflections || terrainBiome || cascades != nil ||
                    clipmap || harborScene != nil || cityReflections)
            if livePairedNormals && !admittedPairedLand {
                throw NSError(domain:"Original land normals require original-cloud HDR and regular paired local terrain.",code:3)
            }
            if livePairedLand && !LivePairedLandLightingMetal.admitsLaunch(pairedNormals:admittedPairedLand,
                classifiedPair:worldInput?.hasWaterCoverage==true,originalOcean:localOcean) {
                throw NSError(domain:"Original elevated land light requires regular paired local classified terrain and experimental ocean/HDR.",code:3)
            }
            if livePhotoMips && !livePairedLand {
                throw NSError(domain:"Original photography filter requires --terrain-land-light original-browser on a regular classified local pair.",code:3)
            }
            if tierGeometricBump && !TerrainBiomeMetal.admitsGeometricBump(fixed:fixedTerrainNormals,rolling:rollingTerrainNormals) {
                throw NSError(domain:"Original triangle bump requires exactly one admitted source-normal terrain tier path.",code:3)
            }
            if (fixedPhotoMips || fixedTerrainNormals) && !TerrainImageTapsMetal.admitsFixedSampling(hdr:renderingRequested==true,sourceClouds:originalClouds==true,
                biome:terrainBiome,far:worldInitial?.mesh.count,mid:cascades?.mid?.mesh.count,detail:cascades?.detail?.mesh.count,
                otherSource:cascadeDirectory==nil || cascadeMotion || clipmap || packedDEM || localOcean || waterReflections ||
                    baseAtlas != nil || fineAtlases != nil || startingAtlas != nil) {
                throw NSError(domain:"Original fixed terrain normals or filtering require original-cloud HDR, terrain biome and complete fixed local 129 or 257 pairs without a packed atlas.",code:3)
            }
            if (rollingTerrainNormals || rollingPhotoMips) && (fixedPhotoMips || fixedTerrainNormals || cascadeDirectory==nil ||
                rollingCascade?.sealedCohesive != true || cascadeProgressive ||
                cascades?.mid?.opacity != 1 || cascades?.detail?.opacity != 1 ||
                !TerrainImageTapsMetal.admitsFixedSampling(hdr:renderingRequested==true,sourceClouds:originalClouds==true,
                    biome:terrainBiome,far:worldInitial?.mesh.count,mid:cascades?.mid?.mesh.count,detail:cascades?.detail?.mesh.count,
                    otherSource:clipmap || packedDEM || localOcean || waterReflections || baseAtlas != nil ||
                        fineAtlases != nil || startingAtlas != nil || atlasSource != nil)) {
                throw NSError(domain:"Original rolling normals or filtering require complete sealed cohesive local terrain in original-cloud HDR with terrain biome.",code:3)
            }
            if sourceCloudVolumeKey && !CloudVolumeKey.admits(hdr:renderingRequested==true,originalClouds:originalClouds==true,
                frozen:flyby != nil,sharedPreviewCache:(cloudSurfaceShadows && !livePairedWaterSun && !alpineWaterClouds) || waterReflections) {
                throw NSError(domain:"Original cloud moon key requires live original-cloud HDR without the solar-only surface cache receivers.",code:3)
            }
            if sourceCloudHistory && !LiveCloudHistoryConditions.admits(hdr:renderingRequested==true,
                sourceClouds:originalClouds==true,interactive:true) {
                throw NSError(domain:"Original cloud history conditions require original-cloud HDR.",code:3)
            }
            if originalOceanPhase && !LiveOceanPhaseMetal.admits(hdr:renderingRequested==true,
                paired:worldDirectory != nil && worldInput?.acceptsFramingWindow==true && worldInitial != nil,
                rebased:pairedRebase,localOcean:localOcean,apron:distantOcean) {
                throw NSError(domain:"Original ocean phase requires rebased local paired HDR water, without a synthetic apron.",code:3)
            }
            let admittedPairedWater=LivePairedWaterReflectionMetal.admits(hdr:renderingRequested==true,
                sourceClouds:originalClouds==true,classifiedPair:worldDirectory != nil && worldInitial != nil &&
                    worldInput?.acceptsFramingWindow==true && worldInput?.hasWaterCoverage==true,
                localWater:localOcean,otherMaterial:distantOcean || waterReflections || terrainBiome ||
                    cascades != nil || clipmap || harborScene != nil || cityReflections)
            if livePairedWaterReflection && !admittedPairedWater {
                throw NSError(domain:"Original reflections require classified local paired HDR ocean and the regular land material.",code:3)
            }
            if livePairedWaterSun && !LivePairedWaterSunMetal.admits(pairedWater:admittedPairedWater,
                cloudReceiver:cloudSurfaceShadows) {
                throw NSError(domain:"Original water cloud sunlight requires regular classified local HDR water and --cloud-surface-shadows experimental.",code:3)
            }
            if livePairedWetTerrainSun && !admittedPairedWater {
                throw NSError(domain:"Original water terrain sunlight requires regular classified local paired HDR ocean.",code:3)
            }
            if livePairedWaterFlash && !LivePairedWaterFlashMetal.admits(classifiedPair:admittedPairedWater,storm:stormVisual) {
                throw NSError(domain:"Original water lightning requires regular classified local paired HDR ocean and --storm-lightning experimental.",code:3)
            }
            if livePairedLandFlash && !LivePairedLandFlashMetal.admits(admittedLand:livePairedLand,storm:stormVisual) {
                throw NSError(domain:"Original land lightning requires the original elevated land light and --storm-lightning experimental.",code:3)
            }
            // Use the accepted post-Atlas/local opening tuple, and never open the optional
            // supplement for a legacy or controlled launch.
            let strictDry:StrictOfflineDryMaterial?
            if offlineRenderer == .strictHDR,let folder=worldDirectory,let source=worldInput,let opening=worldInitial {
                strictDry=StrictOfflineDryMaterial.load(folder,anchor:source.anchor,snapshot:opening)
            } else {strictDry=nil}
            let strictOpeningPhoto:StrictDryOpeningPhoto?
            if let rgb=strictOpeningRGB,let dry=strictDry,let input=worldInput,let snapshot=worldInitial {
                strictOpeningPhoto=StrictDryOpeningPhoto(rgb,dry,stream:input.stream,anchor:input.anchor,snapshot:snapshot)
            } else {strictOpeningPhoto=nil}
            // The one shot CPU upload does not retain the source tile catalog.
            strictOpeningRGB=nil
            let view = try FlightView(gpu:gpu,terrain:terrain,aircraft:aircraft,profile:profile ?? .light,
                useOriginalClouds:originalClouds ?? false,terrainStream:stream,album:album,openingFlyby:flyby,flightSound:sound,experimentalHDR:renderingRequested ?? false,airframeClip:airframeClip,controlRig:controlRig,worldInput:worldInput,worldInitial:worldInitial,
                stormVisual:stormVisual,reducedFlashes:reducedFlashes,localOcean:localOcean,distantOcean:distantOcean,tropicalOverride:tropicalOverride,waterReflections:waterReflections,harborScene:harborScene,exteriorRain:exteriorRain,wingSpill:wingSpill,materialOptics:materialOptics,airbusPlate:airbusPlate,terrainCascade:cascades,rollingCascade:rollingCascade,adaptiveCascades:adaptiveCascades,clipmap:clipmap || polarWide != nil || mapzenWidePolar,nasaNight:nasaNight,cityShadows:cityShadows,cityReflections:cityReflections,cloudSurfaceShadows:cloudSurfaceShadows,terrainHorizonShadows:terrainHorizonShadows,terrainBiome:terrainBiome,hydrothermal:hydrothermal,baseAtlas:baseAtlas,outerDEM:outerDEM,fineAtlases:fineAtlases,rollingAtlasSource:atlasSource,outputTransform:liveSourceDisplay ? .originalBrowser:.nativeLinear,sourceBloom:liveSourceBloom,startingAtlas:startingAtlas,rollingPackedDEM:packedDEM,sourceAlpineEntry:sourceAlpine,alpineDenseSource:denseSource,initialAlpineDense:denseRelief,alpinePhotoSource:photoSource,initialAlpinePhoto:sourcePhoto,sourceAlpineLand:sourceAlpineLand,alpineMappedSurface:alpineMappedSurface,alpineWaterClouds:alpineWaterClouds,alpineNightLights:alpineNightLights,alpineNightWater:alpineNightWater,alpineInferredWater:alpineInferredWater,alpineUnmappedNight:alpineUnmappedNight,airlinerPaint:airlinerPaint,photoFacades:photoFacades,airbusExteriorOptics:airbusExteriorOptics,airbusSelfShadowOptics:airbusSelfShadowOptics,sourceTerrainAerial:liveTerrainAerial,liveSourceSky:liveSourceSky,liveTerrainAerial:liveTerrainAerial,polarArcticWater:polarLaunch?.water==true,polarAerial:polarLaunch?.aerial==true,polarNormals:polarLaunch?.normals==true,polarTerrainSun:polarLaunch?.terrainSun==true,polarLandMaterial:polarLaunch?.landMaterial==true,polarDetailProfile:polarLaunch?.detailProfile==true,polarWaterClouds:polarLaunch?.waterClouds==true,startingPolarPackedMid:initialPackedPolarMid,startingPolarPackedDetail:initialPackedPolarDetail,startingPolarPackedFar:initialPackedPolarFar,sourcePackedPolarWater:polarLaunch?.packedWater==true,liveGeographicWeather:liveGeographicWeather,standalonePolarCloudChart:polarLaunch?.cloudPhase==true ? polarLaunch?.chart:nil,mapzenCloudBoundary:mapzenCloudPhase ? mapzenPolarBoundary:nil,mapzenCurvature:mapzenCurvature,mapzenWidePolar:mapzenWidePolar,mapzenCapWater:mapzenCapWater,liveSourceDisplay:liveSourceDisplay,liveCloudTurrets:liveCloudTurrets,liveCloudCamera:liveCloudCamera,liveCockpitWisps:liveCockpitWisps,livePairedNormals:livePairedNormals,livePairedLand:livePairedLand,sourceCloudHistory:sourceCloudHistory,originalOceanPhase:originalOceanPhase,livePairedWaterReflection:livePairedWaterReflection,livePairedWaterSun:livePairedWaterSun,livePairedWetTerrainSun:livePairedWetTerrainSun,livePhotoMips:livePhotoMips,livePairedWaterFlash:livePairedWaterFlash,sourceCloudVolumeKey:sourceCloudVolumeKey,liveCityAerial:liveCityAerial,fixedPhotoMips:fixedPhotoMips,livePairedLandFlash:livePairedLandFlash,fixedTerrainNormals:fixedTerrainNormals,rollingTerrainNormals:rollingTerrainNormals,rollingPhotoMips:rollingPhotoMips,tierGeometricBump:tierGeometricBump,strictOpeningPhotoInput:strictOpeningPhoto,
                strictDryInput:strictDry,retainStrictCameraExposure:offlineRenderer == .strictHDR)
            if offlineRenderer == .strictHDR {try view.requireStrictOfflineRenderer()}
            view.proceduralPole=polar;view.poleChart=polarLaunch?.chart;view.poleRebase=polarLaunch?.rebase==true
            if let polarWide {try view.enablePolarCoverage(polarWide)}
            view.mapzenDiskCache=streamInput?.diskCache
            if mapzenRebase {try view.enableMapzenRebase()}
            if pairedRebase {try view.enablePairedRebase()}
            view.flightAtlas=launchAtlas;view.flightAtlasState=atlasState;view.atlasCatalogs=launchAtlasCatalogs
            if let initialAtlasLabel {view.setInitialLocation(initialAtlasLabel,destinationID:initialAtlasID)}
            if mapzenOrigin != nil || esriImagery != nil {view.enableMapzenCredits()}
            if mapzenPolarBoundary.enabled {view.enableMapzenPolarEdge(mapzenPolarBoundary,samples:initialPolarSamples)}
            if mapzenPolarChart,let mapzenOrigin {view.enableMapzenPolarChart(north:mapzenOrigin.x>0)}
            if let esriImagery {view.enableImageryCredits(esriImagery.attribution)}
            if nasaNight || alpineNightLights != nil {view.enableNASACredits(mapzen:mapzenOrigin != nil)}
            view.flybyShareBase=flybyShareBase
            if let hangarURL {view.flightHangar=try LocalHangar(root:hangarURL,useFleetPaint:fleetLaunch);view.flightHangarState=hangarState}
            let ordinarySupport=supplied.isEmpty && handlingURL==nil ?
                FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask).first:nil
            let handlingLocation=FlightHandlingLocation.choose(supplied:supplied,explicit:handlingURL,applicationSupport:ordinarySupport)
            view.handlingLocation=handlingLocation
            view.handling=try handlingLocation.load()
            if offlineRenderer == .strictHDR {
                view.renderQuality=FlightQuality.Preference.controllerForStrictInteractiveOffline(view.handling.quality)
            } else {
                view.renderQuality=FlightQuality.Preference.controllerForLaunch(view.handling.quality,
                    supplied:supplied,explicitHandling:handlingURL != nil)
            }
            if let courseConfiguration {
                guard terrain != nil,chosenPhoto == nil else {throw TimedCourse.Issue.invalid}
                try view.startCourse(courseConfiguration)
            }
            if let chosenPhoto,!view.revisit(chosenPhoto) {throw FlightAlbum.Issue.badFrame}
            if let radioStation,let sound {view.showRadio(sound.selectStation(radioStation))}
            if let hangarState,let hangarChoice {
                var saved=try HangarFinishes.load(hangarState)
                try saved.saveFinish(hangarChoice.finish,for:hangarChoice.aircraft)
                try saved.save(hangarState)
            }
            // An uncovered or canceled choice must not appear as a visit.
            if let pendingRecent,let atlasState {
                var updated=try AtlasPreferences.load(atlasState)
                updated.remember(pendingRecent)
                try updated.write(atlasState)
            }
            let win = NSWindow(contentRect:NSRect(x:0,y:0,width:1000,height:650),
                               styleMask:[.titled,.closable,.resizable,.miniaturizable],
                               backing:.buffered,defer:false)
            win.title=terrain?.region.map { "Tailfin Metal · "+$0.label } ?? (stream != nil ? "Tailfin Metal · Rolling local terrain" :
                (terrain == nil ? "Tailfin Metal · Procedural development scene" : "Tailfin Metal · Local elevation tiles"))
            if esriImagery != nil {win.title="Tailfin Metal · Esri World Imagery"}
            if let polar {win.title="Tailfin Metal · Procedural "+polar.title}
            win.contentView = view
            win.center()
            win.makeKeyAndOrderFront(nil)
            win.makeFirstResponder(view)
            window = win
            NSApp.activate(ignoringOtherApps:true)
        } catch {
            if CommandLine.arguments.contains("--capture-framed-once") ||
                ["--capture-scenery-once","--capture-framed-motion","--record-showcase-experimental","--record-showcase-director-experimental"].contains(CommandLine.arguments.dropFirst().first ?? "") {
                FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)
            }
            NSAlert(error:error).runModal()
            NSApp.terminate(nil)
        }
    }
    private func openSceneryInput(_ input:SceneryCapture,gpu:MTLDevice)throws {
        let folder=input.output.deletingLastPathComponent()
        guard gpu.supportsFamily(.apple7),gpu.registryID != 0,
              (try folder.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity ?? 0)>=SceneryCapture.minimumFree else {
            throw FramedCapture.Issue("Scenery still requires physical Apple Silicon Metal and its bounded disk reservation.")
        }
        let terrain=OfflineTerrain.SceneData(anchor:input.start.anchor,mesh:input.pair.mesh,
            spawn:.zero,yaw:0,route:[],region:nil)
        let view=try FlightView(gpu:gpu,terrain:terrain,aircraft:nil,profile:.light,useOriginalClouds:true,
            openingFlyby:input.start,experimentalHDR:true,worldInitial:input.pair,localOcean:true,
            cloudSurfaceShadows:input.goldenLight?.directSun==true,
            outputTransform:.originalBrowser,sourceBloom:true,sourceTerrainAerial:input.haze,
            sourceOceanTerrainSun:input.wetSun,pairedPhotoRaster:input.photo,scenery:input)
        let win=NSWindow(contentRect:NSRect(x:0,y:0,width:1000,height:650),styleMask:[.titled],backing:.buffered,defer:false)
        win.title="Tailfin Metal · Private scenery still"
        win.ignoresMouseEvents=true
        view.isPaused=true;win.contentView=view
        try view.beginScenery()
        win.center();win.makeKeyAndOrderFront(nil);window=win
        view.isPaused=false
        NSApp.activate(ignoringOtherApps:true)
    }

    private func openFramedCapture(_ args:[String],gpu:MTLDevice) async throws {
        try openFramedInput(await FramedCapture.prepare(args),gpu:gpu)
    }
    private func openFramedInput(_ input:FramedCapture,gpu:MTLDevice,motion:FramedMotion?=nil) throws {
        let start=input.view
        if let motion {
            guard gpu.supportsFamily(.apple7),gpu.registryID != 0 else {
                throw FramedCapture.Issue("Framed motion needs a supported physical Apple Silicon Metal GPU.")
            }
            let parent=input.albumFolder.deletingLastPathComponent()
            let free=try parent.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity ?? 0
            guard free >= motion.mode.minimumFree else {
                throw FramedCapture.Issue("Insufficient space for the bounded private motion output.")
            }
            try FileManager.default.createDirectory(at:input.albumFolder,withIntermediateDirectories:false,
                                                    attributes:[.posixPermissions:0o700])
        }
        let terrain=OfflineTerrain.SceneData(anchor:start.anchor,mesh:input.pair.mesh,
            spawn:SIMD2(start.position.x,start.position.z),yaw:start.yaw,route:[],region:nil)
        let album=try FlightAlbum(directory:input.albumFolder)
        // A sealed detail snapshot, not a live stream: do not replace the
        // checked pair or shift the base-resolved landmark during warmup.
        let view=try FlightView(gpu:gpu,terrain:terrain,aircraft:input.model,profile:input.frame.airframe,
            useOriginalClouds:true,album:album,openingFlyby:start,experimentalHDR:true,controlRig:true,
            worldInitial:input.pair,localOcean:input.ocean,distantOcean:input.horizonSegments>0,materialOptics:true,
            outputTransform:input.outputTransform,sourceBloom:input.sourceBloom,airlinerPaint:input.paint,
            airbusExteriorOptics:input.airbusExterior,airbusSelfShadowOptics:input.airbusSelfShadow,sourceTerrainAerial:input.sourceTerrainAerial,
            sourceOceanTerrainSun:input.sourceOceanTerrainSun,pairedPhotoRaster:input.photoRaster)
        let win=NSWindow(contentRect:NSRect(x:0,y:0,width:1000,height:650),styleMask:[.titled],backing:.buffered,defer:false)
        win.title=motion == nil ? "Tailfin Metal · Framed flight":"Tailfin Metal · Private motion capture"
        if motion != nil {view.isPaused=true}
        win.ignoresMouseEvents=true
        win.contentView=view
        try view.beginFramedCapture(classifiedWater:input.classifiedWater,horizonSegments:input.horizonSegments,
                                    phase:input.cloudPhase,drawable:input.drawable,motion:motion)
        win.center();win.makeKeyAndOrderFront(nil);window=win
        if motion != nil {view.isPaused=false}
        NSApp.activate(ignoringOtherApps:true)
    }
    private func openShowcase(_ args:[String],gpu:MTLDevice) async throws {
        guard (9...41).contains(args.count),let fps=Double(args[6]),let width=Int(args[7]),let height=Int(args[8])
        else {throw ShowcaseExportPolicy.Issue.invalid}
        let destination=URL(fileURLWithPath:args[5])
        let plan=try ShowcasePlan.read(URL(fileURLWithPath:args[1]),fps:fps)
        let catalog=try LocalAtlas(file:URL(fileURLWithPath:args[2]))
        let input=try LocalSurfaceInput.open(URL(fileURLWithPath:args[3],isDirectory:true))
        let director=args[0]=="--record-showcase-director-experimental"
        let rendering=try ShowcaseRendering(options:args.dropFirst(9),director:director)
        let policy=try ShowcaseExportPolicy(fps:plan.fps,frames:plan.total,width:width,height:height,raster:rendering.raster)
        let bloom=rendering.sourceBloom ? FlightBloomPlan(width:width,height:height):nil
        guard !rendering.sourceBloom || bloom != nil else {throw ShowcaseExportPolicy.Issue.invalid}
        let archive=rendering.archive
        let take:ShowcasePreflight.Take
        if director {
            guard let archive else {throw ShowcasePlan.Issue.detail}
            take=try await DirectedShowcase.prepare(plan:plan,catalog:catalog,archives:archive,sourcePhase:rendering.sourcePhase,sourceNightLights:rendering.sourceNightLights,sourceCityShadowFocus:rendering.sourceCityShadowFocus,sourceCityShrink:rendering.sourceCityShrink,sourceCityGround:rendering.sourceCityGround,sourceHarborWetGate:rendering.sourceHarborWetGate,sourceCityPriority:rendering.sourceCityPriority,sourceCityRoofPlant:rendering.sourceCityRoofPlant,sourceCityManhattan:rendering.sourceCityManhattan,sourceCityManhattanMaterial:rendering.sourceCityManhattanMaterial,sourceCityBrooklyn:rendering.sourceCityBrooklyn,sourceCityBridges:rendering.sourceCityBridges,sourceCityMonuments:rendering.sourceCityMonuments,sourceCityAuthoredMaterial:rendering.sourceCityAuthoredMaterial)
        } else {
            take=try await ShowcasePreflight.prepare(plan:plan,catalog:catalog,input:input,archive:archive)
        }
        if rendering.sourceCamera {try take.validateCameraStartup()}
        if let cloudShadow=rendering.cloudShadow {try take.validateCloudShadow(cloudShadow)}
        if rendering.sourceGeometricBump {try take.validatePackedGeometricBump()}
        if rendering.sourceSpectralWater {try take.validateSpectralWater()}
        let cityAerial=try rendering.sourceCityAerial ? take.cityAerialVertices():nil
        let cityIrradiance=try rendering.sourceCityIrradiance ? take.cityIrradianceVertices():nil
        let cityRoof=try rendering.sourceCityRoofPhoto ? take.cityRoofVertices():nil
        let cityStreet=try rendering.sourceCityStreet ? take.cityStreetVertices():nil
        let harborWet=try rendering.sourceHarborWetGate ? take.harborWetTiles():nil
        let harborIrradiance=try rendering.sourceHarborIrradiance ? take.harborIrradianceVertices():nil
        let harborPhoto=try rendering.sourceHarborPhotography ? take.harborPhotoVertices():nil
        let harborSolar=try rendering.sourceHarborSolar ? take.harborSolarVertices():nil
        let harborAerial=try rendering.sourceHarborAerial ? take.harborAerialVertices():nil
        let harborCloud=try rendering.sourceHarborCloud ? take.harborCloudVertices():nil
        let cityCurvature=try rendering.sourceCityCurvature ? take.cityCurvatureVertices():nil
        let cityFocus=try rendering.sourceCityShadowFocus ? take.cityShadowFocus():nil
        if rendering.sourceCityShadowCadence {try take.validateCityShadowCadence()}
        if rendering.sourceCityShrink {_=try take.cityShrink();_=try take.cityRestY()}
        if rendering.sourceCityGround {_=try take.cityGrounding()}
        if rendering.sourceCityPriority {_=try take.cityPriority()}
        if rendering.sourceCityRoofPlant {_=try take.cityRoofPlant()}
        if rendering.sourceCityManhattan {_=try take.cityManhattan()}
        if rendering.sourceCityManhattanMaterial {_=try take.cityManhattanMaterials()}
        if rendering.sourceCityBrooklyn {_=try take.cityBrooklyn()}
        if rendering.sourceCityBridges {_=try take.cityBridges()}
        if rendering.sourceCityMonuments {_=try take.cityMonuments()}
        if rendering.sourceCityAuthoredMaterial {_=try take.cityAuthoredMaterials()}
        let thermal=try rendering.sourceThermalBasin ? take.packedThermalBasin():nil
        let packed:RollingAtlasSource.Staged<TerrainBaseAtlasMetal.Texture>?
        if let coverage=take.capturedTerrain {
            try await coverage.ensure()
            let ready=try await TerrainBaseAtlasMetal.stage(coverage.source,rings:coverage.rings,device:gpu,
                                                            packedDEM:true,captureSpan:coverage.plan.profile.window)
            guard ready.matches(coverage.rings,captureSpan:coverage.plan.profile.window) else {throw ShowcasePlan.Issue.detail}
            try await coverage.ensure()
            packed=ready
        } else {packed=nil}
        let ancillary=try take.ancillary[0].map {try CaptureAncillaryMetal($0,device:gpu,anchor:take.start.anchor)}
        let aircraft=try AirframeMesh.read(file:URL(fileURLWithPath:args[4]),optics:rendering.optics)
        guard (packed != nil)==rendering.hdr else {throw ShowcaseRendering.Issue.archive}
        try rendering.validateBindings(model:aircraft,profile:take.aircraft)
        let start=take.start
        let terrain=OfflineTerrain.SceneData(anchor:start.anchor,mesh:take.surface.mesh,
            spawn:SIMD2(start.position.x,start.position.z),yaw:start.yaw,route:[],region:nil)
        let view=try FlightView(gpu:gpu,terrain:terrain,aircraft:aircraft,profile:take.aircraft,
            useOriginalClouds:true,openingFlyby:start,experimentalHDR:rendering.hdr,controlRig:rendering.rig,
            worldInitial:take.surface,materialOptics:rendering.optics,
            terrainCascade:take.capturedTerrain?.rings,clipmap:packed != nil,cloudSurfaceShadows:rendering.sourceCloudShadow,
            terrainBiome:packed != nil,
            outputTransform:rendering.sourceDisplay ? .originalBrowser:.nativeLinear,sourceBloom:rendering.sourceBloom,
            startingAtlas:packed,rollingPackedDEM:packed != nil,startingAncillary:ancillary,
            sourceTerrainAerial:rendering.sourceAerial,liveSourceSky:rendering.sourceSky,
            showcaseCamera:rendering.sourceCamera,sourcePackedTerrainSun:rendering.sourceTerrainSun,
            sourcePackedLandClimate:rendering.sourceLandClimate,sourcePackedGroundLight:rendering.sourceGroundLight,
            sourcePackedCloudShadow:rendering.sourceCloudShadow,
            sourcePackedLunarCloudShadow:rendering.sourceLunarCloudShadow,
            sourcePackedMappedCloudKey:rendering.sourceLunarCloudShadow && !take.ancillary.isEmpty,
            sourcePackedGeometricBump:rendering.sourceGeometricBump,sourcePackedThermal:thermal,
            sourceCoveredPrecipitation:rendering.sourceExteriorPrecipitation,sourcePackedSpectralWater:rendering.sourceSpectralWater,
            sourcePackedCityAerial:cityAerial,sourcePackedCityIrradiance:cityIrradiance,sourcePackedCityRoof:cityRoof,sourcePackedCityStreet:cityStreet,sourcePackedCityCustomMaterial:rendering.sourceCityCustomMaterial,sourcePackedHarborWet:harborWet,sourcePackedHarborIrradiance:harborIrradiance,sourcePackedHarborPhoto:harborPhoto,sourcePackedHarborSolar:harborSolar,sourcePackedHarborAerial:harborAerial,sourcePackedHarborCloud:harborCloud,sourcePackedCityCurvature:cityCurvature,sourcePackedCityFocus:cityFocus,sourcePackedCityShadowCadence:rendering.sourceCityShadowCadence)
        if packed != nil,!view.coveredShowcaseReady {throw ShowcasePlan.Issue.detail}
        try await take.capturedTerrain?.ensure()
        let writer=try ShowcaseVideoMetal(gpu:gpu,policy:policy,destination:destination,sourceExecutable:rendering.sourceEncoder,
                                          sourceFrame:rendering.sourceFrame,bloom:bloom) { [weak self] result in
            self?.showcaseView=nil
            switch result {
            case .success(let file):
                FileHandle.standardError.write(Data((rendering.summary(policy)+"\n").utf8))
                print(file.path);exit(0)
            case .failure(let error):
                FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)
            }
        }
        view.recordShowcase(take,writer:writer,policy:policy,sourceCamera:rendering.sourceCamera)
        let win=NSWindow(contentRect:NSRect(x:0,y:0,width:960,height:540),styleMask:[.titled,.closable],
                         backing:.buffered,defer:false)
        win.title="Tailfin Metal · Experimental local video export"
        win.delegate=self;win.contentView=view;win.center();win.makeKeyAndOrderFront(nil)
        window=win;showcaseView=view
        Task { @MainActor [weak writer] in
            while let writer {
                try? await Task.sleep(for:.seconds(1))
                writer.deadline()
            }
        }
        NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

if CommandLine.arguments == [CommandLine.arguments[0],"--check-metal-cloud-cache"] {
    do { print(try CloudCacheBakeMetal.selfCheck());exit(0) }
    catch { FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1) }
}

if CommandLine.arguments == [CommandLine.arguments[0],"--check-metal-cloud-pipeline"] {
    do { print(try CloudPipelineSmoke.run());exit(0) }
    catch { FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1) }
}

let app = NSApplication.shared
private let delegate = AppDelegate()
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()
#else
FileHandle.standardError.write(Data("TailfinMetal requires macOS and Metal. Use TailfinReplay for the portable core.\n".utf8))
#endif
