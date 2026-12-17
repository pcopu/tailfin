// Offline elevation-only companion to a sealed local Alpine RGB/DEM tuple.
import Foundation
import TailfinCore

enum AlpineDenseRelief {
    struct Archive:Sendable {
        let source:RollingAtlasSource
        private let seal:Data?
        private let pins:[String:SourceAlpineDenseDEM.MovingSeal.Plane]
        let materialNormals:Bool
        var moving:Bool {seal != nil}

        init(_ source:RollingAtlasSource,materialNormals:Bool=false) {
            self.source=source;self.materialNormals=materialNormals;seal=nil;pins=[:]
        }
        private init(_ source:RollingAtlasSource,pins:[String:SourceAlpineDenseDEM.MovingSeal.Plane],seal:Data,materialNormals:Bool) {
            self.source=source;self.seal=seal;self.pins=pins;self.materialNormals=materialNormals
        }
        private var sealURL:URL {source.root.appendingPathComponent(SourceAlpineDenseDEM.MovingSeal.filename)}
        static func open(_ directory:URL,revision:String,initial:TerrainCascade,moving:Bool,materialNormals:Bool=false)async throws->Self {
            let source=try RollingAtlasSource(directory,revision:revision)
            guard moving else {return Self(source,materialNormals:materialNormals)}
            let url=source.root.appendingPathComponent(SourceAlpineDenseDEM.MovingSeal.filename)
            let seal=try HangarFinishes.read(url,cap:16384)
            let receipt=try JSONDecoder().decode(SourceAlpineDenseDEM.MovingSeal.self,from:seal)
            let initialKeys=try RollingAtlasSource.keys(initial)
            let extra=try await AlpineMovingDetail.plan().windows.dropFirst().map { row in
                let window=CaptureTerrainPlan.Window(center:SIMD2(row.center[0],row.center[1]),span:Double(row.span))
                return try RollingAtlasSource.Key(captureTier:2,window:window,level:.init(dem:row.dem,color:row.rgb))
            }
            let expected=initialKeys+extra
            guard receipt.version==1,receipt.revision==revision,expected.count==9,receipt.planes.count==expected.count,
                  Set(receipt.planes.map(\.file)).count==expected.count else {throw TerrainBaseAtlas.Issue.layout}
            var pins=[String:SourceAlpineDenseDEM.MovingSeal.Plane]()
            for (row,key) in zip(receipt.planes,expected) {
                let n=TerrainPackedDEM.sizes[key.tier]
                guard row.file==key.demFilename,row.bytes==n*n*4,row.sha256.utf8.count==64,
                      row.sha256.utf8.allSatisfy({(48...57).contains($0)||(97...102).contains($0)})
                else {throw TerrainBaseAtlas.Issue.layout}
                pins[row.file]=row
            }
            let archive=Self(source,pins:pins,seal:seal,materialNormals:materialNormals)
            try archive.validate()
            return archive
        }
        func validate()throws {
            try source.validateRevision()
            if let seal,try HangarFinishes.read(sealURL,cap:16384) != seal {throw RollingAtlasSource.Issue.stale}
        }
        func words(_ key:RollingAtlasSource.Key)throws->[UInt16] {
            let file=source.root.appendingPathComponent(key.demFilename)
            guard moving else {
                if materialNormals {return try TerrainPackedDEM.load(file,tier:key.tier,span:key.span)}
                return try TerrainPackedDEM.loadHeightWords(file,tier:key.tier,span:key.span)
            }
            guard let pin=pins[key.demFilename] else {throw RollingAtlasSource.Issue.incomplete}
            let bytes=try HangarFinishes.read(file,cap:pin.bytes)
            guard bytes.count==pin.bytes,LocalDigest.sha256(bytes)==pin.sha256 else {throw RollingAtlasSource.Issue.stale}
            try Task.checkCancellation()
            if materialNormals {return try TerrainPackedDEM.loadPackedWords(bytes,tier:key.tier,span:key.span)}
            return try TerrainPackedDEM.loadHeightWords(bytes,tier:key.tier,span:key.span)
        }
    }
    static func matchesView<Value>(_ staged:RollingAtlasSource.Staged<Value>,rings:TerrainCascade,basis:TerrainRenderBasis)->Bool {
        guard staged.keys.count==3,staged.values.count==3,let mid=rings.mid,let near=rings.detail
        else {return false}
        return zip(staged.keys,[rings.far,mid,near]).enumerated().allSatisfy { i,pair in
            let (key,ring)=pair,expected=basis.view(key.origin),span=key.span*basis.scale
            return key.tier==i && key.level==ring.surface.level && ring.surface.mixedLevels==key.mixedLevels &&
                ring.surface.generation==key.generation && ring.opacity==1 &&
                abs(expected.x-ring.mesh.origin.x)<=1e-6 && abs(expected.y-ring.mesh.origin.y)<=1e-6 &&
                abs(span-ring.span)<=1e-6
        }
    }

