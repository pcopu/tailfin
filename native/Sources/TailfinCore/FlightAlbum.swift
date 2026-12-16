// Local analogue of Felix Yang's MIT Tailfin flight-album metadata.
import Foundation

public struct FlightAlbum:Sendable {
    public struct Conditions:Codable,Sendable,Equatable {
        public struct Subject:Codable,Sendable,Equatable {
            public let latitude,longitude,fov:Double
            public let elevation:Double?
            public init(location:SIMD2<Double>,fov:Double,elevation:Double?=nil) {
                latitude=location.x;longitude=location.y;self.fov=fov;self.elevation=elevation
            }
            var valid:Bool {
                (-85.05112878...85.05112878).contains(latitude) && (-180...180).contains(longitude)
                    && (3...64).contains(fov) && (elevation.map {(-500...10_000).contains($0)} ?? true)
            }
        }
        public let sunElevation,sunAzimuth,coverage:Double
        public let subject:Subject?
        public init(sun:SIMD2<Double>,coverage:Double,subject:Subject?=nil) {
            sunElevation=sun.x;sunAzimuth=sun.y;self.coverage=coverage;self.subject=subject
        }
        var valid:Bool {
            (-12...65).contains(sunElevation) && (0...360).contains(sunAzimuth) && (0.05...0.95).contains(coverage)
                && (subject?.valid ?? true)
        }
    }
    // A local identity, never a URL, search hint, file path or serialized GLB.
    // Old v1 records without it remain readable and use the current Hangar finish.
    public struct Appearance:Codable,Sendable,Equatable {
        public let modelSHA256:String
        public let paintSHA256,githubMarkSHA256,xMarkSHA256:String?
        public let sessionDraft:UUID?
        public init(modelSHA256:String,paintSHA256:String?=nil,githubMarkSHA256:String?=nil,
                    xMarkSHA256:String?=nil,sessionDraft:UUID?=nil) {
            self.modelSHA256=modelSHA256;self.paintSHA256=paintSHA256;self.githubMarkSHA256=githubMarkSHA256
            self.xMarkSHA256=xMarkSHA256;self.sessionDraft=sessionDraft
        }
        var valid:Bool {
            [modelSHA256,paintSHA256,githubMarkSHA256,xMarkSHA256].compactMap {$0}.allSatisfy {
                $0.utf8.count==64 && $0.utf8.allSatisfy {(48...57).contains($0) || (97...102).contains($0)}
            } && (paintSHA256 != nil || (githubMarkSHA256==nil && xMarkSHA256==nil))
        }
    }
    public struct Frame:Codable,Sendable,Equatable {
        public let lat,lon:Double?
        public let altM,headingDeg:Double
        public let aircraft,weather,daylight:String
        public let shotId:Int
        public let orbit:CameraInput.Saved?
        public let conditions:Conditions?
        public let appearance:Appearance?
        public init(location:SIMD2<Double>?,altM:Double,headingDeg:Double,aircraft:FlightAirframe,
                    weather:Weather,daylight:Daylight,shot:FlightCameraMode,orbit:CameraInput.Saved?=nil,conditions:Conditions?=nil,appearance:Appearance?=nil) {
            self.lat=location?.x;self.lon=location?.y;self.altM=altM;self.headingDeg=headingDeg
            self.aircraft=aircraft.rawValue;self.weather=weather.rawValue;self.daylight=daylight.rawValue;self.shotId=shot.rawValue;self.orbit=orbit;self.conditions=conditions;self.appearance=appearance
        }
        var valid:Bool {
            guard let mode=FlightCameraMode(rawValue:shotId),orbit?.valid(for:mode) ?? true,conditions?.valid ?? true,appearance?.valid ?? true else {return false}
            return (lat == nil)==(lon == nil) && (lat.map {(-90...90).contains($0)} ?? true)
                && (lon.map {(-180...180).contains($0)} ?? true)
                && (-1_000...100_000).contains(altM) && (0...360).contains(headingDeg)
                && FlightAirframe(rawValue:aircraft) != nil && Weather(rawValue:weather) != nil
                && Daylight(rawValue:daylight) != nil && FlightCameraMode(rawValue:shotId) != nil
        }
    }
    public struct Photo:Codable,Sendable,Equatable {
        public let id:UUID
        public let captured:Double
        public let width,height:Int
        public let frame:Frame
        let version:Int
        let hasReceipt:Bool?
    }
    public struct Revisit:Sendable {
        public let position:SIMD3<Double>
        public let yaw:Double
        public let aircraft:FlightAirframe
        public let weather:Weather
        public let daylight:Daylight
        public let camera:FlightCameraMode
        public let orbit:CameraInput.Saved?
        public let conditions:Conditions?
        public let subject:SurveyCamera.Subject?
    }
    public static func revisit(_ photo:Photo,anchor:GeoAnchor,mesh:GroundMesh,
                               aircraft preferred:FlightAirframe?=nil)throws -> Revisit {
        let f=photo.frame
        guard f.valid,let lat=f.lat,let lon=f.lon,let aircraft=FlightAirframe(rawValue:f.aircraft),
              preferred==nil || aircraft==preferred,
              let point=anchor.world(latitude:lat,longitude:lon),let ground=mesh.height(at:point),
              let weather=Weather(rawValue:f.weather),let daylight=Daylight(rawValue:f.daylight),
              let camera=FlightCameraMode(rawValue:f.shotId) else {throw Issue.badFrame}
        var subject:SurveyCamera.Subject?
        if let saved=f.conditions?.subject {
            guard let point=anchor.world(latitude:saved.latitude,longitude:saved.longitude),
                  let elevation=saved.elevation ?? mesh.height(at:point) else {throw Issue.badFrame}
            subject=SurveyCamera.Subject(point:point,elevation:elevation,fov:saved.fov)
        }
        return Revisit(position:SIMD3(point.x,max(ground+65,f.altM),point.y),yaw:-f.headingDeg * .pi/180,
                       aircraft:aircraft,weather:weather,daylight:daylight,camera:camera,orbit:f.orbit,conditions:f.conditions,subject:subject)
    }
    public enum Issue:Error {case badFrame,badImage,badRecord,unsafeFolder}
    public let directory:URL
    public init(directory:URL) throws {
        guard directory.isFileURL else {throw Issue.unsafeFolder}
        let d=directory.standardizedFileURL.resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at:d,withIntermediateDirectories:true)
        guard (try d.resourceValues(forKeys:[.isDirectoryKey])).isDirectory==true else {throw Issue.unsafeFolder}
        self.directory=d
    }
    public func save(original:Data,thumbnail:Data,frame:Frame,captured:Date=Date(),
                     receipt:((Photo)throws -> Data)?=nil) throws -> Photo {
        guard frame.valid,captured.timeIntervalSince1970.isFinite else {throw Issue.badFrame}
        let size=try Self.png(original,maxSide:4096,maxBytes:64*1024*1024)
        _=try Self.png(thumbnail,maxSide:560,maxBytes:2*1024*1024)
        let p=Photo(id:UUID(),captured:captured.timeIntervalSince1970*1000,width:size.x,height:size.y,frame:frame,version:1,
                    hasReceipt:receipt == nil ? nil : true)
        let scratch=directory.appendingPathComponent(".pending-"+p.id.uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:scratch,withIntermediateDirectories:false)
        defer {try? FileManager.default.removeItem(at:scratch)}
        try JSONEncoder().encode(p).write(to:scratch.appendingPathComponent("photo.json"),options:.withoutOverwriting)
        if let receipt {
            let data=try receipt(p)
            guard (1...16_384).contains(data.count) else {throw Issue.badRecord}
            try data.write(to:scratch.appendingPathComponent("receipt.json"),options:.withoutOverwriting)
        }
        try original.write(to:scratch.appendingPathComponent("original.png"),options:.withoutOverwriting)
        try thumbnail.write(to:scratch.appendingPathComponent("thumbnail.png"),options:.withoutOverwriting)
        try FileManager.default.moveItem(at:scratch,to:path(p.id))
        return p
    }
    public func list() throws -> [Photo] {
        try FileManager.default.contentsOfDirectory(atPath:directory.path).compactMap { name in
            guard let id=UUID(uuidString:name),id.uuidString==name else {return nil}
            return try? photo(id)
        }.sorted { $0.captured==$1.captured ? $0.id.uuidString<$1.id.uuidString : $0.captured>$1.captured }
    }
    public func photo(_ id:UUID)throws -> Photo {
        let base=try verified(id)
        let d=try Self.read(base.appendingPathComponent("photo.json"),max:16_384)
        let p=try JSONDecoder().decode(Photo.self,from:d)
        guard p.id==id,p.version==1,p.frame.valid,p.captured.isFinite,(1...4096).contains(p.width),
              (1...4096).contains(p.height) else {throw Issue.badRecord}
        return p
    }
    /// An asynchronous restore must not use a deleted or edited gallery record.
    /// Use the same bounded, local-only read as the viewer and compare before commit.
    public func confirm(_ expected:Photo)throws -> Photo {
        let saved=try photo(expected.id)
        guard saved==expected else {throw Issue.badRecord}
        return saved
    }
    public func image(_ id:UUID,thumbnail:Bool=false)throws -> Data {
        let p=try photo(id),base=try verified(id)
        let limit=thumbnail ? 2*1024*1024 : 64*1024*1024
        let bytes=try Self.read(base.appendingPathComponent(thumbnail ? "thumbnail.png" : "original.png"),max:limit)
        let size=try Self.png(bytes,maxSide:thumbnail ? 560 : 4096,maxBytes:limit)
        guard thumbnail || size==SIMD2(p.width,p.height) else {throw Issue.badImage}
        return bytes
    }
    public func remove(_ id:UUID) throws {
        let record=try photo(id)
        let base=try verified(id)
        var expected=["photo.json","original.png","thumbnail.png"]
        if record.hasReceipt==true {expected.append("receipt.json")}
        guard Set(try FileManager.default.contentsOfDirectory(atPath:base.path))==Set(expected)
        else {throw Issue.unsafeFolder}
        for name in expected {
            let meta=try base.appendingPathComponent(name).resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
            guard meta.isRegularFile==true,meta.isSymbolicLink != true else {throw Issue.unsafeFolder}
        }
        let dst=directory.appendingPathComponent(".removed-"+UUID().uuidString,isDirectory:true)
        try FileManager.default.moveItem(at:base,to:dst)
        for name in expected {try FileManager.default.removeItem(at:dst.appendingPathComponent(name))}
        try FileManager.default.removeItem(at:dst)
    }
    private func path(_ id:UUID)->URL {directory.appendingPathComponent(id.uuidString,isDirectory:true)}
    private func verified(_ id:UUID)throws -> URL {
        let d=path(id)
        let v=try d.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
        guard d.resolvingSymlinksInPath().path==d.path,v.isDirectory==true,v.isSymbolicLink != true
        else {throw Issue.unsafeFolder}
        return d
    }
    private static func read(_ url:URL,max:Int)throws -> Data {
        let info=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,let size=info.fileSize,(1...max).contains(size)
        else {throw Issue.badRecord}
        let f=try FileHandle(forReadingFrom:url)
        defer {try? f.close()}
        let d=try f.read(upToCount:size+1) ?? Data()
        guard d.count==size else {throw Issue.badRecord}
        return d
    }
    // Bounded container admission; Apple ImageIO supplies actual live encoding/decoding.
    private static func png(_ data:Data,maxSide:Int,maxBytes:Int)throws -> SIMD2<Int> {
        guard (45...maxBytes).contains(data.count) else {throw Issue.badImage}
        let h=Array(data.prefix(24))
        guard h.prefix(16).elementsEqual([137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82]),
              data.suffix(12).elementsEqual([0,0,0,0,73,69,78,68,174,66,96,130])
        else {throw Issue.badImage}
        func word(_ start:Int)->Int {(start..<start+4).reduce(0){($0<<8)|Int(h[$1])}}
        let x=word(16),y=word(20)
        guard (1...maxSide).contains(x),(1...maxSide).contains(y) else {throw Issue.badImage}
        return SIMD2(x,y)
    }
}
