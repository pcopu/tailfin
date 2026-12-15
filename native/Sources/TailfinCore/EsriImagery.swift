import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Explicit licensed-session configuration; neither creates nor looks for credentials.
public struct EsriImagery: Sendable {
    public enum Issue:LocalizedError {
        case configuration,invalid,unavailable
        public var errorDescription:String? {
            switch self {
            case .configuration: "Esri imagery requires explicit authorization and attribution."
            case .invalid: "Esri imagery request is invalid."
            case .unavailable: "Esri imagery is unavailable."
            }
        }
    }
    /// Only these bounded facts may cross from imagery into UI/error output.
    public struct Diagnostic:LocalizedError,Encodable,Equatable,Sendable {
        public enum Stage:String,Encodable,Sendable {
            case authorization,transport,response,contentType,size,signature,dimensions,decode
        }
        public enum Media:String,Encodable,Sendable {
            case png="image/png",jpeg="image/jpeg",json="application/json",html="text/html",other,unknown
        }
        public let stage:Stage
        public let status:Int?
        public let media:Media?
        public let bytes,width,height:Int?
        public init(_ stage:Stage,status:Int?=nil,media:Media?=nil,bytes:Int?=nil,width:Int?=nil,height:Int?=nil) {
            self.stage=stage
            self.status=status.flatMap {(100...599).contains($0) ? $0:nil}
            self.media=media
            self.bytes=bytes.flatMap {(0...1_000_000_000).contains($0) ? $0:nil}
            self.width=width.flatMap {(1...65_535).contains($0) ? $0:nil}
            self.height=height.flatMap {(1...65_535).contains($0) ? $0:nil}
        }
        static func response(status:Int,mime:String,length:Int64)->Self {
            let lower=mime.lowercased()
            let media=Media(rawValue:lower) ?? (mime=="-" || mime.isEmpty ? .unknown:.other)
            let stage:Stage
            if [401,403,498,499].contains(status) {stage = .authorization}
            else if status != 200 {stage = .response}
            else if media != .png && media != .jpeg {stage = .contentType}
            else {stage = .size}
            return Self(stage,status:status,media:media,bytes:Int(exactly:length))
        }
        public var errorDescription:String? {
            var fields=["Esri imagery unavailable ("+stage.rawValue+")"]
            if let status {fields.append("HTTP "+String(status))}
            if let media {fields.append(media.rawValue)}
            if let bytes {fields.append(String(bytes)+" bytes")}
            if let width,let height {fields.append(String(width)+" × "+String(height))}
            return fields.joined(separator:" · ")
        }
    }

    public actor Diagnostics {
        private var latest:Diagnostic?
        public init() {}
        public func record(_ value:Diagnostic) {if latest==nil {latest=value}}
        public func failure()->Diagnostic? {latest}
    }
    public static let creditPage=URL(string:"https://developers.arcgis.com/rest/basemap-styles/service-data/")!
    private let token:String
    public let attribution:String
    public init(authorization:[String:String])throws {
        guard authorization["TAILFIN_ESRI_AUTHORIZED"]=="1",
              let token=authorization["TAILFIN_ESRI_TOKEN"],(16...8192).contains(token.utf8.count),
              token.utf8.allSatisfy({(33...126).contains($0)}),
              let credit=authorization["TAILFIN_ESRI_ATTRIBUTION"],(5...240).contains(credit.count),
              credit.lowercased().contains("esri"),!credit.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains)
        else {throw Issue.configuration}
        self.token=token
        attribution=credit
    }
    public func read(_ tile:TerrainStream.Address,
        transport:@Sendable (URLRequest) async throws->Data = download,
        decode:@Sendable (Data)throws->Data)async throws->Data {
        guard (0...19).contains(tile.zoom),(0..<(1<<tile.zoom)).contains(tile.x),(0..<(1<<tile.zoom)).contains(tile.y)
        else {throw Issue.invalid}
        let target=URL(string:"https://ibasemaps-api.arcgis.com/arcgis/rest/services/World_Imagery/MapServer/tile/\(tile.zoom)/\(tile.y)/\(tile.x)?blankTile=false")!
        var request=URLRequest(url:target,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:15)
        request.httpShouldHandleCookies=false
        request.setValue("Bearer "+token,forHTTPHeaderField:"X-Esri-Authorization")
        request.setValue("image/jpeg, image/png",forHTTPHeaderField:"Accept")
        request.setValue("TailfinNative/1 (github.com/pcopu/tailfin)",forHTTPHeaderField:"User-Agent")
        let body:Data
        do {body=try await transport(request)}
        catch {
            if Task.isCancelled || error is CancellationError {throw CancellationError()}
            switch error {
            case MapzenTerrain.Issue.response(let status,let mime,let length):
                throw Diagnostic.response(status:status,mime:mime,length:length)
            case MapzenTerrain.Issue.tooLarge: throw Diagnostic(.size)
            default: throw Diagnostic(.transport)
            }
        }
        try Task.checkCancellation()
        guard (8...524288).contains(body.count) else {throw Diagnostic(.size,bytes:body.count)}
        guard body.starts(with:[0xff,0xd8,0xff]) || body.starts(with:[137,80,78,71,13,10,26,10])
        else {throw Diagnostic(.signature,bytes:body.count)}
        do {
            let rgb=try decode(body)
            guard rgb.count==256*256*3 else {throw Diagnostic(.decode,bytes:body.count)}
            return rgb
        } catch let safe as Diagnostic {
            // A decoder can report bounded image properties, never arbitrary text.
            throw Diagnostic(safe.stage == .dimensions ? .dimensions:.decode,
                             bytes:body.count,width:safe.width,height:safe.height)
        } catch {
            if Task.isCancelled || error is CancellationError {throw CancellationError()}
            throw Diagnostic(.decode,bytes:body.count)
        }
    }
    public static let download:@Sendable (URLRequest) async throws->Data={ request in
        guard let url=request.url,url.scheme=="https",url.host=="ibasemaps-api.arcgis.com",
              url.port==nil,url.user==nil,url.password==nil,url.fragment==nil,url.query=="blankTile=false",
              url.path.hasPrefix("/arcgis/rest/services/World_Imagery/MapServer/tile/"),
              request.httpMethod=="GET" else {throw Issue.invalid}
        return try await SceneryPNGTransport.request(request,allowJPEG:true)
    }
}
