// Layout and swap semantics from Felix Yang's MIT Tailfin photo layout.
import Foundation

public struct PhotoCollage {
    public enum Issue:LocalizedError {
        case input,output,image
        public var errorDescription:String? {
            switch self {
            case .input:"Choose four distinct valid photographs and resolution 4 or 8."
            case .output:"Export requires an unused destination in a regular local directory."
            case .image:"One photograph could not be decoded or encoded."
            }
        }
    }
    public struct Box:Encodable,Equatable {
        public let x,y,width,height:Double
    }
    public struct Tile:Encodable {
        public let id:UUID
        public let crop,output:Box
    }
    public let width,height:Int
    public let tiles:[Tile]
    public static func crop(width w:Int,height h:Int)throws -> Box {
        guard (1...4096).contains(w),(1...4096).contains(h) else {throw Issue.input}
        let dw=Double(w),dh=Double(h)
        let width=min(dw,dh*(16.0/9.0)),height=min(dh,dw*(9.0/16.0))
        return Box(x:(dw-width)/2,y:(dh-height)/2,width:width,height:height)
    }
    public init(ids:[UUID],sizes:[SIMD2<Int>],resolution:Int)throws {
        guard ids.count==4,Set(ids).count==4,sizes.count==4,[4,8].contains(resolution) else {throw Issue.input}
        let w=resolution*480,h=resolution*270
        width=w*2;height=h*2
        tiles=try zip(ids,sizes).enumerated().map { i,entry in
            Tile(id:entry.0,crop:try Self.crop(width:entry.1.x,height:entry.1.y),
                 output:Box(x:Double((i%2)*w),y:Double((i/2)*h),width:Double(w),height:Double(h)))
        }
    }
    public static func place(_ selection:[UUID],index:Int,choice:UUID)throws -> [UUID] {
        guard selection.count==4,Set(selection).count==4,selection.indices.contains(index) else {throw Issue.input}
        var next=selection
        if let source=selection.firstIndex(of:choice) {next[source]=selection[index]}
        next[index]=choice
        return next
    }

    public static func suggestedName(milliseconds:Double,collage:Bool)throws -> String {
        guard milliseconds.isFinite,(-62_135_596_800_000...253_402_300_799_999).contains(milliseconds) else {throw Issue.input}
        let ms=Int64(milliseconds.rounded(.towardZero))
        let fraction=Int((ms%1000+1000)%1000)
        let formatter=ISO8601DateFormatter()
        formatter.formatOptions=[.withInternetDateTime]
        let iso=formatter.string(from:Date(timeIntervalSince1970:Double(ms-Int64(fraction))/1000))
        guard iso.hasSuffix("Z") else {throw Issue.input}
        let stem=iso.dropLast().replacingOccurrences(of:":",with:"-")+String(format:"-%03dZ",fraction)
        return "Tailfin "+stem+(collage ? " Collage.jpg" : ".png")
    }

    /// Name admission is separate from image decode. A hard link publishes the
    /// complete staged file on the same volume and fails if the path exists.
    public static func atomicExport(_ data:Data,to destination:URL,extensions:Set<String>)throws {
        let url=destination.standardizedFileURL,parent=url.deletingLastPathComponent()
        guard !data.isEmpty,data.count<=64*1024*1024,url.isFileURL,extensions.contains(url.pathExtension.lowercased()),
              parent.resolvingSymlinksInPath().path==parent.path,
              (try parent.resourceValues(forKeys:[.isDirectoryKey])).isDirectory==true else {throw Issue.output}
        let manager=FileManager.default
        let stage=parent.appendingPathComponent(".tailfin-export-"+UUID().uuidString,isDirectory:true)
        try manager.createDirectory(at:stage,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? manager.removeItem(at:stage)}
        let temp=stage.appendingPathComponent("image")
        try data.write(to:temp,options:.withoutOverwriting)
        try manager.linkItem(at:temp,to:url)
    }
}