    static func matchesAerial<Relief:Sendable,Photo:Sendable>(
        relief:RollingAtlasSource.Staged<Relief>,photo:RollingAtlasSource.Staged<Photo>,
        rings:TerrainCascade,basis:TerrainRenderBasis
    )->Bool {
        matchesView(relief,rings:rings,basis:basis) && matchesView(photo,rings:rings,basis:basis)
    }

    struct Admission:Encodable {
        struct Band:Encodable,Equatable {let tier,side,count:Int;let words:[UInt16]}
        let rendered=false,provider=false,hasColor=false
        let bands:[Band],reused:Bool,translatedPlacement:Bool,refusedMissing:Bool
    }

    static func check(_ source:RollingAtlasSource,rings:TerrainCascade)async throws->Admission {
        let accepted=try await stage(Archive(source),rings:rings) { key,words in
            let n=TerrainPackedDEM.sizes[key.tier]
            guard words.count==n*n else {throw TerrainBaseAtlas.Issue.layout}
            let taps=[n+13,2*n+33,(n/2)*n+n/2]
            return Admission.Band(tier:key.tier,side:n,count:words.count,words:taps.map {words[$0]})
        }
        guard accepted.matches(rings),let move=GeoAnchor.originalAlpineAtlas.rebase(at:SIMD2(40_000,-22_000))
        else {throw TerrainCascade.Issue.invalid}
        var basis=TerrainRenderBasis()
        basis.shift(move)
        let translated=try basis.convert(rings)
        guard matchesView(accepted,rings:translated,basis:basis),
              !matchesView(accepted,rings:translated,basis:TerrainRenderBasis())
        else {throw RollingAtlasSource.Issue.stale}
        let reused=try await stage(Archive(source),rings:rings,previous:accepted) { _,_ in
            throw RollingAtlasSource.Issue.stale
        }
        let missing=try TerrainOriginRebase.convert(rings,origin:SIMD2(135_000,42_000),scale:1)
        guard let first=try RollingAtlasSource.keys(missing).first,
              !FileManager.default.fileExists(atPath:source.root.appendingPathComponent(first.demFilename).path)
        else {throw RollingAtlasSource.Issue.stale}
        let refused:Bool
        do {
            _ = try await stage(Archive(source),rings:missing,previous:accepted) { _,_ in
                throw RollingAtlasSource.Issue.stale
            }
            refused=false
        } catch {
            // Expected: there is no different source-window tuple in this staging directory.
            // Do not treat cancellation or a mistaken accepted upload as a missing-file pass.
            if error is CancellationError {throw error}
            if case .stale?=error as? RollingAtlasSource.Issue {throw error}
            refused=true
        }
        guard refused,reused.values==accepted.values,accepted.matches(rings),!reused.matches(missing)
        else {throw RollingAtlasSource.Issue.incomplete}
        return Admission(bands:accepted.values,reused:true,translatedPlacement:true,refusedMissing:refused)
    }

    struct MaterialAdmission:Encodable {
        let rendered=false,provider=false
        let sameVertexHeightWords:Int,nonzeroX:Int,nonzeroZ:Int,completeInputsCases:Int
    }

    static func checkMaterial(_ source:RollingAtlasSource,rings:TerrainCascade)async throws->MaterialAdmission {
        let heights=Archive(source),normals=Archive(source,materialNormals:true)
        let material=try await stage(normals,rings:rings) { key,rgba in
            let prior=try heights.words(key),count=prior.count
            guard rgba.count==count*4 else {throw TerrainBaseAtlas.Issue.layout}
            var sx=0,sz=0
            for i in 0..<count {
                guard rgba[i*4]==prior[i] else {throw TerrainBaseAtlas.Issue.layout}
                let x=Float(Float16(bitPattern:rgba[i*4+1])),z=Float(Float16(bitPattern:rgba[i*4+2]))
                guard x.isFinite,z.isFinite,abs(x)<=1,abs(z)<=1 else {throw TerrainBaseAtlas.Issue.layout}
                if x != 0 {sx+=1}
                if z != 0 {sz+=1}
            }
            return SIMD3(count,sx,sz)
        }
        guard material.matches(rings) else {throw RollingAtlasSource.Issue.stale}
        let totals=material.values.reduce(SIMD3<Int>.zero) {$0 &+ $1}
        var admitted=0
        for bits in 0..<128 {
            func b(_ k:Int)->Bool {(bits & (1<<k)) != 0}
            let effective=AlpineLandMaterialMetal.admits(hdr:b(0),originalClouds:b(1),sourceScene:b(2),
                photo:b(3),macroNormals:b(4),cloudShadows:b(5),excluded:b(6))
            guard effective==(bits==63) else {throw TerrainBaseAtlas.Issue.layout}
            if effective {admitted+=1}
        }
        return MaterialAdmission(sameVertexHeightWords:totals.x,nonzeroX:totals.y,nonzeroZ:totals.z,completeInputsCases:admitted)
    }

