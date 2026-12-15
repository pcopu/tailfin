import Foundation
import TailfinCore

struct LocalSponsorArt {
    let github,x:[SponsorPath.Segment]?
    init() {github=nil;x=nil}
    init(github:[SponsorPath.Segment]?,x:[SponsorPath.Segment]?) {
        self.github=github;self.x=x
    }
    init(_ aircraft:URL) {
        func read(_ service:SponsorPaint.Service)->[SponsorPath.Segment]? {
            let path=aircraft.appendingPathComponent(service.rawValue+"-mark.path")
            guard let bytes=try? HangarFinishes.read(path,cap:1024) else {return nil}
            return SponsorPaint.artwork(bytes,service:service)
        }
        github=read(.github);x=read(.x)
    }
    var available:Set<SponsorPaint.Service> {Set([github == nil ? nil:.github,x == nil ? nil:.x].compactMap {$0})}
    func has(_ finish:AircraftFinish)->Bool {
        (!finish.github.visible || github != nil) && (!finish.x.visible || x != nil)
    }
}
