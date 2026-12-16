import Foundation
import TailfinCore

enum LocalCirrusBase {
    struct Size:Encodable,Equatable { let width,height:Int }
    static let originalAtlasSHA256="24d8b513ae57791dad0f3634f1c38e100cd09005c9771e0ab8e3e4665a4f3a9e"
    struct InspectionAtlas:Sendable {
        let bytes:Data
        fileprivate init(_ bytes:Data) {self.bytes=bytes}
    }
    enum Issue:LocalizedError {
        case originalAtlas
        var errorDescription:String? {"The Cirrus draft requires a local copy of the original 4096×4096 fuselage_color.webp."}
    }
    static func inspectionAtlas(in folder:URL)throws->InspectionAtlas {
        // Byte pin for the original browser asset. A same-size replacement,
        // symlink or empty PNG does not count as source paint.
        let file=folder.appendingPathComponent("fuselage_color.webp")
        guard let data=try? HangarFinishes.read(file,cap:2_000_000),
              LocalDigest.sha256(data)==originalAtlasSHA256 else {throw Issue.originalAtlas}
        return InspectionAtlas(data)
    }

    /// Bounded PNG header check before passing bytes to a system decoder.
    static func header(_ bytes:Data)->Size? {
        guard (33...24_000_000).contains(bytes.count) else {return nil}
        let sig=Array(bytes.prefix(33))
        guard Array(sig[0..<16])==[137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82] else {return nil}
        func integer(_ i:Int)->Int {sig[i..<(i+4)].reduce(0){($0<<8)|Int($1)}}
        let w=integer(16),h=integer(20)
        guard (1...4096).contains(w),(1...4096).contains(h),sig[26]==0,sig[27]==0,sig[28]<2 else {return nil}
        return .init(width:w,height:h)
    }
    static func read(_ file:URL)throws ->(Data,Size) {
        let d=try HangarFinishes.read(file,cap:24_000_000)
        guard let size=header(d) else {throw AircraftFinish.Issue.input}
        return (d,size)
    }
}
