// Verified local Canvas outputs for the isolated Alpine source-photo option.
import Foundation
import TailfinCore

struct AlpinePhotoAtlas:Sendable {
    private struct Receipt:Decodable {
        struct Tile:Decodable {let tile,sha256:String}
        struct Rect:Decodable {let minX,minZ,maxX,maxZ:Double}
        struct Band:Decodable {
            let tier:String
            let n,bytes:Int
            let zooms:[Int]
            let rect:Rect
            let filename:String
            let tiles:[String]
        }
        struct Output:Decodable {
            let file:String
            let bytes:Int
            let sha256:String
            let inputs:[Tile]
        }
        let version,sourceTileBytes,plannedInputBytes:Int
        let profileSpan:Int?
        let upstream,revision,colorEncoding,cachePolicy,browser:String
        let rendered,provider,composited:Bool
        let tiles:[String]
        let bands:[Band]
        let outputs:[Output]
    }
    let source:RollingAtlasSource
    private let seals:[(file:URL,bytes:Data)]
    private let sizes:[String:Int]
    private let pins:[String:String]
    var moving:Bool {seals.count>1}

    init(_ directory:URL,revision:String,rings:TerrainCascade,moving windows:[AlpineMovingDetail.Row]=[])throws {
        let source=try RollingAtlasSource(directory,revision:revision)
        let initialKeys=try RollingAtlasSource.keys(rings)
        struct Evidence {
            let version:Int
            let span:Int?
            let file:String
            let total:Int
            let keys:[RollingAtlasSource.Key]
            let zooms:[[Int]]
            let counts:[Int]
        }
        var reports=[Evidence(version:1,span:nil,file:"alpine-color-receipt.json",total:1224,keys:initialKeys,
            zooms:[[9,10],[9,10,12,13],[9,10,12,13,14]],counts:[194,670,583])]
        if !windows.isEmpty {
            guard windows.map(\.span)==[28_000,14_000,9_200,6_650,3_850,1_860,920]
            else {throw TerrainBaseAtlas.Issue.layout}
            let layers=[627,1040,654,790,822,786]
            for (i,w) in windows.dropFirst().enumerated() {
                let window=CaptureTerrainPlan.Window(center:SIMD2(w.center[0],w.center[1]),span:Double(w.span))
                let key=try RollingAtlasSource.Key(captureTier:2,window:window,level:.init(dem:w.dem,color:w.rgb))
                reports.append(Evidence(version:2,span:w.span,file:"alpine-color-\(w.span)-receipt.json",
                    total:layers[i],keys:[key],zooms:[[9,10,12,13]+Array(14...w.rgb)],counts:[layers[i]]))
            }
        }
        let layers=["far","mid","detail"],sides=[2048,4096,4096]
        var seals=[(file:URL,bytes:Data)](),inputPins=[String:String](),pins=[String:String](),sizes=[String:Int]()
        for expected in reports {
            let file=source.root.appendingPathComponent(expected.file)
            let seal=try HangarFinishes.read(file,cap:524288)
            let plan=try JSONDecoder().decode(Receipt.self,from:seal)
            let policy=expected.version==1 ? "fully-loaded original parent/neighbor compositor, pinned first Alpine view":
                "fully-loaded original parent/neighbor compositor, pinned moving Alpine detail"
            guard plan.version==expected.version,plan.profileSpan==expected.span,plan.revision==revision,
                  plan.upstream=="522c6550e0181cd64bef41434d4a724f6037a105",plan.colorEncoding=="srgb-rgba8",
                  plan.cachePolicy==policy,!plan.rendered,!plan.provider,plan.composited,
                  (1...512).contains(plan.browser.utf8.count),plan.sourceTileBytes==196608,
                  plan.plannedInputBytes==196608*expected.total,plan.tiles.count==expected.total,
                  plan.tiles==Array(Set(plan.tiles)).sorted(),plan.tiles.allSatisfy(Self.validTile),
                  plan.bands.count==expected.keys.count,plan.outputs.count==expected.keys.count
            else {throw TerrainBaseAtlas.Issue.layout}
            var referenced=Set<String>()
            for i in expected.keys.indices {
                let key=expected.keys[i],band=plan.bands[i],output=plan.outputs[i],n=sides[key.tier],name=key.filename
                let rect=band.rect,origin=key.origin
                guard layers[key.tier]==band.tier,band.n==n,band.bytes==n*n*4,band.zooms==expected.zooms[i],
                      key.level.color==band.zooms.last,band.filename==name,output.file==name,output.bytes==band.bytes,
                      [rect.minX,rect.minZ,rect.maxX,rect.maxZ]==[origin.x,origin.y,origin.x+key.span,origin.y+key.span],
                      output.inputs.count==expected.counts[i],band.tiles.count==expected.counts[i],
                      band.tiles==Array(Set(band.tiles)).sorted(),output.inputs.map(\.tile)==band.tiles,
                      Self.fingerprint(output.sha256),pins[name]==nil
                else {throw TerrainBaseAtlas.Issue.layout}
                for entry in output.inputs {
                    guard Self.fingerprint(entry.sha256),
                          band.zooms.map(String.init).contains(String(entry.tile.prefix(while:{$0 != "/"}))),
                          inputPins[entry.tile].map({$0==entry.sha256}) ?? true
                    else {throw TerrainBaseAtlas.Issue.layout}
                    referenced.insert(entry.tile);inputPins[entry.tile]=entry.sha256
                }
                sizes[name]=band.bytes;pins[name]=output.sha256
            }
            guard referenced==Set(plan.tiles) else {throw TerrainBaseAtlas.Issue.layout}
            seals.append((file,seal))
        }
        self.source=source;self.seals=seals;self.pins=pins;self.sizes=sizes
        try validate()
    }

