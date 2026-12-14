import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Explicit licensed-session configuration; neither creates nor looks for credentials.
public struct EsriImagery: Sendable {
    public enum Issue: Error {case configuration,invalid,unavailable}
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
        do {
            let body=try await transport(request)
            try Task.checkCancellation()
            guard (8...524288).contains(body.count),
                  body.starts(with:[0xff,0xd8,0xff]) || body.starts(with:[137,80,78,71,13,10,26,10])
            else {throw Issue.invalid}
            let rgb=try decode(body)
            guard rgb.count==256*256*3 else {throw Issue.invalid}
            return rgb
        } catch is CancellationError {throw CancellationError()}
        catch {throw Issue.unavailable}
    }
    public static let download:@Sendable (URLRequest) async throws->Data={ request in
        guard let url=request.url,url.scheme=="https",url.host=="ibasemaps-api.arcgis.com",
              url.port==nil,url.user==nil,url.password==nil,url.fragment==nil,url.query=="blankTile=false",
              url.path.hasPrefix("/arcgis/rest/services/World_Imagery/MapServer/tile/"),
              request.httpMethod=="GET" else {throw Issue.invalid}
        return try await SceneryPNGTransport.request(request,allowJPEG:true)
    }
}
