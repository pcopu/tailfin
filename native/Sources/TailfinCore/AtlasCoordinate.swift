// Provider-free counterpart of Felix Yang's MIT Tailfin global-geocoder.ts and overflight.ts.
import Foundation

public struct AtlasCoordinate:Sendable,Codable {
    /// Browser identity is intentionally rounded independently of the flown fix.
    public var id:String {"coord-"+Self.fixed(lat,digits:4,width:1,signed:true)+"-"+Self.fixed(lon,digits:4,width:1,signed:true)}
    public let lat,lon:Double
    public let polarClamped:Bool
    public let formatted:String
    private static let dms = try! NSRegularExpression(pattern:#"^([NSEW])?\s*([+-]?[0-9]{1,3})\s*[°º]\s*([0-9]{1,2}(?:\.[0-9]+)?)\s*(?:['’′]\s*(?:([0-9]{1,2}(?:\.[0-9]+)?)\s*["”″]?)?)?\s*([NSEW])?$"#,options:.caseInsensitive)
    private static let dec = try! NSRegularExpression(pattern:#"^([NSEW])?\s*([+-]?(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+))\s*[°º]?\s*([NSEW])?$"#,options:.caseInsensitive)
    private static let delimiters = try! NSRegularExpression(pattern:"[,;/]")
    private static let trailing = try! NSRegularExpression(pattern:#"^(.+?[NSEW])\s+(.+)$"#,options:.caseInsensitive)
    private static let leading = try! NSRegularExpression(pattern:#"^([NSEW]\s*[^NSEW]+?)\s+([NSEW]\s*.+)$"#,options:.caseInsensitive)

    private static func pieces(_ r:NSRegularExpression,_ input:String)->[String?]? {
        guard let m=r.firstMatch(in:input,range:NSRange(input.startIndex...,in:input)) else {return nil}
        return (0..<m.numberOfRanges).map {Range(m.range(at:$0),in:input).map {String(input[$0])}}
    }
    private static func trim(_ text:String)->String {text.trimmingCharacters(in:.whitespacesAndNewlines)}
    private static func axis(_ text:String)->(Double,String?)? {
        let token=trim(text)
        let d=pieces(dms,token),c=d ?? pieces(dec,token)
        guard let c,let raw=c[2].flatMap(Double.init),raw.isFinite else {return nil}
        let pre=c[1],post=c[d==nil ? 3:5]
        guard pre==nil || post==nil else {return nil}
        let h=(pre ?? post)?.uppercased()
        var value=raw
        if d != nil {
            guard let minute=c[3].flatMap(Double.init),(0..<60).contains(minute) else {return nil}
            let second=c[4].flatMap(Double.init) ?? 0
            guard (0..<60).contains(second) else {return nil}
            value=(raw<0 ? -1:1)*(abs(raw)+minute/60+second/3600)
        }
        if h=="S" || h=="W" {value = -abs(value)}
        if h=="N" || h=="E" {value=abs(value)}
        return (value,h)
    }
    public static func parse(_ input:String)->Self? {
        guard input.utf8.count<=4096 else {return nil}
        let clean=trim(input).unicodeScalars.map { ch in
            (0xff01...0xff5e).contains(ch.value) ? String(UnicodeScalar(ch.value-0xfee0)!):String(ch)
        }.joined()
        guard (3...80).contains(clean.utf16.count) else {return nil}
        let separated=delimiters.stringByReplacingMatches(in:clean,range:NSRange(clean.startIndex...,in:clean),withTemplate:"\u{1F}")
            .components(separatedBy:"\u{1F}").map(trim).filter {!$0.isEmpty}
        guard separated.count<=2 else {return nil}
        let pair:[String]
        if separated.count==2 {pair=separated}
        else if let t=pieces(trailing,clean),let first=t[1],let second=t[2],trim(first).utf16.count>1 {
            pair=[first,second]
        } else if let t=pieces(leading,clean),let first=t[1],let second=t[2] {pair=[first,second]}
        else {pair=clean.split(whereSeparator:\.isWhitespace).map(String.init)}
        guard pair.count==2,let a=axis(pair[0]),let b=axis(pair[1]) else {return nil}
        func latHem(_ h:String)->Bool {h=="N" || h=="S"}
        let latitude:Double,longitude:Double
        if let ah=a.1,let bh=b.1 {
            guard latHem(ah) != latHem(bh) else {return nil}
            (latitude,longitude)=latHem(ah) ? (a.0,b.0):(b.0,a.0)
        } else {
            if let x=a.1,!latHem(x) {return nil}
            if let x=b.1,latHem(x) {return nil}
            (latitude,longitude)=(a.0,b.0)
        }
        return from(latitude:latitude,longitude:longitude)
    }
    public static func from(latitude:Double,longitude:Double)->Self? {
        guard abs(latitude)<=90,abs(longitude)<=180 else {return nil}
        let clamped=min(85,max(-85,latitude))
        guard let text=display(latitude:clamped,longitude:longitude,precise:false) else {return nil}
        return Self(lat:clamped,lon:longitude,polarClamped:abs(latitude)>85,formatted:text)
    }

    /// Stored coordinates contain only canonical numeric input, never an
    /// arbitrary title, link, weather or launch override supplied by a file.
    public struct Fix:Codable,Sendable,Equatable {
        public let lat,lon:Double
        public let polarClamped:Bool
        public var coordinate:AtlasCoordinate? {
            guard (-85...85).contains(lat),(-180...180).contains(lon),
                  !polarClamped || abs(lat)==85,
                  let formatted=AtlasCoordinate.display(latitude:lat,longitude:lon,precise:false)
            else {return nil}
            return AtlasCoordinate(lat:lat,lon:lon,polarClamped:polarClamped,formatted:formatted)
        }
    }
    public var fix:Fix {Fix(lat:lat,lon:lon,polarClamped:polarClamped)}

    private static func fixed(_ a:Double,digits:Int,width:Int,signed:Bool=false)->String {
        let scale:UInt64=digits==5 ? 100_000:digits==4 ? 10_000:1_000
        // JS toFixed rounds the exact binary64 rational, not Double*scale.
        let bits=abs(a).bitPattern,shift=1075-Int((bits>>52)&0x7ff)
        let n=((bits & 0x000f_ffff_ffff_ffff) | (1<<52)).multipliedFullWidth(by:scale)
        func right(_ amount:Int)->UInt64 {
            amount>=64 ? n.high>>(amount-64) : (n.high<<(64-amount)) | (n.low>>amount)
        }
        let integer=right(shift)+(right(shift-1)&1)
        let whole=String(integer/scale),fraction=String(integer%scale)
        return (signed && a<0 ? "-":"")+String(repeating:"0",count:max(0,width-whole.count))+whole+"." +
            String(repeating:"0",count:digits-fraction.count)+fraction
    }

    /// Original Atlas landmarks use three places. Typed fixes and the Flyby
    /// review show five, so nearby points don't look like the same destination.
    public static func display(latitude:Double,longitude:Double,precise:Bool=true)->String? {
        guard abs(latitude)<=90,abs(longitude)<=180 else {return nil}
        let digits=precise ? 5:3
        return fixed(latitude,digits:digits,width:2)+(latitude>=0 ? "°N ":"°S ") +
            fixed(longitude,digits:digits,width:3)+(longitude>=0 ? "°E":"°W")
    }

    public func destination()->LocalAtlas.Destination? {
        let degree=Double.pi/180,heading=335.0,alt=6000.0
        let az=(heading+180)*degree,arc=(1.52*alt)/6_371_008.8,y=lat*degree
        let start=asin(sin(y)*cos(arc)+cos(y)*sin(arc)*cos(az))
        let x=atan2(sin(az)*sin(arc)*cos(y),cos(arc)-sin(y)*sin(start))
        let lat0=max(-85,min(85,start/degree)),lon0=(lon+x/degree+540).truncatingRemainder(dividingBy:360)-180
        guard let anchor=GeoAnchor(latitude:lat0,longitude:lon0),let local=anchor.world(latitude:lat,longitude:lon) else {return nil}
        let target=LocalAtlas.Launch.Target(x:local.x,z:local.y,fov:26,elevation:nil)
        func launch(_ bearing:Double)->LocalAtlas.Launch {
            .init(lat:lat0,lon:lon0,altM:alt,headingDeg:bearing,cloudCoverage:0.24,sunElevation:32,
                  sunAzimuth:(bearing+113).truncatingRemainder(dividingBy:360),weather:"clear-alpine",target:target)
        }
        let region=polarClamped ? "POLAR":"WGS84"
        return .init(id:id,name:formatted,region:region,category:"",label:formatted,
                     localizedRegion:polarClamped ? "Clamped to ±85° Web Mercator":"Direct WGS-84 fix",
                     countryEN:"",countryZH:"",icao:nil,continent:nil,ocean:nil,aliases:[],localizedAliases:[],
                     lat:lat,lon:lon,headingDeg:heading,recommendedAltM:alt,featuredRank:0,
                     launch:launch((heading+52).truncatingRemainder(dividingBy:360)),direct:launch(heading))
    }
}
