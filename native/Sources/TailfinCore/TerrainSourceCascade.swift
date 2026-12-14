// Tile-source priority and retry limits from MIT Tailfin world/streaming/tile-streamer.ts.
// Only caller-supplied decoded RGB readers: no URL, provider credential, or procedural elevation.
import Foundation

public enum TerrainSourceCascade {
    public typealias Reader=@Sendable (SurfaceStream.Key,Double) async throws->Data?
    public typealias Clock=@Sendable ()->Double
    public enum Origin:String,Codable,Sendable {case primary,alternate}
    public enum Issue:Error {case invalid,malformed}
    public struct Tile:Sendable {
        public let data:Data,origin:Origin
    }
    public static let rgbBytes=256*256*3

    /// Primary miss/error can consult the real alternate. Decoding errors on a returned
    /// payload are not a new provider attempt and are never cached.
    public static func read(_ key:SurfaceStream.Key,budgetMS:Double=2000,
                            clock:Clock={ProcessInfo.processInfo.systemUptime*1000},
                            primary:Reader,alternate:Reader?)async throws->Tile? {
        guard budgetMS.isFinite,(1...120_000).contains(budgetMS) else {throw Issue.invalid}
        let a=key.address
        guard (0...22).contains(a.zoom),(0..<(1<<a.zoom)).contains(a.x),
              (0..<(1<<a.zoom)).contains(a.y) else {throw Issue.invalid}
        try Task.checkCancellation()
        let started=clock()
        guard started.isFinite else {throw Issue.invalid}
        func source(_ reader:Reader,_ budget:Double)async throws->Data? {
            try Task.checkCancellation()
            do {
                let tile=try await reader(key,budget)
                try Task.checkCancellation()
                return tile
            } catch is CancellationError {throw CancellationError()}
            catch let issue as Issue {throw issue}
            catch {try Task.checkCancellation();return nil}
        }
        func admitted(_ data:Data?,_ origin:Origin)throws->Tile? {
            guard let data else {return nil}
            guard data.count==rgbBytes else {throw Issue.malformed}
            return Tile(data:data,origin:origin)
        }
        if let first=try await source(primary,budgetMS) {return try admitted(first,.primary)}
        guard let alternate else {return nil}
        let budget:Double
        switch key.layer {
        case .elevation:
            let done=clock()
            guard done.isFinite,done>=started else {throw Issue.invalid}
            budget=budgetMS-(done-started)
            if budget<200 {return nil}
        case .imagery:
            guard key.address.zoom<=14 else {return nil}
            budget=budgetMS
        }
        return try admitted(try await source(alternate,budget),.alternate)
    }
}