    struct Admission:Encodable {
        struct Band:Encodable {let tier:Int;let name:String;let bytes:Int;let corner:[UInt8]}
        let rendered=false,provider=false
        let bands:[Band],translatedPlacement:Bool,retainedOnMissing:Bool,reused:Bool
    }

    func check(rings:TerrainCascade)async throws->Admission {
        let start=try await stage(rings) { key,bytes in
            Admission.Band(tier:key.tier,name:key.filename,bytes:bytes.count,corner:Array(bytes.prefix(4)))
        }
        guard start.matches(rings),let move=GeoAnchor.originalAlpineAtlas.rebase(at:SIMD2(42000,-20000))
        else {throw RollingAtlasSource.Issue.stale}
        var basis=TerrainRenderBasis()
        basis.shift(move)
        let transformed=try basis.convert(rings)
        let aligned=AlpineDenseRelief.matchesView(start,rings:transformed,basis:basis)
        let again=try await stage(rings,previous:start) { _,_ in throw RollingAtlasSource.Issue.stale }
        let outside=try TerrainOriginRebase.convert(rings,origin:SIMD2(135000,42000),scale:1)
        let held:Bool
        do {
            _ = try await stage(outside,previous:start) { _,_ in throw RollingAtlasSource.Issue.stale }
            held=false
        } catch RollingAtlasSource.Issue.incomplete {
            held=start.matches(rings) && !start.matches(outside)
        }
        guard aligned,held,again.keys==start.keys
        else {throw RollingAtlasSource.Issue.stale}
        return Admission(bands:start.values,translatedPlacement:aligned,retainedOnMissing:held,reused:true)
    }

    struct MovingAdmission:Encodable {
        let rendered=false,provider=false
        let spans:[Int],admittedBytes:Int,colors:[[UInt8]]
        let verified:Bool,heldOnMissing:Bool,rebase:Bool
    }

    func checkMoving(initial:LocalTerrainCascade.Prepared,folder:URL,expectMissing:Bool)async throws->MovingAdmission {
        let rolling=try LocalTerrainCascade.rolling(folder,initial:initial,cohesive:true,movingAlpineDetail:true)
        let capture:(RollingAtlasSource.Key,Data)async throws->Admission.Band={key,bytes in
            .init(tier:key.tier,name:key.filename,bytes:bytes.count,corner:Array(bytes.prefix(4)))
        }
        var accepted=try await stage(initial.rings,make:capture)
        guard moving,accepted.matches(initial.rings,adaptive:true) else {throw RollingAtlasSource.Issue.stale}
        var spans=[28_000],colors=[accepted.values[2].corner],bytes=accepted.values.reduce(0){$0+$1.bytes}
        var held=false
        for cue in AlpineMovingDetail.cues.dropFirst() {
            let before=await rolling.snapshot(),movement=cue.movement
            guard let candidate=try await rolling.prepare(movement),let detail=candidate.rings.detail
            else {throw RollingAtlasSource.Issue.incomplete}
            let next:RollingAtlasSource.Staged<Admission.Band>
            do {next=try await stage(candidate.rings,previous:accepted,make:capture)}
            catch RollingAtlasSource.Issue.incomplete where expectMissing {
                let previous=await rolling.snapshot()
                guard spans==[28_000],accepted.matches(previous,adaptive:true),accepted.matches(before,adaptive:true),
                      !accepted.matches(candidate.rings,adaptive:true),previous.detail?.mesh.heights==before.detail?.mesh.heights,
                      previous.detail?.surface.rgba==before.detail?.surface.rgba
                else {throw RollingAtlasSource.Issue.stale}
                held=true;break
            }
            let oldKeys=accepted.keys
            guard next.matches(candidate.rings,adaptive:true),next.keys.prefix(2)==oldKeys.prefix(2),
                  next.values.prefix(2).map(\.corner)==accepted.values.prefix(2).map(\.corner),
                  await rolling.admit(candidate,at:movement.position) else {throw RollingAtlasSource.Issue.stale}
            accepted=next;spans.append(Int(detail.span.rounded()));colors.append(next.values[2].corner);bytes+=next.values[2].bytes
        }
        guard held==expectMissing,expectMissing || spans==[28_000,14_000,9_200,6_650,3_850,1_860,920],
              let shift=GeoAnchor.originalAlpineAtlas.rebase(at:SIMD2(40_000,-23_000))
        else {throw RollingAtlasSource.Issue.incomplete}
        var basis=TerrainRenderBasis()
        basis.shift(shift)
        let moved=try await basis.convert(rolling.snapshot())
        guard AlpineDenseRelief.matchesView(accepted,rings:moved,basis:basis) else {throw RollingAtlasSource.Issue.stale}
        return MovingAdmission(spans:spans,admittedBytes:bytes,colors:colors,verified:!expectMissing,heldOnMissing:held,rebase:true)
    }

