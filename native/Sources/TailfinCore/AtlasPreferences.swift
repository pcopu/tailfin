import Foundation

/// Local catalog and explicitly selected WGS-84 fixes. Not provider results,
/// browser storage migration, background location or visit telemetry.
public struct AtlasPreferences:Codable,Sendable,Equatable {
    public static let fileLimit=256_000
    public private(set) var saved=[String]()
    public private(set) var recent=[String]()
    private var savedFixes=[String:AtlasCoordinate.Fix]()
    private var recentFixes=[String:AtlasCoordinate.Fix]()
    private let version=1
    public init() {}

    public struct History:Equatable,Sendable {
        public let ids:[String]
        let fixes:[String:AtlasCoordinate.Fix]
        public func payloadBytes()throws->Int {
            let encoder=JSONEncoder()
            let idsBytes=try encoder.encode(ids).count-2
            let fixBytes=fixes.isEmpty ? 0:try encoder.encode(fixes).count-2
            return idsBytes+fixBytes
        }
    }
    public var history:History {History(ids:recent,fixes:recentFixes)}

    private mutating func toggle(_ id:String,fix:AtlasCoordinate.Fix?) {
        guard Self.valid(id,fix:fix) else {return}
        if saved.contains(id) {saved.removeAll {$0==id};savedFixes[id]=nil}
        else {saved.insert(id,at:0);savedFixes[id]=fix}
    }
    public mutating func toggle(_ id:String) {toggle(id,fix:nil)}
    public mutating func toggle(_ place:LocalAtlas.Destination) {toggle(place.id,fix:place.coordinateFix)}

    private mutating func remember(_ id:String,fix:AtlasCoordinate.Fix?) {
        guard Self.valid(id,fix:fix) else {return}
        recent.removeAll {$0==id};recent.insert(id,at:0);recentFixes[id]=fix
        while recent.count>24 {recentFixes[recent.removeLast()]=nil}
    }
    public mutating func remember(_ id:String) {remember(id,fix:nil)}
    public mutating func remember(_ place:LocalAtlas.Destination) {remember(place.id,fix:place.coordinateFix)}
    public mutating func clearRecent() {recent.removeAll();recentFixes.removeAll()}

    private static func places(_ ids:[String],fixes:[String:AtlasCoordinate.Fix],catalog:LocalAtlas)->[LocalAtlas.Destination] {
        let byID=Dictionary(uniqueKeysWithValues:catalog.destinations.map {($0.id,$0)})
        return ids.compactMap {id in fixes[id]?.coordinate?.destination() ?? byID[id]}
    }
    public func savedPlaces(in atlas:LocalAtlas)->[LocalAtlas.Destination] {Self.places(saved,fixes:savedFixes,catalog:atlas)}
    public func recentPlaces(in atlas:LocalAtlas)->[LocalAtlas.Destination] {Self.places(recent,fixes:recentFixes,catalog:atlas)}

    private static func valid(_ id:String,fix:AtlasCoordinate.Fix?) -> Bool {
        if let fix {return fix.coordinate?.id==id}
        return id.range(of:#"\A[a-z0-9-]{1,100}\z"#,options:.regularExpression) != nil
    }
    private static func valid(_ ids:[String],fixes:[String:AtlasCoordinate.Fix],cap:Int)->Bool {
        let keys=Set(ids)
        return ids.count<=cap && keys.count==ids.count && Set(fixes.keys).isSubset(of:keys)
            && ids.allSatisfy {valid($0,fix:fixes[$0])}
    }
    enum Issue:Error {case invalid}
    enum CodingKeys:String,CodingKey {case version,saved,recent,savedFixes,recentFixes}
    public init(from decoder:Decoder)throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        guard try c.decode(Int.self,forKey:.version)==1 else {throw Issue.invalid}
        saved=try c.decode([String].self,forKey:.saved);recent=try c.decode([String].self,forKey:.recent)
        savedFixes=try c.decodeIfPresent([String:AtlasCoordinate.Fix].self,forKey:.savedFixes) ?? [:]
        recentFixes=try c.decodeIfPresent([String:AtlasCoordinate.Fix].self,forKey:.recentFixes) ?? [:]
        guard Self.valid(saved,fixes:savedFixes,cap:1000),Self.valid(recent,fixes:recentFixes,cap:24) else {throw Issue.invalid}
    }
    public func encode(to encoder:Encoder)throws {
        var c=encoder.container(keyedBy:CodingKeys.self)
        try c.encode(version,forKey:.version)
        try c.encode(saved,forKey:.saved);try c.encode(recent,forKey:.recent)
        if !savedFixes.isEmpty {try c.encode(savedFixes,forKey:.savedFixes)}
        if !recentFixes.isEmpty {try c.encode(recentFixes,forKey:.recentFixes)}
    }
    public static func load(_ file:URL)throws -> Self {
        let file=try path(file)
        let manager=FileManager.default
        guard manager.fileExists(atPath:file.path) else {return Self()}
        let info=try file.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey])
        guard info.isRegularFile==true,let size=info.fileSize,(1...fileLimit).contains(size) else {throw Issue.invalid}
        let f=try FileHandle(forReadingFrom:file)
        defer {try? f.close()}
        let data=try f.read(upToCount:size+1) ?? Data()
        guard data.count==size else {throw Issue.invalid}
        return try JSONDecoder().decode(Self.self,from:data)
    }
    public func write(_ file:URL)throws {
        guard Self.valid(saved,fixes:savedFixes,cap:1000),Self.valid(recent,fixes:recentFixes,cap:24) else {throw Issue.invalid}
        let file=try Self.path(file)
        let data=try JSONEncoder().encode(self)
        guard data.count<=Self.fileLimit else {throw Issue.invalid}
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
