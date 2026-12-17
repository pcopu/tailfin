// Offline Alpine diagnostics stay isolated from the native renderer entry point.
import Foundation
import TailfinCore

enum AlpineCommands {
    static func run() async {
        if CommandLine.arguments.dropFirst().first=="--prepare-alpine-ancillary" {
            do {
                let args=CommandLine.arguments
                guard args.count==6,let kind=AlpineShelfPreparation.Kind(rawValue:args[5])
                else {throw AlpineShelfPreparation.Issue.source}
                let terrain=URL(fileURLWithPath:args[2],isDirectory:true)
                let raw=URL(fileURLWithPath:args[3],isDirectory:true)
                let output=URL(fileURLWithPath:args[4],isDirectory:true)
                let proof=try await AlpineShelfPreparation.prepare(terrain,source:raw,out:output,kind:kind)
                FileHandle.standardOutput.write(try JSONEncoder().encode(proof));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if ["--prepare-alpine-dense-dem","--prepare-alpine-moving-dense-dem"].contains(CommandLine.arguments.dropFirst().first ?? "") {
            do {
                let args=CommandLine.arguments
                guard args.count==4 else {throw SourceAlpineDenseDEM.Issue.unsafeOutput}
                let input=URL(fileURLWithPath:args[2],isDirectory:true),output=URL(fileURLWithPath:args[3],isDirectory:true)
                let moving=args[1]=="--prepare-alpine-moving-dense-dem" ? try await AlpineMovingDetail.plan().windows:[]
                let result=try SourceAlpineDenseDEM.prepare(input:input,output:output,moving:moving)
                FileHandle.standardOutput.write(try JSONEncoder().encode(result));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--plan-alpine-moving-detail" {
            do {
                guard CommandLine.arguments.count==2 else {throw SourceAlpineEntry.Issue.localCoverage}
                FileHandle.standardOutput.write(try JSONEncoder().encode(await AlpineMovingDetail.plan()));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--check-alpine-moving-detail" {
            do {
                let a=CommandLine.arguments
                guard a.count==3 || (a.count==4 && a[3]=="expect-missing-macro") else {throw SourceAlpineEntry.Issue.localCoverage}
                let folder=URL(fileURLWithPath:a[2],isDirectory:true)
                FileHandle.standardOutput.write(try JSONEncoder().encode(await AlpineMovingDetail.check(folder,missingMacro:a.count==4)));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--check-alpine-moving-source-color" {
            do {
                let args=CommandLine.arguments
                guard args.count==4 || (args.count==5 && args[4]=="expect-missing-first-detail")
                else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
                let folder=URL(fileURLWithPath:args[2],isDirectory:true)
                let local=try await LocalTerrainCascade.load(folder,cohesive:true,sourceAlpine:true,sealedAlpineSource:true)
                guard let revision=local.revision else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
                let windows=try await AlpineMovingDetail.plan().windows
                let source=try AlpinePhotoAtlas(URL(fileURLWithPath:args[3],isDirectory:true),revision:revision,rings:local.rings,moving:windows)
                let proof=try await source.checkMoving(initial:local,folder:folder,expectMissing:args.count==5)
                FileHandle.standardOutput.write(try JSONEncoder().encode(proof));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--check-alpine-source-color" {
            do {
                let args=CommandLine.arguments
                guard args.count==4 else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
                let folder=URL(fileURLWithPath:args[2],isDirectory:true)
                let local=try await LocalTerrainCascade.load(folder,cohesive:true,sourceAlpine:true,sealedAlpineSource:true)
                guard let revision=local.revision else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
                let source=try AlpinePhotoAtlas(URL(fileURLWithPath:args[3],isDirectory:true),revision:revision,rings:local.rings)
                let proof=try await source.check(rings:local.rings)
                FileHandle.standardOutput.write(try JSONEncoder().encode(proof));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--check-alpine-aerial" {
            do {
                let args=CommandLine.arguments
                guard args.count==3 else {throw SourceAlpineEntry.Issue.localCoverage}
                let stage=try await LocalTerrainCascade.load(URL(fileURLWithPath:args[2],isDirectory:true),
                    cohesive:true,sourceAlpine:true,sealedAlpineSource:true)
                let source=try SourceAlpineEntry(anchor:stage.anchor,rings:stage.rings)
                let rings=stage.rings,far=rings.far.surface
                let phase=SourceAlpineEntry.admitsLivePhase(entry:source,rings:rings,surface:far,
                    sealed:stage.sealedAlpineSource,clipmap:true)
                func gate(_ bits:Int)->Bool {
                    func b(_ i:Int)->Bool {bits & (1<<i) != 0}
                    return TerrainAerialMetal.admitsLive(hdr:b(4),originalClouds:b(5),localPair:false,
                        proceduralHorizon:b(6),sourceAlpine:TerrainAerialMetal.admitsSourceAlpine(
                            phase:phase && b(0),material:b(1),dense:b(2),photo:b(3)))
                }
                let counts=(0..<128).filter(gate)
                guard counts==[63],!TerrainAerialMetal.admitsCohesiveCascade(farPair:true,midPair:true,
                    detailPair:true,sealedRolling:true,clipmap:true),
                    let move=stage.anchor.rebase(at:SIMD2(40_000,-22_000)),let middle=rings.mid,
                    let partial=TerrainCascade.Ring(middle.surface,opacity:0.5)
                else {throw SourceAlpineEntry.Issue.localCoverage}
                let relief=try await RollingAtlasSource.stage(rings) {$0.tier}
                let photo=try await RollingAtlasSource.stage(rings) {$0.filename}
                var basis=TerrainRenderBasis()
                basis.shift(move)
                let shifted=try basis.convert(rings)
                let unrelated=try TerrainOriginRebase.convert(rings,origin:SIMD2(45_000,21_000),scale:1)
                let stale=try await RollingAtlasSource.stage(unrelated) {$0.filename}
                let partialRings=try TerrainCascade(far:rings.far,mid:partial,detail:rings.detail)
                guard AlpineDenseRelief.matchesAerial(relief:relief,photo:photo,rings:rings,basis:TerrainRenderBasis()),
                      AlpineDenseRelief.matchesAerial(relief:relief,photo:photo,rings:shifted,basis:basis),
                      !AlpineDenseRelief.matchesAerial(relief:relief,photo:stale,rings:shifted,basis:basis),
                      !AlpineDenseRelief.matchesAerial(relief:relief,photo:photo,rings:shifted,basis:TerrainRenderBasis()),
                      !AlpineDenseRelief.matchesAerial(relief:relief,photo:photo,rings:partialRings,basis:TerrainRenderBasis())
                else {throw RollingAtlasSource.Issue.stale}
                struct Report:Encodable {
                    let rendered=false,provider=false,phase=true,rebased=true
                    let cases=128,admitted=1,staleOrIncompleteRefused=3
                }
                FileHandle.standardOutput.write(try JSONEncoder().encode(Report()));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--check-alpine-unmapped-water" {
            do {
                guard CommandLine.arguments.count==2 else {throw AlpineMappedSurface.Issue.invalid}
                var options=0,enabled=0,untouched=0,cases=0,admitted=0,unmappedOptions=0,unmappedWetPasses=0
                for mask in 0..<32 {
                    func b(_ i:Int)->Bool {mask & (1<<i) != 0}
                    let result=AlpineMappedSurfaceMetal.admitsInference(requested:b(0),source:b(1),hdr:b(3),clouds:b(4))
                    guard result==(!b(0) || mask==27 || mask==31) else {throw AlpineMappedSurface.Issue.invalid}
                    if result && b(0) && !b(2) {
                        guard AlpineMappedSurfaceMetal.oceanControl(local:false,alpineShelf:false,inferred:true),
                              !AlpineMappedSurfaceMetal.oceanControl(local:false,alpineShelf:false)
                        else {throw AlpineMappedSurface.Issue.invalid}
                        unmappedOptions+=1
                        for i in 0..<4 {
                            if AlpineMappedSurfaceMetal.wetPass(mapReady:false,land:i&1 != 0,water:i&2 != 0) {
                                unmappedWetPasses+=1
                            }
                        }
                        guard unmappedWetPasses==0 else {throw AlpineMappedSurface.Issue.invalid}
                    }
                    options+=1
                    if result,b(0) {enabled+=1}
                    if result,!b(0) {untouched+=1}
                }
                let weights:[Float]=[0,0.9999,1,.nan]
                let base:[SIMD2<Float>]=[.init(0.5,0.5),.init(0.0005,0.9995),.init(0.9995,0.0005),
                    .init(0.00049,0.5),.init(0.5,0.99951),.init(.nan,0.5)]
                let middle:[SIMD2<Float>]=[.init(0.5,0.5),.init(0.0008,0.9992),.init(0.9992,0.0008),
                    .init(0.00079,0.5),.init(0.5,0.99921),.init(0.5,.nan)]
                for state in 0..<8 {for far in weights {for mid in weights {
                    for (i,a) in base.enumerated() {for (j,b) in middle.enumerated() {
                        let active=AlpineMappedSurfaceMetal.supportsInference(pair:state&1 != 0,apron:state&2 != 0,
                            land:state&4 != 0,far:far,mid:mid,farUV:a,midUV:b)
                        guard active==(state==5 && far==1 && mid==1 && i<3 && j<3)
                        else {throw AlpineMappedSurface.Issue.invalid}
                        cases+=1;if active {admitted+=1}
                    }}
                }}}
                struct Report:Encodable {
                    let rendered=false,provider=false,options,enabled,untouched,cases,admitted,unmappedOptions,unmappedWetPasses:Int
                }
                FileHandle.standardOutput.write(try JSONEncoder().encode(
                    Report(options:options,enabled:enabled,untouched:untouched,cases:cases,admitted:admitted,
                        unmappedOptions:unmappedOptions,unmappedWetPasses:unmappedWetPasses)));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--check-alpine-water-layers" {
            do {
                guard CommandLine.arguments.count==2 else {throw AlpineMappedSurface.Issue.invalid}
                struct Row:Encodable {let local,shelf,map,land,water,control,wetPass:Bool}
                var rows=[Row]()
                for mask in 0..<32 {
                    func bit(_ i:Int)->Bool {mask & (1<<i) != 0}
                    var layers=FlightLayers()
                    let control=AlpineMappedSurfaceMetal.oceanControl(local:bit(0),alpineShelf:bit(1))
                    _=layers.set(.terrain,visible:bit(3))
                    if control {_=layers.set(.ocean,visible:bit(4))}
                    let wetPass=AlpineMappedSurfaceMetal.wetPass(mapReady:bit(1) && bit(2),
                        land:layers.terrain,water:layers.ocean)
                    rows.append(Row(local:bit(0),shelf:bit(1),map:bit(2),land:layers.terrain,water:layers.ocean,
                        control:control,wetPass:wetPass))
                }
                FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--check-alpine-water-clouds" {
            do {
                let args=CommandLine.arguments
                let lunar=args.count==3 && args[2]=="lunar"
                if args.count==3 && args[2]=="inferred-coverage" {
                    struct Coverage:Encodable {let rendered=false,provider=false,options,admitted,unmappedHiddenControls:Int}
                    var admitted=0,hidden=0
                    for state in 0..<64 {
                        func b(_ i:Int)->Bool {state & (1<<i) != 0}
                        let active=AlpineMappedSurfaceMetal.admitsInferredCloudReceiver(inferred:b(0),land:b(1),water:b(2),
                            paired:b(3),cohesive:b(4),settled:b(5))
                        guard active==(state==63) else {throw AlpineMappedSurface.Issue.invalid}
                        if active {admitted+=1}
                        if b(0) && !b(1) && !active {hidden+=1}
                    }
                    FileHandle.standardOutput.write(try JSONEncoder().encode(
                        Coverage(options:64,admitted:admitted,unmappedHiddenControls:hidden)));exit(0)
                }
                guard args.count==2 || lunar else {throw AlpineMappedSurface.Issue.invalid}
                struct Report:Encodable {
                    let rendered=false,provider=false,cases:Int,active:[Double]
                    let moonKey:[Double]?
                }
                let solar=lunar ? [-90.0,-89.9,-18,-11,-4.001,-4,-0.001,0,12,59,90,90.001,Double.nan,Double.infinity]
                    : [-90.0,-4,-0.001,0,12,59,90,90.001,Double.nan,Double.infinity]
                let expected:[Double]=lunar ? [-89.9,-18,-11,-4.001,-4,-0.001,0,12,59,90]:[0,12,59,90]
                var active=[Double](),moon=[Double]()
                for mask in 0..<16 {for angle in solar {
                    let admitted=AlpineMappedSurfaceMetal.reflection(enabled:mask&1 != 0,mapped:mask&2 != 0,
                        wetVisible:mask&4 != 0,cloudy:mask&8 != 0,sun:angle,lunar:lunar)
                    guard admitted==(mask==15 && expected.contains(angle)) else {throw AlpineMappedSurface.Issue.invalid}
                    if admitted {
                        active.append(angle)
                        if lunar,let key=CloudVolumeKey.originalNight(elevation:angle),key.direction.y>0 {moon.append(angle)}
                    }
                }}
                guard !lunar || moon==[-89.9,-18,-11,-4.001] else {throw AlpineMappedSurface.Issue.invalid}
                let report=Report(cases:solar.count*16,active:active,moonKey:lunar ? moon:nil)
                FileHandle.standardOutput.write(try JSONEncoder().encode(report));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }
        if CommandLine.arguments.dropFirst().first=="--check-alpine-unmapped-night" {
            do {
                let args=CommandLine.arguments
                guard args.count==2 || args.count==4 else {throw AlpineNightLights.Issue.local}
                struct Report:Encodable {
                    let rendered=false,provider=false
                    let options,enabled,solarChecks,visibleCases,supportChecks,admittedSupports:Int
                    let mosaic:AlpineNightLights.Proof?
                }
                var options=0,enabled=0,solarChecks=0,visibleCases=0,supportChecks=0,admittedSupports=0
                for mask in 0..<64 {
                    let requested=mask&1 != 0,source=mask&2 != 0,mosaic=mask&4 != 0,
                        hasMap=mask&8 != 0,shore=mask&16 != 0,isolated=mask&32 != 0
                    let active=AlpineNightMetal.admitsGroundAtlas(requested:requested,source:source,
                        mosaic:mosaic,mapShelf:hasMap,shore:shore,isolated:isolated)
                    let valid=[0,2,8,10,32,34,39,40,42,46,47,62,63].contains(mask)
                    guard active==valid else {throw AlpineNightLights.Issue.local}
                    options+=1;if active && requested {enabled+=1}
                }
                for mask in 0..<16 {for t in [-1.001,-1,-0.125,0,0.024999,0.025,1,Double.nan] {
                    let requested=mask&1 != 0,land=mask&2 != 0,shore=mask&4 != 0,mapReady=mask&8 != 0
                    let active=AlpineNightMetal.activeGroundAtlas(requested:requested,solar:t,land:land,shore:shore,mapReady:mapReady)
                    let valid=[-1,-0.125,0,0.024999].contains(t) && [3,7,10,11,12,13,14,15].contains(mask)
                    guard active==valid else {throw AlpineNightLights.Issue.local}
                    solarChecks+=1;if active {visibleCases+=1}
                }}
                let weights:[Float]=[0,0.9999,1,1.01,.nan]
                func sites(_ lo:Float,_ hi:Float)->[SIMD2<Float>] {
                    [SIMD2(0.5,0.5),SIMD2(lo,hi),SIMD2(hi,lo),SIMD2(lo.nextDown,0.5),
                     SIMD2(0.5,hi.nextUp),SIMD2(.nan,0.5)]
                }
                for mask in 0..<8 {for i in weights.indices {for j in weights.indices {
                    for (u,far) in sites(0.0005,0.9995).enumerated() {
                        for (v,mid) in sites(0.0008,0.9992).enumerated() {
                            let active=AlpineNightMetal.supportsGroundAtlas(pair:mask&1 != 0,apron:mask&2 != 0,
                                land:mask&4 != 0,far:weights[i],mid:weights[j],farUV:far,midUV:mid)
                            let valid=mask==5 && i==2 && j==2 && u<3 && v<3
                            guard active==valid else {throw AlpineNightLights.Issue.local}
                            supportChecks+=1;if active {admittedSupports+=1}
                        }
                    }
                }}}
                let proof:AlpineNightLights.Proof?
                if args.count==4 {
                    let local=try await LocalTerrainCascade.load(URL(fileURLWithPath:args[2],isDirectory:true),
                        cohesive:true,sourceAlpine:true,sealedAlpineSource:true)
                    guard let rev=local.revision else {throw AlpineNightLights.Issue.local}
                    proof=try AlpineNightLights(URL(fileURLWithPath:args[3],isDirectory:true),revision:rev).check()
                } else {proof=nil}
                let report=Report(options:options,enabled:enabled,solarChecks:solarChecks,visibleCases:visibleCases,
                    supportChecks:supportChecks,admittedSupports:admittedSupports,mosaic:proof)
                FileHandle.standardOutput.write(try JSONEncoder().encode(report));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }
        if CommandLine.arguments.dropFirst().first=="--check-alpine-night-water" {
            do {
                let args=CommandLine.arguments
                if args.count==3 && args[2]=="inferred-coverage" {
                    struct Probe:Encodable {let rendered=false,provider=false,claimsSurveyed=false,choices,mapped,inferred,refused:Int}
                    var mapped=0,inferred=0,refused=0
                    for state in 0..<128 {
                        func b(_ i:Int)->Bool {state & (1<<i) != 0}
                        let ground=b(0),material=b(1),mosaic=b(2),map=b(3),shore=b(4),isolated=b(5),water=b(6)
                        let active=AlpineNightMetal.admitsGroundAtlas(requested:ground,source:material,mosaic:mosaic,
                            mapShelf:map,shore:shore,isolated:isolated,waterInference:water)
                        if shore {
                            guard active==[62,63,119,126,127].contains(state) else {throw AlpineNightLights.Issue.local}
                            if active && map {mapped+=1}
                            if active && !map {inferred+=1}
                            if !active {refused+=1}
                        }
                    }
                    FileHandle.standardOutput.write(try JSONEncoder().encode(
                        Probe(choices:128,mapped:mapped,inferred:inferred,refused:refused)));exit(0)
                }
                guard args.count==2 else {throw AlpineNightLights.Issue.local}
                struct Report:Encodable {
                    let rendered=false,provider=false,cases,admitted:Int
                }
                let sun=[-1.001,-1,-0.11,0,0.024999,0.025,1,Double.nan]
                let mid=[0.0,0.001,0.001001,1,Double.nan]
                let allowedMid:[Double]=[0.001001,1]
                let allowedSun:[Double]=[-1,-0.11,0,0.024999]
                var cases=0,admitted=0
                for mask in 0..<8 {for a in sun {for w in mid {
                    let active=AlpineNightMetal.shoreReceiver(requested:mask&1 != 0,mosaic:mask&2 != 0,
                        wet:mask&4 != 0,mid:w,sun:a)
                    let expected=mask==7 && allowedMid.contains(w) && allowedSun.contains(a)
                    guard active==expected else {throw AlpineNightLights.Issue.local}
                    cases+=1;if active {admitted+=1}
                }}}
                FileHandle.standardOutput.write(try JSONEncoder().encode(Report(cases:cases,admitted:admitted)));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }
        if CommandLine.arguments.dropFirst().first=="--plan-alpine-night" {
            do {
                guard CommandLine.arguments.count==2 else {throw AlpineNightLights.Issue.local}
                FileHandle.standardOutput.write(try JSONEncoder().encode(AlpineNightLights.plan()));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }
        if CommandLine.arguments.dropFirst().first=="--check-alpine-night" {
            do {
                let a=CommandLine.arguments
                guard a.count==5 else {throw AlpineNightLights.Issue.local}
                let local=try await LocalTerrainCascade.load(URL(fileURLWithPath:a[2],isDirectory:true),
                    cohesive:true,sourceAlpine:true,sealedAlpineSource:true)
                guard let rev=local.revision else {throw AlpineNightLights.Issue.local}
                let mosaic=try AlpineNightLights(URL(fileURLWithPath:a[4],isDirectory:true),revision:rev)
                let map=try AlpineMappedSurface(URL(fileURLWithPath:a[3],isDirectory:true),revision:rev)
                for pin in map.files {_ = try map.read(pin)}
                try map.validate()
                FileHandle.standardOutput.write(try JSONEncoder().encode(mosaic.check()));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }
        if CommandLine.arguments.dropFirst().first=="--plan-alpine-surface" {
            do {
                let args=CommandLine.arguments
                let wide=args.count==3 && args[2]=="overlap-wide"
                guard args.count==2 || wide else {throw AlpineMappedSurface.Issue.invalid}
                FileHandle.standardOutput.write(try JSONEncoder().encode(AlpineMappedSurface.plan(wide:wide)));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }
        if CommandLine.arguments.dropFirst().first=="--check-alpine-surface-overlap" {
            do {
                let args=CommandLine.arguments
                guard args.count==4 else {throw AlpineMappedSurface.Issue.invalid}
                let local=try await LocalTerrainCascade.load(URL(fileURLWithPath:args[2],isDirectory:true),
                    cohesive:true,sourceAlpine:true,sealedAlpineSource:true)
                guard let revision=local.revision else {throw AlpineMappedSurface.Issue.invalid}
                let map=try AlpineMappedSurface(URL(fileURLWithPath:args[3],isDirectory:true),revision:revision)
                FileHandle.standardOutput.write(try JSONEncoder().encode(map.checkOverlap()));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--check-alpine-surface" {
            do {
                let a=CommandLine.arguments
                guard a.count==4 else {throw AlpineMappedSurface.Issue.invalid}
                let local=try await LocalTerrainCascade.load(URL(fileURLWithPath:a[2],isDirectory:true),
                    cohesive:true,sourceAlpine:true,sealedAlpineSource:true)
                guard let revision=local.revision else {throw AlpineMappedSurface.Issue.invalid}
                let shelf=try AlpineMappedSurface(URL(fileURLWithPath:a[3],isDirectory:true),revision:revision)
                let proof=try shelf.check()
                FileHandle.standardOutput.write(try JSONEncoder().encode(proof));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }
        if CommandLine.arguments.dropFirst().first=="--check-alpine-land-textures" {
            do {
                let a=CommandLine.arguments
                guard a.count==4 else {throw SourceAlpineEntry.Issue.localCoverage}
                let folder=URL(fileURLWithPath:a[2],isDirectory:true)
                let local=try await LocalTerrainCascade.load(folder,cohesive:true,sourceAlpine:true,sealedAlpineSource:true)
                guard let revision=local.revision else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
                let source=try RollingAtlasSource(URL(fileURLWithPath:a[3],isDirectory:true),revision:revision)
                let proof=try await AlpineDenseRelief.checkMaterial(source,rings:local.rings)
                FileHandle.standardOutput.write(try JSONEncoder().encode(proof));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--check-alpine-moving-dense-relief" {
            do {
                let a=CommandLine.arguments
                guard a.count==4 || (a.count==5 && a[4]=="expect-corrupt-first-detail")
                else {throw SourceAlpineEntry.Issue.localCoverage}
                let folder=URL(fileURLWithPath:a[2],isDirectory:true)
                let local=try await LocalTerrainCascade.load(folder,cohesive:true,sourceAlpine:true,sealedAlpineSource:true)
                guard let revision=local.revision else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
                let source=try await AlpineDenseRelief.Archive.open(URL(fileURLWithPath:a[3],isDirectory:true),
                    revision:revision,initial:local.rings,moving:true)
                let proof=try await AlpineDenseRelief.checkMoving(source,initial:local,folder:folder,expectCorrupt:a.count==5)
                FileHandle.standardOutput.write(try JSONEncoder().encode(proof));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--check-alpine-dense-relief" {
            do {
                let args=CommandLine.arguments
                guard args.count==4 else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
                let folder=URL(fileURLWithPath:args[2],isDirectory:true)
                let local=try await LocalTerrainCascade.load(folder,cohesive:true,sourceAlpine:true,sealedAlpineSource:true)
                guard let revision=local.revision else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
                let source=try RollingAtlasSource(URL(fileURLWithPath:args[3],isDirectory:true),revision:revision)
                let proof=try await AlpineDenseRelief.check(source,rings:local.rings)
                FileHandle.standardOutput.write(try JSONEncoder().encode(proof));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--plan-alpine-source" {
            do {
                let args=CommandLine.arguments
                guard [2,3].contains(args.count) else {throw SourceAlpineEntry.Issue.localCoverage}
                let directory=args.count==3 ? URL(fileURLWithPath:args[2],isDirectory:true):nil
                let plan=try SourceAlpineSupply.plan(directory)
                FileHandle.standardOutput.write(try JSONEncoder().encode(plan));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--check-alpine-source-intake" {
            do {
                let args=CommandLine.arguments
                guard args.count==3 else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
                let folder=URL(fileURLWithPath:args[2],isDirectory:true)
                let stage=try await LocalTerrainCascade.load(folder,cohesive:true,sourceAlpine:true,sealedAlpineSource:true)
                let entry=try SourceAlpineEntry(anchor:stage.anchor,rings:stage.rings)
                guard let mid=stage.rings.mid,let detail=stage.rings.detail else {throw SourceAlpineEntry.Issue.incompleteSourceTiles}
                let rolling=try LocalTerrainCascade.rolling(folder,initial:stage,cohesive:true)
                let baseline=[stage.rings.far,mid,detail].map {FlightCapture.Surface($0.surface)}
                // The test request lies outside the highest-tier pack. It must not
                // turn the flag into missing-data coarsening or replace the tuple.
                let outside=RollingTerrainCascade.Movement(position:SIMD2(80_000,-40_000),forward:SIMD2(-0.4,-0.91),altitude:7000)
                let candidate=try await rolling.prepare(outside),retained=await rolling.snapshot()
                guard let retainedMid=retained.mid,let retainedDetail=retained.detail else {throw TerrainCascade.Issue.invalid}
                let unchanged=zip([retained.far,retainedMid,retainedDetail],baseline).allSatisfy { current,prior in
                    let actual=FlightCapture.Surface(current.surface)
                    return actual.heightSHA256==prior.heightSHA256 && actual.rgbaSHA256==prior.rgbaSHA256
                }
                struct Band:Encodable {
                    let dem,photo,grid:Int
                    let span,firstHeight:Double
                    let firstColor:[Int]
                }
                struct Intake:Encodable {
                    let provider=false,rendered=false,verifiedProvenance=false
                    let levels:[Band]
                    let hasSealedSource,keptMissingRoute:Bool
                    let altitude:Double
                }
                let bands=[stage.rings.far,mid,detail].map {ring in Band(dem:ring.surface.level.dem,photo:ring.surface.level.color,
                    grid:ring.mesh.count,span:ring.span,firstHeight:Double(ring.mesh.heights[0]),firstColor:ring.surface.rgba.prefix(4).map(Int.init))}
                let proof=Intake(levels:bands,hasSealedSource:stage.sealedAlpineSource && rolling.sealedCohesive,
                                 keptMissingRoute:candidate==nil && unchanged,altitude:entry.flight.selectedAltitude)
                FileHandle.standardOutput.write(try JSONEncoder().encode(proof));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }

        if CommandLine.arguments.dropFirst().first=="--check-alpine-entry" {
            do {
                let args=CommandLine.arguments
                guard args.count==3 else {throw SourceAlpineEntry.Issue.localCoverage}
                let stage=try await LocalTerrainCascade.load(URL(fileURLWithPath:args[2],isDirectory:true),
                                                            cohesive:true,sourceAlpine:true)
                let entry=try SourceAlpineEntry(anchor:stage.anchor,rings:stage.rings),plane=entry.flight
                guard var initial=SourceAlpineEntry.weatherPhase(.geographicOnly),
                      let reset=SourceAlpineEntry.weatherPhase(.restoredWeather),
                      let geo=stage.anchor.coordinates(at:SourceAlpineEntry.start) else {throw SourceAlpineEntry.Issue.localCoverage}
                let style=Weather.goldenCumulus.style,wind=SIMD2(style.windX,style.windZ)
                let settle=reset.arrivalSamples(wind:wind,renderOrigin:.zero)
                guard let originWind=initial.offset(renderOrigin:.zero),settle.count==6,let resetWind=settle.last
                else {throw SourceAlpineEntry.Issue.localCoverage}
                var camera=ExteriorCamera()
                let view=camera.pose(input:CameraInput(),heavy:false,position:plane.position,yaw:plane.yaw,
                                     pitch:plane.pitch,bank:plane.bank,elapsed:0,dt:0,elevation:{stage.rings.flightHeight(at:$0) ?? 0})
                func point(_ p:SIMD2<Double>)->[Double] {[p.x,p.y]}
                func point3(_ p:SIMD3<Double>)->[Double] {[p.x,p.y,p.z]}
                // Exercise the same opening gate and physical terrain hook used by
                // the view. Fixture data and this headless tick are not rendered.
                let rings=stage.rings
                var opening=SourceAlpineEntry.OpeningStep(initial:true),resetGate=SourceAlpineEntry.OpeningStep()
                let outward=FixedWing(tuning:FlightAirframe.light.tuning,
                    position:SIMD3(rings.far.mesh.origin.x+rings.far.span-0.5,plane.position.y,SourceAlpineEntry.start.y),
                    yaw: -.pi/2,altitude:plane.position.y)
                let blockedAhead = !SourceAlpineEntry.covers(outward,seconds:SourceAlpineEntry.OpeningStep.seconds,rings:rings)
                guard blockedAhead,
                      opening.take(paused:false,covered:!blockedAhead)==nil,opening.pending,
                      opening.take(paused:true,covered:true)==nil,opening.pending,
                      let tick=opening.take(paused:false,covered:SourceAlpineEntry.covers(plane,
                          seconds:SourceAlpineEntry.OpeningStep.seconds,rings:rings)),
                      opening.take(paused:false,covered:true)==nil,!opening.pending,
                      resetGate.take(paused:false,covered:true)==nil
                else {throw SourceAlpineEntry.Issue.localCoverage}
                let field=CloudField(),moisture=CloudMoisture()
                let density=SourceAlpineEntry.openingDensity(at:plane.position,weather:.goldenCumulus,
                    raw:SourceAlpineEntry.coverage,visible:true,offset:originWind,hero:initial.hero,field:field,moisture:moisture)
                var after=plane
                let openingElapsed=0.0
                let elevation:(SIMD2<Double>)->Double={rings.flightHeight(at:$0) ?? 0}
                after.step(.init(dt:tick,elapsed:openingElapsed,weather:.goldenCumulus,inCloud:density),
                           ground:{elevation(SIMD2($0,$1))},
                           surroundingPeak:{x,z,yaw in TerrainLookahead.peak(at:SIMD2(x,z),yaw:yaw,elevation:elevation,
                               regionalMax:{rings.flightMaximum(at:$0,radius:$1)})})
                initial.advance(seconds:tick,wind:wind)
                guard let firstWind=initial.offset(renderOrigin:.zero) else {throw SourceAlpineEntry.Issue.localCoverage}
                let terrainProbes=[SourceAlpineEntry.start,SIMD2(13_450,-8_500),SIMD2(32_000,-8_500),SIMD2(116_001,0)]
                let rolling=try LocalTerrainCascade.rolling(URL(fileURLWithPath:args[2],isDirectory:true),initial:stage,cohesive:true)
                let bare=try TerrainCascade(far:rings.far,mid:rings.mid,detail:nil)
                let displayPaths=(0..<128).map { bits in
                    let alpine=SourceAlpineEntry.admitsLivePhase(entry:entry,rings:rings,surface:rings.far.surface,
                                 sealed:bits&32 != 0 && rolling.sealedCohesive,clipmap:bits&64 != 0)
                    return FlightDisplayTransform.admitsLive(output:bits&1 != 0,bloom:bits&2 != 0,hdr:bits&4 != 0,
                        originalClouds:bits&8 != 0,localPair:false,geographicWeather:bits&16 != 0,alpinePhase:alpine)
                }
                let rejectedDisplaySources=[
                    SourceAlpineEntry.admitsLivePhase(entry:nil,rings:rings,surface:rings.far.surface,sealed:true,clipmap:true),
                    SourceAlpineEntry.admitsLivePhase(entry:entry,rings:bare,surface:rings.far.surface,sealed:true,clipmap:true),
                    SourceAlpineEntry.admitsLivePhase(entry:entry,rings:rings,surface:rings.mid?.surface,sealed:true,clipmap:true),
                    SourceAlpineEntry.admitsLivePhase(entry:entry,rings:rings,surface:nil,sealed:true,clipmap:true)
                ]
                let bloom=FlightBloomPlan(width:2000,height:1300)
                let cloudOptions=(0..<128).map { mask in
                    let alpine=SourceAlpineEntry.admitsLivePhase(entry:entry,rings:rings,surface:rings.far.surface,
                        sealed:mask&32 != 0 && rolling.sealedCohesive,clipmap:mask&64 != 0)
                    return CloudCameraResponse.admitsLive(camera:mask&1 != 0,turrets:mask&2 != 0,wisps:mask&4 != 0,
                        hdr:mask&8 != 0,originalClouds:mask&16 != 0,geographic:alpine)
                }
                struct CameraCloudRow:Encodable {
                    let weather:String
                    let seconds,coverage,cloudTop,measured,filtered,bodyAlpha,control:Double
                    let bound:Double?,active:Bool
                }
                var liveTurrets=LiveCloudTurrets(),cameraFilter=AircraftEnvironment.LocalCloud()
                let cues:[(Weather,Double,Double,Bool,Double)]=[
                    (.goldenCumulus,0.51,tick,true,view.eye.y),
                    (.goldenCumulus,0.95,0.45,true,view.eye.y),
                    (.goldenCumulus,0.95,0.037,true,view.eye.y),
                    (.goldenCumulus,0.78,0,true,view.eye.y),
                    // A synthetic eye above the finite GPU march deliberately separates
                    // the source IMC CPU shortcut from the transparent visual field.
                    (.imcStorm,0.51,0.45,true,22_000),
                    (.imcStorm,0.51,0.03,false,22_000),
                    (.imcStorm,0.51,0.03,true,22_000),
                    (.skyClear,0.51,tick,true,view.eye.y),
                    (.goldenCumulus,0.89,tick,true,view.eye.y)]
                let cameraCloudRows=cues.map { weather,raw,seconds,visible,altitude -> CameraCloudRow in
                    let column=liveTurrets.advance(weather:weather,rawCoverage:raw,seconds:seconds)
                    let env=FlightAtmosphere(weather:weather,cloudsVisible:visible,weatherEffects:true,cockpit:false,
                        rawCoverage:raw,altitude:altitude,sunElevation:SourceAlpineEntry.sun.x,styleOverride:column)
                    let eye=SIMD3(view.eye.x+firstWind.x,altitude,view.eye.z+firstWind.y)
                    let measured=field.flightDensity(at:eye,enabled:env.enabled,style:column,coverage:env.coverage,
                                                      hero:initial.hero,heroStrength:env.heroClearance,moisture:moisture)
                    let amount=cameraFilter.step(weather:weather,enabled:env.enabled,seconds:seconds,measured:measured)
                    let alpha=env.enabled ? field.sample(eye,style:column,coverage:env.coverage,hero:initial.hero).w:0
                    let bound=CloudCameraResponse.sample(camera:amount,body:alpha,original:true)
                    let control=CloudCameraResponse.sample(camera:amount,body:alpha,original:false) ?? -1
                    return CameraCloudRow(weather:weather.rawValue,seconds:seconds,coverage:raw,cloudTop:column.cloudTop,
                        measured:measured,filtered:amount,bodyAlpha:alpha,control:control,bound:bound,active:env.enabled)
                }
                struct AlpineDisplay:Encodable {
                    let options,rejectedSources:[Bool]
                    let bloomStages,defaultStages:[String]
                    let mips:[[Int]]
                    let bloomStrength,bloomRadius,bloomThreshold:Double
                }
                let display=AlpineDisplay(options:displayPaths,rejectedSources:rejectedDisplaySources,
                    bloomStages:LiveHDRPolicy.stages(cloudy:true,bloom:true).map(\.rawValue),
                    defaultStages:LiveHDRPolicy.stages(cloudy:true).map(\.rawValue),
                    mips:bloom?.levels.map {[$0.size.x,$0.size.y]} ?? [],
                    bloomStrength:FlightBloomPlan.strength,bloomRadius:FlightBloomPlan.radius,bloomThreshold:FlightBloomPlan.threshold)
                struct FocusRow:Encodable {
                    let caseID:String
                    let aircraft,forward,look:[Double]
                    let altitude:Double
                    let frameWidth:Double?
                    let aim:[Double]?
                    let centers,snapped:[[Double]]
                    let snaps:[Double]
                    let detailSpan:Int
                }
                let fresh=SIMD2(after.position.x,after.position.z)
                let focusCues:[(String,SIMD2<Double>,Double,(SIMD2<Double>,Double)?)]=[
                    ("chase",SIMD2(-0.33,-0.92),after.effectiveAltitude,nil),
                    ("steep",SIMD2(0.18,-0.22),after.effectiveAltitude,nil),
                    ("optical-clamp",SIMD2(0.408,-0.544),after.effectiveAltitude,nil),
                    ("down",.zero,after.effectiveAltitude,nil),
                    ("lower-command",SIMD2(0.33,0.81),6_499,nil),
                    ("close-command",SIMD2(0.94,-0.24),4_000,nil),
                    ("survey",SIMD2(0.14,0.80),after.effectiveAltitude,(SIMD2(11_380,-2_890),800)),
                    ("macro",SIMD2(0.14,0.80),after.effectiveAltitude,(SIMD2(12_340,1_890),430)),
                    ("establishing",SIMD2(0.76,0.45),after.effectiveAltitude,(SIMD2(-9_715,4_510),3_800))]
                let focusRows=focusCues.map { name,forward,altitude,lens -> FocusRow in
                    let view=SourceAlpineEntry.terrainMovement(at:fresh,camera:forward,effectiveAltitude:altitude,lens:lens,latitude:nil)
                    let intent=RollingTerrainCascade.Plan(view)
                    return FocusRow(caseID:name,aircraft:point(fresh),forward:point(forward),look:point(view.forward),
                        altitude:altitude,frameWidth:lens?.1,aim:lens.map {point($0.0)},
                        centers:intent.centers.map(point),snapped:(0..<3).map {point(intent.snapped($0))},
                        snaps:intent.snaps,detailSpan:Int(intent.detail.window))
                }
                struct FirstFrame:Encodable {
                    let seconds,elapsed,density,ground:Double
                    let waypoint:String
                    let position,velocity,wind:[Double]
                    let probes:[[Double]],physicalHeights:[Double?]
                    let blockedAhead:Bool
                }
                let first=FirstFrame(seconds:tick,elapsed:openingElapsed,density:density,
                                     ground:(after.instruments.altitudeFeet-after.instruments.heightFeet)*0.3048,
                                     waypoint:after.route?.current.name ?? "",position:point3(after.position),
                                     velocity:point3(after.velocity),wind:point(firstWind),probes:terrainProbes.map(point),
                                     physicalHeights:terrainProbes.map {rings.flightHeight(at:$0)},blockedAhead:blockedAhead)
                struct Report:Encodable {
                    let rendered=false;let provider=false
                    let firstFrame:FirstFrame
                    let display:AlpineDisplay
                    let cloudOptions:[Bool]
                    let cameraCloudRows:[CameraCloudRow]
                    let streamFocus:[FocusRow]
                    let refusesMissingEye:Bool
                    let destination,airframe,weather,waypoint:String
                    let position,geographic,sun,hero,initialWind,resetWind,eye,target,landmark:[Double]
                    let resetSamples:[[Double]]
                    let centers:[[Double]];let spans:[Double]
                    let yaw,selected,coverage,fov:Double;let autopilot:Bool
                    let routeNames:[String]
                }
                let report=Report(firstFrame:first,display:display,cloudOptions:cloudOptions,cameraCloudRows:cameraCloudRows,streamFocus:focusRows,
                                  refusesMissingEye:CloudCameraResponse.sample(camera:nil,body:0.42,original:true)==nil,
                                  destination:SourceAlpineEntry.destination,airframe:"sr22t",weather:"golden-cumulus",
                                  waypoint:plane.route?.current.name ?? "",position:point3(plane.position),geographic:point(geo),
                                  sun:point(SourceAlpineEntry.sun),hero:point(initial.hero),
                                  initialWind:point(originWind),resetWind:point(resetWind),eye:point3(view.eye),target:point3(view.target),
                                  landmark:[SourceAlpineEntry.landmark.x,SourceAlpineEntry.landmarkHeight,
                                            SourceAlpineEntry.landmark.y,SourceAlpineEntry.landmarkFOV],resetSamples:settle.map(point),
                                  centers:SourceAlpineEntry.windows.map {point($0.center)},spans:SourceAlpineEntry.windows.map(\.span),
                                  yaw:plane.yaw,selected:plane.selectedAltitude,coverage:SourceAlpineEntry.coverage,
                                  fov:view.fovDegrees,autopilot:plane.autopilot,routeNames:plane.route?.waypoints.map(\.name) ?? [])
                FileHandle.standardOutput.write(try JSONEncoder().encode(report));exit(0)
            } catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
        }
    }
}
