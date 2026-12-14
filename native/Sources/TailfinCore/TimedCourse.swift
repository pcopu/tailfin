// Spherical sweep and deadline ordering ported from Felix Yang's MIT Tailfin.
import Foundation

public struct TimedCourse {
    public struct Gate: Codable {
        public let lat,lon,radiusM:Double
    }
    public struct Configuration: Codable {
        public static func read(_ url:URL)throws -> Self {
            let info=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
            guard info.isRegularFile==true,info.isSymbolicLink != true,(1...32_768).contains(info.fileSize ?? 0)
            else {throw Issue.invalid}
            let f=try FileHandle(forReadingFrom:url)
            defer {try? f.close()}
            let data=try f.read(upToCount:32_769) ?? Data()
            guard data.count<=32_768 else {throw Issue.invalid}
            return try JSONDecoder().decode(Self.self,from:data)
        }

        public let gates:[Gate]
        public let limitSeconds:Double
    }
    public struct Position: Codable {
        public let lat,lon:Double
        fileprivate var valid:Bool {(-85...85).contains(lat) && (-180...180).contains(lon)}
        public init(lat:Double,lon:Double) {self.lat=lat;self.lon=lon}
    }
    public enum Issue:LocalizedError {
        case invalid
        public var errorDescription:String? {"Invalid timed course or geographic point."}
    }
    public struct Status:Codable {
        public let kind:String
        public fileprivate(set) var phase="running",elapsedSeconds=0.0,completed=0
        public let total:Int

    }
    public private(set) var status:Status
    private let limit:Double
    private let gates:[(point:SIMD3<Double>,r2:Double)]
    private var previous:SIMD3<Double>
    private static let earth=6_371_000.0,rad=Double.pi/180

    public init(configuration:Configuration,start:Position)throws {
        guard start.valid,configuration.limitSeconds.isFinite,configuration.limitSeconds>0,
              (1...128).contains(configuration.gates.count) else {throw Issue.invalid}
        limit=configuration.limitSeconds
        gates=try configuration.gates.map {g in
            let p=Position(lat:g.lat,lon:g.lon)
            guard p.valid,g.radiusM>0,g.radiusM<=25000 else {throw Issue.invalid}
            let c=2*Self.earth*sin(g.radiusM/(2*Self.earth))
            return (Self.sphere(p),c*c)
        }
        status=Status(kind:"timed-course",total:gates.count)
        previous=Self.sphere(start)
    }

    private static func sphere(_ p:Position)->SIMD3<Double> {
        let h=earth*cos(p.lat*rad)
        return SIMD3(h*cos(p.lon*rad),h*sin(p.lon*rad),earth*sin(p.lat*rad))
    }
    private static func entry(_ from:SIMD3<Double>,_ to:SIMD3<Double>,
                              _ gate:(point:SIMD3<Double>,r2:Double),_ earliest:Double)->Double {
        let q=from-gate.point,d=to-from
        let speed=d.x*d.x+d.y*d.y+d.z*d.z
        let distance=q.x*q.x+q.y*q.y+q.z*q.z-gate.r2
        if speed==0 {return distance<=0 ? earliest : .infinity}
        let dot=q.x*d.x+q.y*d.y+q.z*d.z,disc=dot*dot-speed*distance
        guard disc>=0 else {return .infinity}
        let r=sqrt(disc)
        if (-dot+r)/speed<earliest {return .infinity}
        return max(earliest,(-dot-r)/speed)
    }

    public mutating func step(seconds dt:Double,position:Position)throws {
        guard dt.isFinite,position.valid else {throw Issue.invalid}
        guard status.phase=="running",dt>0 else {return}
        let end=min(1,(limit-status.elapsedSeconds)/dt),next=Self.sphere(position)
        var fraction=0.0
        while status.completed<gates.count {
            let t=Self.entry(previous,next,gates[status.completed],fraction)
            guard t<=end else {break}
            fraction=t;status.completed+=1
        }
        if status.completed==gates.count {
            status.phase="completed"
            status.elapsedSeconds+=dt*fraction
        } else {
            status.elapsedSeconds=min(limit,status.elapsedSeconds+dt)
            if status.elapsedSeconds>=limit {status.phase="failed"}
        }
        previous=next
    }
}
