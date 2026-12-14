import Foundation

/// Local catalog identifiers, not a browser storage migration and not visit telemetry.
public struct AtlasPreferences:Codable,Sendable,Equatable {
    public private(set) var saved=[String]()
    public private(set) var recent=[String]()
    let version=1
    public init() {}

    public mutating func toggle(_ id:String) {
        guard Self.valid(id) else {return}
        if saved.contains(id) {saved.removeAll {$0==id}}
        else {saved.insert(id,at:0)}
    }
    public mutating func remember(_ id:String) {
        guard Self.valid(id) else {return}
        recent.removeAll {$0==id};recent.insert(id,at:0)
        if recent.count>24 {recent.removeLast(recent.count-24)}
    }
    public mutating func clearRecent() {recent.removeAll()}

    private static func valid(_ id:String)->Bool {
        id.range(of:#"\A[a-z0-9-]{1,100}\z"#,options:.regularExpression) != nil
    }
    enum Issue:Error {case invalid}
    public init(from decoder:Decoder)throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        guard try c.decode(Int.self,forKey:.version)==1 else {throw Issue.invalid}
        saved=try c.decode([String].self,forKey:.saved);recent=try c.decode([String].self,forKey:.recent)
        guard saved.count<=1000,recent.count<=24,Set(saved).count==saved.count,Set(recent).count==recent.count,
              saved.allSatisfy(Self.valid),recent.allSatisfy(Self.valid) else {throw Issue.invalid}
    }
    public static func load(_ file:URL)throws -> Self {
        let file=try path(file)
        let manager=FileManager.default
        guard manager.fileExists(atPath:file.path) else {return Self()}
        let info=try file.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey])
        guard info.isRegularFile==true,let size=info.fileSize,(1...140_000).contains(size) else {throw Issue.invalid}
        let f=try FileHandle(forReadingFrom:file)
        defer {try? f.close()}
        let data=try f.read(upToCount:size+1) ?? Data()
        guard data.count==size else {throw Issue.invalid}
        return try JSONDecoder().decode(Self.self,from:data)
    }
    public func write(_ file:URL)throws {
        guard saved.count<=1000 else {throw Issue.invalid}
        let file=try Self.path(file)
        let data=try JSONEncoder().encode(self)
        try data.write(to:file,options:.atomic)
    }
    private static func path(_ input:URL)throws -> URL {
        guard input.isFileURL else {throw Issue.invalid}
        let url=input.standardizedFileURL
        let parent=url.deletingLastPathComponent().resolvingSymlinksInPath()
        let file=parent.appendingPathComponent(url.lastPathComponent)
        guard file.resolvingSymlinksInPath().path==file.path else {throw Issue.invalid}
        return file
    }
}
