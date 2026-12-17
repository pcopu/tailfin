// Validate and atomically seal already-held original-format Alpine ancillary data.
import Foundation
import TailfinCore
#if canImport(Darwin)
import Darwin
#elseif os(Linux)
import Glibc
@_silgen_name("renameat2") private func alpineRenameNoReplace(
    _ oldFD:Int32,_ old:UnsafePointer<CChar>,_ newFD:Int32,_ new:UnsafePointer<CChar>,_ flags:UInt32
)->Int32
#endif

enum AlpineShelfPreparation {
    enum Kind:String {
        case surface,surfaceOverlap="surface-overlap",surfaceOverlapWide="surface-overlap-wide"
        case nightAlpha="night-alpha",nightPNG="night-png"
        var hasOverlap:Bool {self == .surfaceOverlap || self == .surfaceOverlapWide}
        var isSurface:Bool {self == .surface || hasOverlap}
        var index:String {isSurface ? "alpine-surface.json":"alpine-night.json"}
    }
    enum Issue:LocalizedError {
        case unsafe,source,space
        var errorDescription:String? {
            switch self {
            case .unsafe:"Use a new output directory under a real parent outside both input archives."
            case .source:"The supplied ancillary files must be complete and share the exact sealed Alpine source revision."
            case .space:"Not enough free space to stage the complete local Alpine shelf."
            }
        }
    }
    struct Item:Encodable {
        let file,sha256:String
    }
    private struct SurfacePin:Encodable {
        let tile,sha256:String
    }
    private struct Index<Item:Encodable>:Encodable {
        let version=1,upstream=AlpineMappedSurface.upstream
        let revision:String
        let inputs:[Item]
        let retainKnownOverlap:Bool?
    }
    struct Proof:Encodable {
        let rendered=false,provider=false,verifiedProvenance=false
        let kind,revision:String
        let tiles:Int,totalBytes:Int
        let values:[Item]
    }
    // Same-parent, exclusive directory publication. Never silently replace a
    // folder if another process took its name while the shelf was validating.
    private static func publish(_ stage:URL,_ out:URL)throws {
        let status=stage.path.withCString { old in out.path.withCString { new in
            #if canImport(Darwin)
            return renamex_np(old,new,UInt32(RENAME_EXCL))
            #elseif os(Linux)
            return alpineRenameNoReplace(AT_FDCWD,old,AT_FDCWD,new,1) // RENAME_NOREPLACE
            #else
            return -1
            #endif
        }}
        guard status==0 else {throw Issue.unsafe}
    }
    static func prepare(_ terrain:URL,source:URL,out:URL,kind:Kind)async throws->Proof {
        let fm=FileManager.default
        func directory(_ u:URL)->Bool {
            u.isFileURL && u.standardizedFileURL.path==u.path && u.resolvingSymlinksInPath().path==u.path &&
               (try? u.resourceValues(forKeys:[.isDirectoryKey]).isDirectory)==true
        }
        func related(_ a:URL,_ b:URL)->Bool {
            a.path==b.path || a.path.hasPrefix(b.path+"/") || b.path.hasPrefix(a.path+"/")
        }
        let parent=out.deletingLastPathComponent()
        func vacant()->Bool {
            !fm.fileExists(atPath:out.path) && (try? fm.destinationOfSymbolicLink(atPath:out.path))==nil
        }
        guard directory(terrain),directory(source),directory(parent),!related(out,source),!related(out,terrain),
              out.isFileURL,out.standardizedFileURL.path==out.path,vacant()
        else {throw Issue.unsafe}
        var keys:[String]
        if kind.isSurface {
            let map=try AlpineMappedSurface.plan(wide:kind == .surfaceOverlapWide)
            keys=map.slots.map(\.key)
            if let extensions=map.optionalOverlapKeys {
                for key in extensions {
                    let file=source.appendingPathComponent(key).path
                    if fm.fileExists(atPath:file) || (try? fm.destinationOfSymbolicLink(atPath:file)) != nil {keys.append(key)}
                }
            }
        } else {keys=try AlpineNightLights.plan().slots.map(\.file)}
        keys.sort()
        let maxKeys=kind == .surfaceOverlapWide ? AlpineMappedSurface.maxTiles:9
        guard (9...maxKeys).contains(keys.count),Set(keys).count==keys.count else {throw Issue.source}
        let space=try fm.attributesOfFileSystem(forPath:parent.path)
        let reserve:Int64=kind.isSurface ? Int64(keys.count*AlpineMappedSurface.bytes+12*1024*1024):8*1024*1024
        guard let free=space[.systemFreeSize] as? NSNumber,free.int64Value>=reserve else {throw Issue.space}
        let manifests=["far","mid","detail"].map {terrain.appendingPathComponent($0).appendingPathComponent("surface.json")}
        let pinnedTerrain=try manifests.map {try HangarFinishes.read($0,cap:16_384)}
        let marker=source.appendingPathComponent("source-revision")
        let revisionBytes=try HangarFinishes.read(marker,cap:512)
        let local=try await LocalTerrainCascade.load(terrain,cohesive:true,sourceAlpine:true,sealedAlpineSource:true)
        guard let rev=local.revision,String(data:revisionBytes,encoding:.utf8)?.trimmingCharacters(in:.whitespacesAndNewlines)==rev
        else {throw Issue.source}
        let stage=parent.appendingPathComponent(".tailfin-alpine-ancillary-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:stage,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? fm.removeItem(at:stage)}
        var total=0,pins=[Item]()
        for key in keys {
            try Task.checkCancellation()
            let dest=stage.appendingPathComponent(key)
            try fm.createDirectory(at:dest.deletingLastPathComponent(),withIntermediateDirectories:true)
            let bytes:Data
            if kind == .nightPNG {
                let plain=source.appendingPathComponent(String(key.dropLast(6))+".png")
                bytes=try TerrariumPNG.decodeAlpha(HangarFinishes.read(plain,cap:TerrariumPNG.maxBytes))
            } else {
                let cap=kind.isSurface ? AlpineMappedSurface.bytes:65_536
                bytes=try HangarFinishes.read(source.appendingPathComponent(key),cap:cap)
            }
            guard bytes.count==(kind.isSurface ? AlpineMappedSurface.bytes:65_536) else {throw Issue.source}
            try bytes.write(to:dest,options:.withoutOverwriting)
            pins.append(.init(file:key,sha256:LocalDigest.sha256(bytes)));total+=bytes.count
        }
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        let manifest:Data=kind.isSurface ? try encoder.encode(Index(revision:rev,inputs:pins.map{SurfacePin(tile:$0.file,sha256:$0.sha256)},
            retainKnownOverlap:kind.hasOverlap ? true:nil))
            : try encoder.encode(Index(revision:rev,inputs:pins,retainKnownOverlap:nil))
        try manifest.write(to:stage.appendingPathComponent(kind.index),options:.withoutOverwriting)
        try Data((rev+"\n").utf8).write(to:stage.appendingPathComponent("source-revision"),options:.withoutOverwriting)
        if kind.isSurface {
            let verified=try AlpineMappedSurface(stage,revision:rev)
            for pin in verified.files {_ = try verified.read(pin)}
            try verified.validate()
        } else {_ = try AlpineNightLights(stage,revision:rev)}
        try Task.checkCancellation()
        guard directory(parent),vacant(),try HangarFinishes.read(marker,cap:512)==revisionBytes,
              try manifests.map({try HangarFinishes.read($0,cap:16_384)})==pinnedTerrain
        else {throw Issue.unsafe}
        try publish(stage,out)
        return Proof(kind:kind.rawValue,revision:rev,tiles:pins.count,totalBytes:total,values:pins)
    }
}
