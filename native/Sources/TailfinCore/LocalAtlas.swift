// Offline catalog/search counterpart of Felix Yang's MIT Tailfin Atlas.
// Catalog records are supplied locally, not bundled or retrieved from providers.
import Foundation

public struct LocalAtlas:Sendable {
    public static let locales=["en","zh-CN","zh-TW","ja","ko","fr","de","es","pt-BR","it","nl","pl","ru"]
    public struct Filter:Decodable,Encodable,Sendable {public let id,label:String}
    public enum Mode:String,CaseIterable,Sendable {
        case chase,survey,formation
        var shot:Int { self == .chase ? 1 : self == .survey ? 6 : 7 }
    }
    public struct Destination:Decodable,Encodable,Sendable {
        public let id,name,region,category,label,localizedRegion,countryEN,countryZH:String
        public let icao,continent,ocean:String?
        public let aliases,localizedAliases:[String]
        public let lat,lon,headingDeg,recommendedAltM:Double
        public let featuredRank:Int
        public let launch:Launch
        public let direct:Launch?
        public var coordinateFix:AtlasCoordinate.Fix? {
            guard let fix=AtlasCoordinate.from(latitude:lat,longitude:lon),fix.id==id,fix.lat==lat else {return nil}
            return AtlasCoordinate.Fix(lat:lat,lon:lon,polarClamped:region=="POLAR")
        }
        public func frame(_ profile:FlightAirframe,mode:Mode)throws -> FlightPlaceCode.Frame {
            guard let selected=mode == .formation ? launch : direct else {throw Issue.invalid}
            return selected.frame(profile,mode:mode)
        }
    }
    public struct Launch:Decodable,Encodable,Equatable,Sendable {
        public struct Target:Decodable,Encodable,Equatable,Sendable {public let x,z,fov:Double;public let elevation:Double?}
        public let lat,lon,altM,headingDeg,cloudCoverage,sunElevation,sunAzimuth:Double
        public let weather:String
        public let target:Target
        public func frame(_ profile:FlightAirframe,mode:Mode = .formation)->FlightPlaceCode.Frame {
            FlightPlaceCode.Frame(lat:lat,lon:lon,altM:altM,headingDeg:headingDeg,
                aircraft:profile == .light ? "sr22t" : "a350-1000",shotId:mode.shot,weather:weather,
                cloudCoverage:cloudCoverage,sunElevation:sunElevation,sunAzimuth:sunAzimuth,
                view:.init(yaw:0.315,pitch:0.525,zoom:1,
                    target:mode == .chase ? nil : .init(x:target.x,z:target.z,fov:target.fov,elevation:target.elevation)))
        }
        var valid:Bool {
            (-85...85).contains(lat) && (-180...180).contains(lon)
                && (4000...12000).contains(altM) && (0...360).contains(headingDeg)
                && (0.05...0.95).contains(cloudCoverage) && (-12...65).contains(sunElevation) && (0...360).contains(sunAzimuth)
                && Weather(rawValue:weather) != nil && (3...64).contains(target.fov)
                && hypot(target.x,target.z)<=250_000 && (target.elevation.map {(-500...10_000).contains($0)} ?? true)
        }
    }
    private struct Manifest:Decodable {let schema:Int;let source,locale:String;let filters:[Filter];let destinations:[Destination]}
    private struct Indexed:Sendable {
        let item:Destination
        let primary:[String],names:[String],compact:[String]
        let id,region,corpus:String
    }
    private let index:[Indexed]
    private let labels:[String:String]
    public let locale:String
    public let destinations:[Destination]
    public let filters:[Filter]
    public enum Issue:LocalizedError {
        case invalid,terrain
        public var errorDescription:String? {
            switch self {case .invalid: "Invalid or unsupported local Tailfin Atlas catalog."
                         case .terrain: "This destination needs local terrain coverage. No provider was contacted."}
        }
    }
    public init(file:URL)throws {
        guard file.isFileURL else {throw Issue.invalid}
        let info=try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,let bytes=info.fileSize,(1...4_000_000).contains(bytes)
        else {throw Issue.invalid}
        let f=try FileHandle(forReadingFrom:file)
        defer {try? f.close()}
        let data=try f.read(upToCount:bytes+1) ?? Data()
        guard data.count==bytes else {throw Issue.invalid}
        let m=try JSONDecoder().decode(Manifest.self,from:data)
        guard m.schema==1,m.source=="522c6550e0181cd64bef41434d4a724f6037a105",
              Self.locales.contains(m.locale),
              (1...1000).contains(m.destinations.count),m.filters.count<=40,
              Set(m.destinations.map(\.id)).count==m.destinations.count,Set(m.filters.map(\.id)).count==m.filters.count,
              m.destinations.allSatisfy({ item in
                  item.id.range(of:#"\A[a-z0-9-]{1,100}\z"#,options:.regularExpression) != nil &&
                  !item.label.isEmpty && item.label.utf8.count<=240 && item.aliases.count<=40 && item.localizedAliases.count<=12
                    && (-90...90).contains(item.lat) && (-180...180).contains(item.lon) && item.launch.valid && (item.direct?.valid ?? true)
                    && (0...1000).contains(item.featuredRank)
              }) else {throw Issue.invalid}
        locale=m.locale;destinations=m.destinations;filters=m.filters
        labels=Dictionary(uniqueKeysWithValues:m.destinations.map {($0.id,$0.label)})
        index=m.destinations.map { p in
            let primary=[p.name,p.label]+(p.icao.map {[$0]} ?? [])
            let aliases=p.aliases+[p.countryEN,p.countryZH]+(p.ocean.map {[$0+" ocean"]} ?? [])+p.localizedAliases
            let names=Array(Set((primary+aliases).map(Self.normalize)))
            let region=Self.normalize(p.region)
            return Indexed(item:p,primary:primary.map(Self.normalize),names:names,
                compact:names.map {$0.replacingOccurrences(of:"\\s+",with:"",options:.regularExpression)},
                id:Self.normalize(p.id),region:region,corpus:(names.sorted()+[p.category,region]).joined(separator:" "))
        }
    }
    public func search(_ query:String="",filter:String="",limit:Int=1000)->[Destination] {
        let term=Self.normalize(String(query.prefix(160)).trimmingCharacters(in:.whitespacesAndNewlines))
        let tokens=term.split(whereSeparator:\.isWhitespace).map(String.init)
        let hits=index.enumerated().compactMap { ordinal,p -> (ordinal:Int,score:Int,item:Destination)? in
            let d=p.item
            guard filter.isEmpty || filter==d.continent || filter==d.ocean || filter==d.category else {return nil}
            if term.isEmpty {return (ordinal,-d.featuredRank,d)}
            let score:Int
            if p.id==term || p.primary.contains(term) {score=110}
            else if p.names.contains(term) {score=100}
            else if p.names.contains(where:{$0.hasPrefix(term)}) {score=82}
            else if p.region==term || p.names.contains(where:{$0.contains(term)}) {score=64}
            else if tokens.count>1 && tokens.allSatisfy({p.corpus.contains($0)}) {score=48}
            else if term.utf16.count>=3,term.range(of:#"\A[a-z0-9]+\z"#,options:.regularExpression) != nil,
                    p.compact.contains(where:{Self.subsequence(term,$0)}) {score=24}
            else {return nil}
            return (ordinal,score,d)
        }
        return Array(hits.sorted {$0.score==$1.score ? $0.ordinal<$1.ordinal : $0.score>$1.score}
            .prefix(max(0,min(1000,limit)))).map(\.item)
    }
    public func label(for id:String?)->String? {id.flatMap {labels[$0]}}

    /// Compare every route-bearing field, allowing only the original fields
    /// emitted as locale-specific wording to vary. Never prepare a flight from
    /// newly translated identities, positions, selections or weather.
    fileprivate func sameRouteCatalog(as original:LocalAtlas)->Bool {
        guard destinations.count==original.destinations.count,
              filters.map(\.id)==original.filters.map(\.id) else {return false}
        return zip(destinations,original.destinations).allSatisfy {a,b in
            a.id==b.id && a.name==b.name && a.region==b.region && a.category==b.category &&
            a.countryEN==b.countryEN && a.countryZH==b.countryZH && a.icao==b.icao &&
            a.continent==b.continent && a.ocean==b.ocean && a.aliases==b.aliases &&
            a.lat==b.lat && a.lon==b.lon && a.headingDeg==b.headingDeg && a.recommendedAltM==b.recommendedAltM &&
            a.featuredRank==b.featuredRank && a.launch==b.launch && a.direct==b.direct
        }
    }

    public func linked(_ ids:[String])->[Destination] {
        let catalog=Dictionary(uniqueKeysWithValues:destinations.map {($0.id,$0)})
        return ids.compactMap {catalog[$0]}
    }
    private static func normalize(_ value:String)->String {
        value.decomposedStringWithCompatibilityMapping.lowercased()
            .replacingOccurrences(of:#"(\p{Latin})\p{M}+"#,with:"$1",options:.regularExpression)
            .precomposedStringWithCanonicalMapping
    }
    private static func subsequence(_ needle:String,_ haystack:String)->Bool {
        var it=needle.utf16.makeIterator(),next=it.next()
        for code in haystack.utf16 where code==next {next=it.next();if next==nil {return true}}
        return false
    }
}

/// A local, all-or-nothing language set. The ordinary single-file Atlas is
/// unchanged; the opt-in directory takes no network or external asset action.
public struct AtlasLocaleCatalogs:Sendable {
    public let base:LocalAtlas
    private let catalogs:[String:LocalAtlas]

    public enum Issue:LocalizedError {
        case directory,locale(String)
        public var errorDescription:String? {
            switch self {
            case .directory:"Atlas translations require a regular local directory."
            case .locale(let locale):"Atlas translations for \(locale) are missing, invalid or do not match the same routes."
            }
        }
    }

    public init(base:LocalAtlas,directory:URL?=nil)throws {
        self.base=base
        guard let directory else {catalogs=[:];return}
        guard directory.isFileURL,
              let info=try? directory.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]),
              info.isDirectory==true,info.isSymbolicLink != true else {throw Issue.directory}
        var admitted=[String:LocalAtlas]()
        for locale in LocalAtlas.locales {
            guard let draft=try? LocalAtlas(file:directory.appendingPathComponent(locale+".json")),
                  draft.locale==locale,draft.sameRouteCatalog(as:base) else {throw Issue.locale(locale)}
            admitted[locale]=draft
        }
        catalogs=admitted
    }

    public func catalog(for locale:String)->LocalAtlas {catalogs[locale] ?? base}
}
