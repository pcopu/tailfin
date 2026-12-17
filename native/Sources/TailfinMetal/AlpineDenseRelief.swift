// Offline elevation-only companion to a sealed local Alpine RGB/DEM tuple.
import Foundation
import TailfinCore

enum AlpineDenseRelief {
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

    struct Admission:Encodable {
        struct Band:Encodable,Equatable {let tier,side,count:Int;let words:[UInt16]}
        let rendered=false,provider=false,hasColor=false
        let bands:[Band],reused:Bool,translatedPlacement:Bool,refusedMissing:Bool
    }

    static func check(_ source:RollingAtlasSource,rings:TerrainCascade)async throws->Admission {
        let accepted=try await stage(source,rings:rings) { key,words in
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
        let reused=try await stage(source,rings:rings,previous:accepted) { _,_ in
            throw RollingAtlasSource.Issue.stale
        }
        let missing=try TerrainOriginRebase.convert(rings,origin:SIMD2(135_000,42_000),scale:1)
        guard let first=try RollingAtlasSource.keys(missing).first,
              !FileManager.default.fileExists(atPath:source.root.appendingPathComponent(first.demFilename).path)
        else {throw RollingAtlasSource.Issue.stale}
        let refused:Bool
        do {
            _ = try await stage(source,rings:missing,previous:accepted) { _,_ in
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

    static func stage<Value:Sendable>(_ source:RollingAtlasSource,rings:TerrainCascade,
                    previous:RollingAtlasSource.Staged<Value>?=nil,
                    make:(RollingAtlasSource.Key,[UInt16])async throws->Value)async throws->RollingAtlasSource.Staged<Value> {
        try source.validateRevision()
        let next=try await RollingAtlasSource.stage(rings,reusing:previous) { key in
            try Task.checkCancellation()
            let bytes=try TerrainPackedDEM.loadHeightWords(source.root.appendingPathComponent(key.demFilename),tier:key.tier,span:key.span)
            try Task.checkCancellation()
            return try await make(key,bytes)
        }
        try source.validateRevision()
        return next
    }
}

#if os(macOS)
import Metal

struct AlpineDenseTexture: @unchecked Sendable {
    let value:MTLTexture
    private static func upload(_ words:[UInt16],tier:Int,device:MTLDevice)throws->Self {
        let n=TerrainPackedDEM.sizes[tier]
        guard words.count==n*n else {throw TerrainBaseAtlas.Issue.layout}
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r16Float,width:n,height:n,mipmapped:false)
        desc.storageMode = .shared;desc.usage = .shaderRead
        guard let texture=device.makeTexture(descriptor:desc) else {throw TerrainBaseAtlas.Issue.layout}
        words.withUnsafeBytes { bytes in
            texture.replace(region:MTLRegionMake2D(0,0,n,n),mipmapLevel:0,withBytes:bytes.baseAddress!,bytesPerRow:n*2)
        }
        return Self(value:texture)
    }
    static func stage(_ archive:RollingAtlasSource,rings:TerrainCascade,device:MTLDevice,
                      previous:RollingAtlasSource.Staged<Self>?=nil)async throws->RollingAtlasSource.Staged<Self> {
        let gpu=TerrainBaseAtlasMetal.Device(value:device)
        let work=Task.detached(priority:.utility) {
            try await AlpineDenseRelief.stage(archive,rings:rings,previous:previous) { key,words in
                try Self.upload(words,tier:key.tier,device:gpu.value)
            }
        }
        return try await withTaskCancellationHandler(operation:{try await work.value},onCancel:{work.cancel()})
    }
}
#endif
