// Coordinate and framed flight-code codecs from Felix Yang's MIT Tailfin flyby-link and flight-code.
import Foundation

public enum FlightPlaceCode {
    public static func encode(_ coordinates:SIMD2<Double>)->String? {
        guard (-85...85).contains(coordinates.x),(-180...180).contains(coordinates.y) else {return nil}
        return "tf:version=1;lat="+field(coordinates.x)+";lon="+field(coordinates.y)
    }

    private static func field(_ value:Double,_ digits:Int=5)->String {
        if digits==0 {return String(Int(value.rounded()))}
        let scale=pow(10,Double(digits)),absolute=abs(value),whole=floor(absolute*scale),half=whole+0.5
        let tie=(-half).addingProduct(absolute,scale)==0
        let printable=tie ? (value<0 ? -1.0 : 1.0)*(whole+1)/scale : value
        var word=String(format:"%.*f",locale:Locale(identifier:"en_US_POSIX"),digits,printable)
        while word.last=="0" {word.removeLast()}
        if word.last=="." {word.removeLast()}
        return word=="-0" ? "0" : word
    }

    public static func encodeFrame(_ f:Frame)->String {
        func angle(_ degrees:Double)->String {
            let rounded=(Double(field(degrees,2)) ?? 0).truncatingRemainder(dividingBy:360)
            return field(rounded<0 ? rounded+360 : rounded,2)
        }
        var fields=["version=1","lat="+field(f.lat),"lon="+field(f.lon),"alt="+field(f.altM,0),
                    "hdg="+angle(f.headingDeg),"aircraft="+f.aircraft,"shot="+String(f.shotId),
                    "weather="+f.weather,"cloud="+field(f.cloudCoverage,3),"sunEl="+field(f.sunElevation,2),
                    "sunAz="+angle(f.sunAzimuth)]
        if let v=f.view {
            fields+=["yaw="+field(v.yaw),"pitch="+field(v.pitch),"zoom="+field(v.zoom)]
            if let t=v.target,(f.shotId==6 || f.shotId==7),hypot(t.x,t.z)<=250_000 {
                fields+=["targetX="+field(t.x,1),"targetZ="+field(t.z,1),"fov="+field(t.fov,3)]
                if let h=t.elevation {fields.append("elev="+field(h,1))}
            }
        }
        return "tf:"+fields.joined(separator:";")
    }

    public struct Frame:Encodable,Sendable {
        public struct Orbit:Encodable,Sendable {
            public struct Target:Encodable,Sendable {public let x,z,fov:Double;public let elevation:Double?}
            public let yaw,pitch,zoom:Double
            public let target:Target?
        }
        public let lat,lon,altM,headingDeg:Double
        public let aircraft:String
        public let shotId:Int
        public let weather:String
        public let cloudCoverage,sunElevation,sunAzimuth:Double
        public let view:Orbit?
        public var airframe:FlightAirframe {aircraft=="sr22t" ? .light : .heavy}
    }

    /// Build a bounded share from actual local flight state, without sending it.
    public static func share(location:SIMD2<Double>,altitude:Double,heading:Double,airframe:FlightAirframe,
                             weather:Weather,coverage:Double,sun:SIMD2<Double>,camera:CameraInput,
                             target:FlightAlbum.Conditions.Subject?=nil)->String? {
        guard (-85...85).contains(location.x),(-180...180).contains(location.y),altitude.isFinite,
              (0...360).contains(heading),(0.05...0.95).contains(coverage),
              (-12...65).contains(sun.x),(0...360).contains(sun.y),camera.saved.valid(for:camera.mode)
        else {return nil}
        var fixedTarget:Frame.Orbit.Target?
        if let target,(camera.mode == .survey || camera.mode == .formation) {
            guard target.valid,let start=GeoAnchor(latitude:location.x,longitude:location.y),
                  let p=start.world(latitude:target.latitude,longitude:target.longitude),
                  hypot(p.x,p.y)<=250_000 else {return nil}
            fixedTarget=Frame.Orbit.Target(x:p.x,z:p.y,fov:target.fov,elevation:target.elevation)
        }
        let orbit=Frame.Orbit(yaw:camera.saved.yaw,pitch:camera.saved.pitch,zoom:camera.saved.zoom,target:fixedTarget)
        let frame=Frame(lat:location.x,lon:location.y,altM:max(4000,min(12000,altitude)),headingDeg:heading,
                        aircraft:airframe == .light ? "sr22t" : "a350-1000",shotId:camera.mode.rawValue,weather:weather.rawValue,
                        cloudCoverage:coverage,sunElevation:sun.x,sunAzimuth:sun.y,view:orbit)
        return encodeFrame(frame)
    }

