// Livery catalog and finish normalization ported from Felix Yang's MIT Tailfin.
import Foundation

public struct AircraftFinish: Encodable, Sendable, Equatable {
    public enum Scheme:String,CaseIterable,Sendable {
        case cobalt,midnight,glacier,meridian
        public var name:String {
            switch self {case .cobalt:"Cobalt Sprint";case .midnight:"Midnight Gold";case .glacier:"Glacier";case .meridian:"Meridian"}
        }
        fileprivate var baseAndFoil:(UInt32,UInt32) {
            switch self {
            case .cobalt:(0x16316b,0xffbc57)
            case .midnight:(0x10243e,0xefc082)
            case .glacier:(0x074657,0xaefff2)
            case .meridian:(0x76172e,0xffc49a)
            }
        }
    }
    public struct Mark:Codable,Sendable,Equatable {
        public let visible:Bool,text:String
    }
    private struct Raw:Decodable {
        struct Mark:Decodable {let visible:Bool,text:String}
        let livery:String?
        let airline,github,x:Mark?
        enum CodingKeys:String,CodingKey {case livery,airline,github,x}
        init(from decoder:any Decoder)throws {
            let c=try decoder.container(keyedBy:CodingKeys.self)
            livery=try? c.decode(String.self,forKey:.livery)
            airline=try? c.decode(Mark.self,forKey:.airline)
            github=try? c.decode(Mark.self,forKey:.github)
            x=try? c.decode(Mark.self,forKey:.x)
        }
    }
    public let livery:String
    public let airline,github,x:Mark
    public let tailLetters:String
    private let scheme:Scheme
    private let aircraft:FlightAirframe
    var paintAirframe:FlightAirframe {aircraft}
    private static let space=CharacterSet(charactersIn:"\t\n\u{000B}\u{000C}\r \u{00A0}\u{1680}\u{2000}\u{2001}\u{2002}\u{2003}\u{2004}\u{2005}\u{2006}\u{2007}\u{2008}\u{2009}\u{200A}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}")
    enum CodingKeys:String,CodingKey {case livery,airline,github,x,tailLetters}
    public enum Issue:LocalizedError {
        case input,unbound
        public var errorDescription:String? {
            self == .input ? "Invalid or oversized aircraft finish file." :
                "Local paint accents require an A350 GLB with Nacelle or Gold materials; procedural skins are not supported."
        }
    }
    public static func read(_ url:URL,aircraft:FlightAirframe)throws -> Self {
        let info=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,(1...16_384).contains(info.fileSize ?? 0)
        else {throw Issue.input}
        let f=try FileHandle(forReadingFrom:url)
        defer {try? f.close()}
        let data=try f.read(upToCount:16_385) ?? Data()
        guard data.count<=16_384,(try? JSONSerialization.jsonObject(with:data,options:.fragmentsAllowed)) != nil else {throw Issue.input}
        return Self(aircraft:aircraft,data:data)
    }
    public static func schemes(_ aircraft:FlightAirframe)->[Scheme] {
        [aircraft == .light ? .cobalt : .midnight,.glacier,.meridian]
    }
    public static func factory(_ aircraft:FlightAirframe)->Self {
        Self(aircraft:aircraft,data:Data("{}".utf8))
    }
    public func matching(_ value:AircraftFinish)->Bool {
        livery==value.livery && airline==value.airline && github==value.github && x==value.x
    }
    public enum Slot:Int, CaseIterable, Sendable {
        case airline,github,x
        public var limit:Int { [24,39,15][rawValue] }
        private var format:String {
            [#"(?s)\A(?=.*[\p{L}\p{N}])[^\p{Cc}\p{Cf}\p{Cs}]+\z"#,
             #"\A[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*\z"#,#"\A[A-Za-z0-9_]+\z"#][rawValue]
        }
        public func clean(_ input:String)->String {
            var text=input.precomposedStringWithCanonicalMapping.trimmingCharacters(in:AircraftFinish.space)
            if self == .airline {
                return text.unicodeScalars.split(whereSeparator:AircraftFinish.space.contains).map(String.init).joined(separator:" ")
            }
            if text.first=="@" {text.removeFirst()}
            return text
        }
        public func valid(_ input:String)->Bool {
            let text=clean(input)
            return text.unicodeScalars.count<=limit && text.range(of:format,options:.regularExpression) != nil
        }
    }
    public struct Draft: Codable, Sendable {
        public struct Entry:Codable,Sendable {
            public var visible:Bool,text:String
            public init(_ visible:Bool,_ text:String){self.visible=visible;self.text=text}
        }
        public var livery:String
        public var airline,github,x:Entry
        public init(_ finish:AircraftFinish){
            livery=finish.livery
            airline=Entry(finish.airline.visible,finish.airline.text)
            github=Entry(finish.github.visible,finish.github.text)
            x=Entry(finish.x.visible,finish.x.text)
        }
        public subscript(_ slot:Slot)->Entry {
            get {switch slot {case .airline:airline;case .github:github;case .x:x}}
            set {switch slot {case .airline:airline=newValue;case .github:github=newValue;case .x:x=newValue}}
        }
        public var invalid:[Slot] {Slot.allCases.filter {self[$0].visible && !$0.valid(self[$0].text)}}
        public mutating func hide(){for slot in Slot.allCases {self[slot].visible=false}}
        public mutating func preset(creator:Bool) {
            airline=Entry(true,creator ? "FELIX YANG" : "TAILFIN")
            github=Entry(creator,"felixpy")
            x=Entry(creator,"gofelixpy")
        }
        public func finish(_ aircraft:FlightAirframe)throws -> AircraftFinish {
            guard invalid.isEmpty,AircraftFinish.schemes(aircraft).contains(where:{$0.rawValue==livery})
            else {throw Issue.input}
            return AircraftFinish(aircraft:aircraft,data:try JSONEncoder().encode(self))
        }
    }
    public init(aircraft:FlightAirframe,data:Data) {
        let raw=try? JSONDecoder().decode(Raw.self,from:data)
        let allowed=Self.schemes(aircraft)
        let parsed=raw?.livery.flatMap(Scheme.init(rawValue:))
        scheme=allowed.first(where:{$0==parsed}) ?? allowed[0]
        livery=scheme.rawValue
        self.aircraft=aircraft
        func normalize(_ value:Raw.Mark?,_ slot:Int,_ factory:String)->Mark {
            guard let value else {return Mark(visible:true,text:factory)}
            let field=Slot(rawValue:slot)!
            guard field.valid(value.text) else {return Mark(visible:false,text:"")}
            let text=field.clean(value.text)
            return Mark(visible:value.visible,text:text)
        }
        airline=normalize(raw?.airline,0,"FELIX YANG")
        github=normalize(raw?.github,1,"felixpy")
        x=normalize(raw?.x,2,"gofelixpy")
        tailLetters=Self.initials(airline.text)
    }
    public static func initials(_ name:String)->String {
        let upper=name.uppercased()
        let regex=try! NSRegularExpression(pattern:#"[\p{L}\p{N}]+"#)
        let words=regex.matches(in:upper,range:NSRange(upper.startIndex...,in:upper))
            .compactMap {Range($0.range,in:upper).map {upper[$0].unicodeScalars}}
        guard let first=words.first else {return ""}
        if words.count<2 {return String(String.UnicodeScalarView(first.prefix(2)))}
        return String(first.prefix(1))+String(words.last!.prefix(1))
    }
    /// Exact named A350 non-texture accents. Procedural skin and decals are not emulated.
    public func accent(_ material:String?)->SIMD3<Float>? {
        guard aircraft == .heavy else {return nil}
        let hex:UInt32
        switch material {case "Nacelle":hex=scheme.baseAndFoil.0;case "Gold":hex=scheme.baseAndFoil.1;default:return nil}
        func linear(_ shift:UInt32)->Float {
            let v=Double((hex>>shift)&255)/255
            return Float(v<=0.04045 ? v/12.92 : pow((v+0.055)/1.055,2.4))
        }
        return SIMD3(linear(16),linear(8),linear(0))
    }
}
