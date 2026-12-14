import Foundation
import TailfinCore

enum LocalCirrusBase {
    struct Size:Encodable,Equatable { let width,height:Int }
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