    /// Pasted links are data only, not browser or geocoding actions.
    private static func fields(_ raw:String)->[String:String]? {
        guard raw.utf16.count<=2048 else {return nil}
        var input=raw.trimmingCharacters(in:.whitespacesAndNewlines)
        input=input.replacingOccurrences(of:"(?i)^#tailfin\\s+|\\s+#tailfin$",with:"",options:.regularExpression)
        if input.hasPrefix("?") || ["http://","https://"].contains(where:input.lowercased().hasPrefix) {
            guard let url=URLComponents(string:input.hasPrefix("?") ? "https://tailfin.invalid/"+input : input),
                  let entries=url.queryItems?.filter({$0.name=="flight"}),entries.count==1,
                  let code=entries[0].value else {return nil}
            input=code
        }
        guard input.hasPrefix("tf:"),input.utf16.count<=512 else {return nil}
        var fields=[String:String]()
        for token in input.dropFirst(3).split(separator:";",omittingEmptySubsequences:false) {
            let bits=token.split(separator:"=",omittingEmptySubsequences:false)
            guard bits.count==2,
                  bits[0].range(of:#"\A[a-z][a-zA-Z0-9]*\z"#,options:.regularExpression) != nil,
                  bits[1].range(of:#"\A[a-zA-Z0-9._-]+(?:,[a-zA-Z0-9._-]+)*\z"#,options:.regularExpression) != nil,
                  fields.updateValue(String(bits[1]),forKey:String(bits[0]))==nil else {return nil}
        }
        return fields["version"]=="1" ? fields : nil
    }

    private static func number(_ fields:[String:String],_ name:String,_ range:ClosedRange<Double>)->Double? {
        guard let value=fields[name],value.range(of:#"\A-?[0-9]{1,9}(?:\.[0-9]{1,8})?\z"#,options:.regularExpression) != nil,
              let n=Double(value),range.contains(n) else {return nil}
        return n
    }

    private static func safeLandmarkID(_ value:String)->Bool {
        value.range(of:#"\A[a-z0-9][a-z0-9-]{0,99}\z"#,options:.regularExpression) != nil
    }

    public static func landmarkID(_ raw:String)->String? {
        guard raw.utf16.count<=2048 else {return nil}
        var input=raw.trimmingCharacters(in:.whitespacesAndNewlines)
        input=input.replacingOccurrences(of:"(?i)^#tailfin\\s+|\\s+#tailfin$",with:"",options:.regularExpression)
        if safeLandmarkID(input) {return input}
        guard let f=fields(raw),let id=f["landmark"],safeLandmarkID(id) else {return nil}
        let conflict=["lat","lon","alt","hdg","aircraft","shot","weather","cloud","sunEl","sunAz",
                      "yaw","pitch","zoom","targetX","targetZ","fov","elev"]
        guard conflict.allSatisfy({f[$0]==nil}) else {return nil}
        return id
    }

    public static func landmarkCode(_ id:String)->String? {
        guard safeLandmarkID(id) else {return nil}
        return "tf:version=1;landmark="+id
    }

    public static func decode(_ raw:String)->SIMD2<Double>? {
        guard let f=fields(raw),f.count==3,let lat=number(f,"lat",-85...85),let lon=number(f,"lon",-180...180) else {return nil}
        return SIMD2(lat,lon)
    }

    public static func decodeFrame(_ raw:String)->Frame? {
        guard let f=fields(raw) else {return nil}
        let orbitKeys=["yaw","pitch","zoom"],targetKeys=["targetX","targetZ","fov","elev"]
        guard Set(f.keys).isSubset(of:Set(["version","lat","lon","alt","hdg","aircraft","shot","weather","cloud","sunEl","sunAz"]+orbitKeys+targetKeys)),
              let lat=number(f,"lat",-85...85),let lon=number(f,"lon",-180...180),
              let alt=number(f,"alt",4000...12000),let hdg=number(f,"hdg",0...360),
              let aircraft=f["aircraft"],["sr22t","a350-1000"].contains(aircraft),
              let shot=number(f,"shot",1...7),shot==shot.rounded(.towardZero),
              let weather=f["weather"],Weather(rawValue:weather) != nil,
              let cloud=number(f,"cloud",0.05...0.95),let sunEl=number(f,"sunEl",-12...65),let sunAz=number(f,"sunAz",0...360)
        else {return nil}
        let framing=shot==6 || shot==7
        let hasTarget=targetKeys.contains { f[$0] != nil }
        var view:Frame.Orbit?
        if hasTarget || orbitKeys.contains(where:{f[$0] != nil}) {
            guard let yaw=number(f,"yaw",-3.142...3.142),let pitch=number(f,"pitch",-1.571...1.571),
                  let zoom=number(f,"zoom",framing ? 0.05...19 : 0.62...2.15) else {return nil}
            var target:Frame.Orbit.Target?
            if hasTarget {
                guard framing,let x=number(f,"targetX",-250_000...250_000),let z=number(f,"targetZ",-250_000...250_000),
                      hypot(x,z)<=250_001,let fov=number(f,"fov",3...64) else {return nil}
                let elevation=number(f,"elev",-500...10_000)
                guard f["elev"]==nil || elevation != nil else {return nil}
                target=Frame.Orbit.Target(x:x,z:z,fov:fov,elevation:elevation)
            }
            view=Frame.Orbit(yaw:yaw,pitch:pitch,zoom:zoom,target:target)
        }
        return Frame(lat:lat,lon:lon,altM:alt,headingDeg:hdg,aircraft:aircraft,shotId:Int(shot),weather:weather,
                     cloudCoverage:cloud,sunElevation:sunEl,sunAzimuth:sunAz,view:view)
    }
}