    private static func fingerprint(_ value:String)->Bool {
        value.utf8.count==64 && value.utf8.allSatisfy {(48...57).contains($0)||(97...102).contains($0)}
    }
    private static func validTile(_ label:String)->Bool {
        let parts=label.split(whereSeparator:{"/-.".contains($0)})
        guard parts.count==4,parts[3]=="rgb",let z=Int(parts[0]),(9...19).contains(z),
              let x=Int(parts[1]),let y=Int(parts[2]),(0..<(1<<z)).contains(x),(0..<(1<<z)).contains(y)
        else {return false}
        return label=="\(z)/\(x)-\(y).rgb"
    }
    private func validate()throws {
        try source.validateRevision()
        for stamp in seals {
            guard try HangarFinishes.read(stamp.file,cap:524288)==stamp.bytes
            else {throw RollingAtlasSource.Issue.stale}
        }
    }
    func stage<Value:Sendable>(_ rings:TerrainCascade,previous:RollingAtlasSource.Staged<Value>?=nil,
                       make:(RollingAtlasSource.Key,Data)async throws->Value)async throws->RollingAtlasSource.Staged<Value> {
        try validate()
        let candidate=try await RollingAtlasSource.stage(rings,adaptive:moving,reusing:previous) { key in
            let name=key.filename
            guard let bytes=sizes[name],let fingerprint=pins[name] else {throw RollingAtlasSource.Issue.incomplete}
            if self.moving,!FileManager.default.fileExists(atPath:source.root.appendingPathComponent(name).path) {
                throw RollingAtlasSource.Issue.incomplete
            }
            let rgba=try source.read(key)
            guard rgba.count==bytes else {throw TerrainBaseAtlas.Issue.layout}
            // The source Canvas is opaque; unlike terrain classification alpha,
            // this channel must not be interpreted as measured water or coverage.
            let opaque=rgba.withUnsafeBytes { (data:UnsafeRawBufferPointer) in
                stride(from:3,to:data.count,by:4).allSatisfy {data[$0]==255}
            }
            guard opaque,LocalDigest.sha256(rgba)==fingerprint else {throw TerrainBaseAtlas.Issue.layout}
            try Task.checkCancellation()
            return try await make(key,rgba)
        }
        try validate()
        return candidate
    }
}

#if os(macOS)
import Metal

extension AlpinePhotoAtlas {
    func stageGPU(_ rings:TerrainCascade,device:MTLDevice,
                  previous:RollingAtlasSource.Staged<TerrainBaseAtlasMetal.Texture>?=nil)async throws
        ->RollingAtlasSource.Staged<TerrainBaseAtlasMetal.Texture> {
        let gpu=TerrainBaseAtlasMetal.Device(value:device)
        let work=Task.detached(priority:.utility) {
            try await stage(rings,previous:previous) { key,rgba in
                try TerrainBaseAtlasMetal.Texture(value:TerrainBaseAtlasMetal.upload(rgba,device:gpu.value,fine:key.tier != 0),dem:nil)
            }
        }
        return try await withTaskCancellationHandler(operation:{try await work.value},onCancel:{work.cancel()})
    }
}
#endif