    struct MovingAdmission:Encodable {
        let rendered=false,provider=false
        let spans:[Int],vertexWordCounts:[Int]
        let verified:Bool,keptPriorOnCorrupt:Bool
    }

    static func checkMoving(_ archive:Archive,initial:LocalTerrainCascade.Prepared,folder:URL,
                            expectCorrupt:Bool)async throws->MovingAdmission {
        let rolling=try LocalTerrainCascade.rolling(folder,initial:initial,cohesive:true,movingAlpineDetail:true)
        let capture:(RollingAtlasSource.Key,[UInt16])async throws->Int={_,words in words.count}
        var accepted=try await stage(archive,rings:initial.rings,make:capture)
        var spans=[Int(initial.rings.detail?.span ?? 0)],words=[accepted.values[2]]
        guard archive.moving,accepted.matches(initial.rings,adaptive:true),spans==[28000]
        else {throw RollingAtlasSource.Issue.stale}
        var kept=false
        for cue in AlpineMovingDetail.cues.dropFirst() {
            let before=await rolling.snapshot(),movement=cue.movement
            guard let candidate=try await rolling.prepare(movement),let detail=candidate.rings.detail
            else {throw RollingAtlasSource.Issue.incomplete}
            let next:RollingAtlasSource.Staged<Int>
            do {next=try await stage(archive,rings:candidate.rings,previous:accepted,make:capture)}
            catch RollingAtlasSource.Issue.stale where expectCorrupt {
                let held=await rolling.snapshot()
                guard accepted.matches(held,adaptive:true),accepted.matches(before,adaptive:true),
                      !accepted.matches(candidate.rings,adaptive:true),spans==[28000],
                      held.detail?.mesh.heights==before.detail?.mesh.heights,held.detail?.surface.rgba==before.detail?.surface.rgba
                else {throw RollingAtlasSource.Issue.stale}
                kept=true;break
            }
            guard next.matches(candidate.rings,adaptive:true),next.keys.prefix(2)==accepted.keys.prefix(2),
                  next.values.prefix(2)==accepted.values.prefix(2),
                  await rolling.admit(candidate,at:movement.position)
            else {throw RollingAtlasSource.Issue.stale}
            accepted=next;spans.append(Int(detail.span.rounded()));words.append(next.values[2])
        }
        guard kept==expectCorrupt,!expectCorrupt || spans==[28_000],
              expectCorrupt || spans==[28_000,14_000,9_200,6_650,3_850,1_860,920],
              words.allSatisfy({$0==1536*1536})
        else {throw RollingAtlasSource.Issue.incomplete}
        return MovingAdmission(spans:spans,vertexWordCounts:words,verified:!expectCorrupt,keptPriorOnCorrupt:kept)
    }

    static func stage<Value:Sendable>(_ archive:Archive,rings:TerrainCascade,
                    previous:RollingAtlasSource.Staged<Value>?=nil,
                    make:(RollingAtlasSource.Key,[UInt16])async throws->Value)async throws->RollingAtlasSource.Staged<Value> {
        try archive.validate()
        let next=try await RollingAtlasSource.stage(rings,adaptive:archive.moving,reusing:previous) { key in
            try Task.checkCancellation()
            let words=try archive.words(key)
            try Task.checkCancellation()
            return try await make(key,words)
        }
        try archive.validate()
        return next
    }
}

#if os(macOS)
import Metal

struct AlpineDenseTexture: @unchecked Sendable {
    let value:MTLTexture
    private static func upload(_ words:[UInt16],tier:Int,materialNormals:Bool,device:MTLDevice)throws->Self {
        let n=TerrainPackedDEM.sizes[tier],width=materialNormals ? 4:1
        guard words.count==n*n*width else {throw TerrainBaseAtlas.Issue.layout}
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:materialNormals ? .rgba16Float:.r16Float,width:n,height:n,mipmapped:false)
        desc.storageMode = .shared;desc.usage = .shaderRead
        guard let texture=device.makeTexture(descriptor:desc) else {throw TerrainBaseAtlas.Issue.layout}
        words.withUnsafeBytes { bytes in
            texture.replace(region:MTLRegionMake2D(0,0,n,n),mipmapLevel:0,withBytes:bytes.baseAddress!,bytesPerRow:n*width*2)
        }
        return Self(value:texture)
    }
    static func stage(_ archive:AlpineDenseRelief.Archive,rings:TerrainCascade,device:MTLDevice,
                      previous:RollingAtlasSource.Staged<Self>?=nil)async throws->RollingAtlasSource.Staged<Self> {
        let gpu=TerrainBaseAtlasMetal.Device(value:device)
        let work=Task.detached(priority:.utility) {
            try await AlpineDenseRelief.stage(archive,rings:rings,previous:previous) { key,words in
                try Self.upload(words,tier:key.tier,materialNormals:archive.materialNormals,device:gpu.value)
            }
        }
        return try await withTaskCancellationHandler(operation:{try await work.value},onCancel:{work.cancel()})
    }
}
#endif
