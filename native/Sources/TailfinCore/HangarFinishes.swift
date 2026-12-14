// Original per-aircraft finish storage addresses, with a local JSON backing.
import Foundation

public struct HangarFinishes:Sendable {
    public static let aircraft:[FlightAirframe]=[.light,.heavy]
    public static func id(_ p:FlightAirframe)->String {p == .light ? "sr22t" : "a350-1000"}
    public static func key(_ p:FlightAirframe)->String {"tailfin:finish:v1:"+id(p)}
    private var finishes:[FlightAirframe:AircraftFinish]=[:]
    public init(){}
    public func finish(_ plane:FlightAirframe)->AircraftFinish {finishes[plane] ?? .factory(plane)}
    public mutating func saveFinish(_ finish:AircraftFinish,for plane:FlightAirframe)throws {
        guard AircraftFinish.schemes(plane).contains(where:{$0.rawValue==finish.livery}) else {throw Issue.invalid}
        finishes[plane]=finish
    }
    public enum Issue:LocalizedError {
        case invalid
        public var errorDescription:String? {"Invalid local Hangar finish preferences."}
    }
    public static func load(_ file:URL)throws ->Self {
        let u=try valid(file)
        guard FileManager.default.fileExists(atPath:u.path) else {return Self()}
        let raw=try read(u,cap:32768)
        guard let payload=try JSONSerialization.jsonObject(with:raw) as? [String:Any],
              Set(payload.keys).isSubset(of:Set(aircraft.map(key))) else {throw Issue.invalid}
        var result=Self()
        for plane in aircraft {
            if let raw=payload[key(plane)] {
                let data=try JSONSerialization.data(withJSONObject:raw,options:.fragmentsAllowed)
                result.finishes[plane]=AircraftFinish(aircraft:plane,data:data)
            }
        }
        return result
    }
    public func save(_ file:URL)throws {
        let u=try Self.valid(file)
        if FileManager.default.fileExists(atPath:u.path) {_=try Self.load(u)}
        let dict=Dictionary(uniqueKeysWithValues:finishes.map { (Self.key($0.key),$0.value) })
        try JSONEncoder().encode(dict).write(to:u,options:.atomic)
    }
    private static func valid(_ f:URL)throws ->URL {
        let u=f.standardizedFileURL,parent=u.deletingLastPathComponent()
        guard u.isFileURL,u.resolvingSymlinksInPath().path==u.path,parent.resolvingSymlinksInPath().path==parent.path,
              (try parent.resourceValues(forKeys:[.isDirectoryKey])).isDirectory==true,
              (try? u.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) != true else {throw Issue.invalid}
        return u
    }
    public static func read(_ f:URL,cap:Int)throws -> Data {
        let info=try f.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard f.resolvingSymlinksInPath().path==f.path,info.isRegularFile==true,info.isSymbolicLink != true,
              let size=info.fileSize,(1...cap).contains(size) else {throw Issue.invalid}
        let h=try FileHandle(forReadingFrom:f)
        defer {try? h.close()}
        let data=try h.read(upToCount:size+1) ?? Data()
        guard data.count==size else {throw Issue.invalid}
        return data
    }
}
