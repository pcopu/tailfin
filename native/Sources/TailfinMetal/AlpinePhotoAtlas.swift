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
        let upstream,revision,colorEncoding,cachePolicy,browser:String
        let rendered,provider,composited:Bool
        let tiles:[String]
        let bands:[Band]
        let outputs:[Output]
    }
    let source:RollingAtlasSource
    private let receipt:URL
    private let seal:Data
    private let sizes:[String:Int]
    private let pins:[String:String]

    init(_ directory:URL,revision:String,rings:TerrainCascade)throws {
        let source=try RollingAtlasSource(directory,revision:revision)
        let receipt=source.root.appendingPathComponent("alpine-color-receipt.json")
        let seal=try HangarFinishes.read(receipt,cap:524288)
        let plan=try JSONDecoder().decode(Receipt.self,from:seal)
        let keys=try RollingAtlasSource.keys(rings)
        guard plan.version==1,plan.upstream=="522c6550e0181cd64bef41434d4a724f6037a105",plan.revision==revision,
              plan.colorEncoding=="srgb-rgba8",
              plan.cachePolicy=="fully-loaded original parent/neighbor compositor, pinned first Alpine view",
              !plan.rendered,!plan.provider,plan.composited,(1...512).contains(plan.browser.utf8.count),
              plan.sourceTileBytes==196608,plan.plannedInputBytes==240648192,plan.tiles.count==1224,
              plan.tiles==Array(Set(plan.tiles)).sorted(),plan.tiles.allSatisfy(Self.validTile),
              plan.bands.count==keys.count,plan.outputs.count==keys.count
        else {throw TerrainBaseAtlas.Issue.layout}
        let layers=["far","mid","detail"],sides=[2048,4096,4096]
        let zooms=[[9,10],[9,10,12,13],[9,10,12,13,14]],counts=[194,670,583]
        var referenced=Set<String>(),inputPins=[String:String](),pins=[String:String](),sizes=[String:Int]()
        for i in keys.indices {
            let key=keys[i],band=plan.bands[i],output=plan.outputs[i],n=sides[i],name=key.filename
            let rect=band.rect,origin=key.origin
            guard layers[i]==band.tier,band.n==n,band.bytes==n*n*4,band.zooms==zooms[i],
                  key.level.color==band.zooms.last,band.filename==name,output.file==name,output.bytes==band.bytes,
                  [rect.minX,rect.minZ,rect.maxX,rect.maxZ]==[origin.x,origin.y,origin.x+key.span,origin.y+key.span],
                  output.inputs.count==counts[i],band.tiles.count==counts[i],
                  band.tiles==Array(Set(band.tiles)).sorted(),output.inputs.map(\.tile)==band.tiles,
                  Self.fingerprint(output.sha256)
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
        self.source=source;self.receipt=receipt;self.seal=seal;self.pins=pins;self.sizes=sizes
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

    private static func fingerprint(_ value:String)->Bool {
        value.utf8.count==64 && value.utf8.allSatisfy {(48...57).contains($0)||(97...102).contains($0)}
    }
    private static func validTile(_ label:String)->Bool {
        let parts=label.split(whereSeparator:{"/-.".contains($0)})
        guard parts.count==4,parts[3]=="rgb",let z=Int(parts[0]),(9...14).contains(z),
              let x=Int(parts[1]),let y=Int(parts[2]),(0..<(1<<z)).contains(x),(0..<(1<<z)).contains(y)
        else {return false}
        return label=="\(z)/\(x)-\(y).rgb"
    }
    private func validate()throws {
        try source.validateRevision()
        guard try HangarFinishes.read(receipt,cap:524288)==seal else {throw RollingAtlasSource.Issue.stale}
    }
    func stage<Value:Sendable>(_ rings:TerrainCascade,previous:RollingAtlasSource.Staged<Value>?=nil,
                       make:(RollingAtlasSource.Key,Data)async throws->Value)async throws->RollingAtlasSource.Staged<Value> {
        try validate()
        let candidate=try await RollingAtlasSource.stage(rings,reusing:previous) { key in
            let name=key.filename
            guard let bytes=sizes[name],let fingerprint=pins[name] else {throw RollingAtlasSource.Issue.incomplete}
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
