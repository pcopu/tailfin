import Foundation

/// Original Tailfin 3×3 VIIRS local window. No night imagery is projected outside this finite area.
public struct NightLightMosaic:Sendable,Equatable {
    public static let credits="Night lights: NASA GIBS / VIIRS (2016)"
    public static let source=URL(string:"https://nasa-gibs.github.io/gibs-api-docs/")!
    public let zoom,left,top:Int
    public let uv:SIMD2<Double>,scale:Double
    public var key:String {"\(zoom)/\(left)/\(top)"}
    public init?(latitude:Double,longitude:Double,capture:Bool=false) {
        guard abs(latitude)<=(capture ? 85.05:85),(-180...180).contains(longitude) else {return nil}
        let r=latitude*Double.pi/180,norm=1/(40_075_016.685_578_49*cos(r))
        let zoom=min(8,Int(floor(log2(1/(105_000*norm)))))
        guard zoom>=0 else {return nil}
        let n=Double(1<<zoom)
        let x=(longitude+180)/360*n,y=(1-log(tan(r)+1/cos(r))/Double.pi)*0.5*n
        left=Int(floor(x))-1;top=Int(floor(y))-1;self.zoom=zoom
        uv=SIMD2((x-Double(left))/3,(y-Double(top))/3)
        scale=norm*n/3
    }
    public struct Tile:Sendable {
        public let x,y:Int
        public let url:URL
    }
    public static func read(_ tile:Tile)async throws->Data {
        // Tile construction uses only the original fixed NASA service path.
        let png=try await SceneryPNGTransport.request(tile.url,timeoutMS:15_000)
        return try TerrariumPNG.decodeAlpha(png)
    }
    public func load()async throws->Data {
        try await load(read:Self.read)
    }
    public func load(read:(Tile)async throws->Data)async throws->Data {
        var mosaic=Data(repeating:0,count:768*768)
        // Bounded 3x3, centre first. An incomplete window is never passed to the GPU.
        for tile in tiles {
            try Task.checkCancellation()
            let alpha=try await read(tile)
            guard alpha.count==256*256 else {throw TerrariumPNG.Issue.invalid}
            for row in 0..<256 {
                let start=(tile.y*256+row)*768+tile.x*256
                mosaic.replaceSubrange(start..<(start+256),with:alpha[(row*256)..<((row+1)*256)])
            }
        }
        return mosaic
    }
    public var tiles:[Tile] {
        let n=1<<zoom
        var result=[Tile]()
        for j in [1,0,2] where (0..<n).contains(top+j) {
            for i in [1,0,2] {
                let wx=((left+i)%n+n)%n
                let url=URL(string:"https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/VIIRS_Night_Lights/default/2016-01-01/GoogleMapsCompatible_Level8/\(zoom)/\(top+j)/\(wx).png")!
                result.append(.init(x:i,y:j,url:url))
            }
        }
        return result
    }
}
