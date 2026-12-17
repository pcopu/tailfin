// The response and release settings of Felix Yang's MIT Tailfin flight controls.
import Foundation

public struct FlightHandling:Codable,Sendable,Equatable {
    public enum Response:String,CaseIterable,Codable,Sendable {
        case gentle,standard,quick
        public var scale:Double {
            switch self {case .gentle:0.7;case .standard:1;case .quick:1.25}
        }
    }
    public var turnResponse:Response
    public var autoLevel:Bool
    public var reduceFlashes:Bool?
    public var language:String?
    public var quality:FlightQuality.Preference?
    private let version:Int
    public init(turnResponse:Response = .standard,autoLevel:Bool=true,reduceFlashes:Bool?=nil,language:String?=nil,quality:FlightQuality.Preference?=nil) {
        self.turnResponse=turnResponse;self.autoLevel=autoLevel;self.reduceFlashes=reduceFlashes;self.language=language;self.quality=quality;version=1
    }
    public enum Issue:LocalizedError {
        case invalid
        public var errorDescription:String? {"Invalid local flight handling preferences."}
    }

    public init(from decoder:any Decoder)throws {
        struct Key:CodingKey {
            let stringValue:String
            var intValue:Int? {nil}
            init?(stringValue:String){self.stringValue=stringValue}
            init?(intValue:Int){return nil}
        }
        let any=try decoder.container(keyedBy:Key.self)
        guard Set(any.allKeys.map(\.stringValue)).isSubset(of:["turnResponse","autoLevel","reduceFlashes","language","quality","version"]) else {throw Issue.invalid}
        let c=try decoder.container(keyedBy:CodingKeys.self)
        if c.contains(.version),try c.decode(Int.self,forKey:.version) != 1 {throw Issue.invalid}
        self.init(turnResponse:(try? c.decode(Response.self,forKey:.turnResponse)) ?? .standard,
                  autoLevel:(try? c.decode(Bool.self,forKey:.autoLevel)) ?? true,
                  reduceFlashes:try? c.decode(Bool.self,forKey:.reduceFlashes),
                  language:(try? c.decode(String.self,forKey:.language)).flatMap { FlightLanguage.tags.contains($0) ? $0 : nil },
                  quality:try? c.decode(FlightQuality.Preference.self,forKey:.quality))
    }

    public static func load(_ file:URL)throws -> Self {
        let url=try verified(file)
        guard FileManager.default.fileExists(atPath:url.path) else {return Self()}
        let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,(1...4096).contains(info.fileSize ?? 0)
        else {throw Issue.invalid}
        let handle=try FileHandle(forReadingFrom:url)
        defer {try? handle.close()}
        let read=try handle.read(upToCount:4097) ?? Data()
        guard (1...4096).contains(read.count) else {throw Issue.invalid}
        return try JSONDecoder().decode(Self.self,from:read)
    }
    public func save(_ file:URL)throws {
        let url=try Self.verified(file)
        if FileManager.default.fileExists(atPath:url.path) {_=try Self.load(url)}
        try JSONEncoder().encode(self).write(to:url,options:.atomic)
    }
    /// Original browser prefs update the current session even when disk refuses.
    /// Keep that ordering, with the Mac's explicit System choice still available.
    public mutating func applyReducedFlashes(_ requested:Bool?,savingAt file:URL?)throws {
        reduceFlashes=requested
        if let file {try save(file)}
    }
    public func effectiveReducedFlashes(sessionOverride:Bool?,system:Bool)->Bool {
        sessionOverride ?? reduceFlashes ?? system
    }

    public mutating func applyQuality(_ choice:FlightQuality.Preference,savingAt file:URL?)throws {
        quality=choice
        if let file {try save(file)}
    }

    public enum ControlEdit:Sendable {case response(Response),autoLevel(Bool)}
    public mutating func applyControl(_ edit:ControlEdit,savingAt file:URL?)throws {
        switch edit {
        case .response(let choice):turnResponse=choice
        case .autoLevel(let enabled):autoLevel=enabled
        }
        if let file {try save(file)}
    }

    public mutating func applyLanguage(_ choice:String?,savingAt file:URL?)throws {
        guard choice.map(FlightLanguage.tags.contains) ?? true else {throw Issue.invalid}
        language=choice
        if let file {try save(file)}
    }

    private static func verified(_ file:URL)throws ->URL {
        let url=file.standardizedFileURL,parent=url.deletingLastPathComponent()
        guard url.isFileURL,parent.resolvingSymlinksInPath().path==parent.path,
              url.resolvingSymlinksInPath().path==url.path,
              (try parent.resourceValues(forKeys:[.isDirectoryKey])).isDirectory==true else {throw Issue.invalid}
        // Foundation's resolvingSymlinks may return the original path for a broken link.
        if (try? url.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink)==true {throw Issue.invalid}
        return url
    }
}
