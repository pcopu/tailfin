import Foundation

/// A local-only, fixed-resolution rendition of Tailfin's staged cascade:
/// inputs are resolved in provider coordinates, never in the rebased view.
public struct RollingAtlasSource:Sendable {
    public enum Issue:Error {case incomplete,stale}
    public struct Key:Equatable,Sendable {
        public let tier:Int
        public let origin:SIMD2<Double>
        public let span:Double
        public let level:SurfaceStream.Level
        public let mixedLevels:SurfaceStream.Level?
        public let generation:UInt64
        public var filename:String {
            let doubles=[origin.x,origin.y,span].map{String(($0==0 ? 0:$0).bitPattern,radix:16)}
            let upper=mixedLevels.map {"-to-\($0.dem)-\($0.color)"} ?? ""
            return ["far","mid","detail"][tier]+"-"+doubles.joined(separator:"-")+"-\(level.dem)-\(level.color)"+upper+".rgba"
        }
        public var demFilename:String {String(filename.dropLast(5))+".f32"}
        public init(captureTier:Int,window:CaptureTerrainPlan.Window,level:SurfaceStream.Level) throws {
            guard (0..<3).contains(captureTier) else {throw Issue.incomplete}
            tier=captureTier;origin=window.origin;span=window.span;self.level=level
            generation=1;mixedLevels=nil
        }
        fileprivate init(tier:Int,ring:TerrainCascade.Ring) {
            self.tier=tier;origin=ring.mesh.origin;span=ring.span
            level=ring.surface.level;mixedLevels=ring.surface.mixedLevels;generation=ring.surface.generation
        }
    }
    public struct Staged<Value:Sendable>:Sendable {
        public let keys:[Key]
        public let values:[Value]
        public func matches(_ rings:TerrainCascade,adaptive:Bool=false,captureSpan:Double?=nil)->Bool {(try? RollingAtlasSource.keys(rings,adaptive:adaptive,captureSpan:captureSpan))==keys}
    }
    public let root:URL
    private let revision:String?
    public init(_ root:URL,revision:String?=nil)throws {
        let path=root.standardizedFileURL
        let info=try path.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
        guard info.isDirectory==true,info.isSymbolicLink != true,path.resolvingSymlinksInPath().path==path.path else {throw Issue.incomplete}
        self.root=path;self.revision=revision
        try validateRevision()
    }
    public func validateRevision()throws {
        guard let revision else {return}
        let path=root.appendingPathComponent("source-revision")
        let stamp=try HangarFinishes.read(path,cap:81)
        guard stamp==Data((revision+"\n").utf8) else {throw Issue.incomplete}
    }
    public static func keys(_ rings:TerrainCascade,adaptive:Bool=false,captureSpan:Double?=nil)throws->[Key] {
        guard let mid=rings.mid,let detail=rings.detail,mid.opacity==1,detail.opacity==1,
              TerrainBaseAtlas.matches(span:rings.far.span,moving:false),
              abs(mid.span-64_000)<0.01 else {throw Issue.incomplete}
        let widths=adaptive ? [920.0,1860,3850,6650,9200,14000,28000]:[9200.0,14000,28000]
        if let captureSpan {
            guard (try? CaptureTerrainPlan.Profile(captureSpan)) != nil,abs(detail.span-captureSpan)<0.01
            else {throw Issue.incomplete}
        } else if !widths.contains(where:{abs($0-detail.span)<0.01}) {throw Issue.incomplete}
        return [rings.far,mid,detail].enumerated().map {Key(tier:$0.offset,ring:$0.element)}
    }
    public func read(_ key:Key)throws->Data {
        try Task.checkCancellation()
        let expected=key.tier==0 ? TerrainBaseAtlas.byteCount:TerrainFineAtlas.bytes
        let bytes=try HangarFinishes.read(root.appendingPathComponent(key.filename),cap:expected)
        guard bytes.count==expected else {throw Issue.incomplete}
        try Task.checkCancellation()
        return bytes
    }
    public static func stage<Value:Sendable>(_ rings:TerrainCascade,adaptive:Bool=false,captureSpan:Double?=nil,reusing previous:Staged<Value>?=nil,
                 upload:(Key)async throws->Value)async throws->Staged<Value> {
        let expected=try keys(rings,adaptive:adaptive,captureSpan:captureSpan)
        var values=[Value]()
        for key in expected {
            try Task.checkCancellation()
            if let previous,let index=previous.keys.firstIndex(of:key) {
                values.append(previous.values[index])
            } else {
                values.append(try await upload(key))
            }
        }
        try Task.checkCancellation()
        return Staged(keys:expected,values:values)
    }
}
