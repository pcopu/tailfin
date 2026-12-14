import Foundation
import TailfinCore

struct OfflineTerrain {
    private struct Config: Decodable {
        var latitude: Double
        var longitude: Double
        var zoom: Int
        var spacing: Double?
        var tiles: [Tile]
        var region: String?
        struct Tile: Decodable {
            var x: Int
            var y: Int
        }
    }

    enum InputError: LocalizedError {
        case config, tile(Int,Int), coverage
        var errorDescription: String? {
            switch self {
            case .config: "Invalid terrain.json. Supply a valid anchor, zoom and unique tile addresses."
            case .tile(let x,let y): "Expected an exact 256×256 RGB tile at tiles/\(x)-\(y).rgb."
            case .coverage: "The supplied tiles do not cover the requested terrain grid."
            }
        }
    }

    struct SceneData {
        let anchor:GeoAnchor
        let mesh: GroundMesh
        let spawn: SIMD2<Double>
        let yaw: Double
        let route: [ScenicRoute.Waypoint]
        let region: FlightRegion?
    }

    static func load(directory: URL) throws -> SceneData {
        let raw = try read(directory.appendingPathComponent("terrain.json"), maxBytes: 16_384)
        let c = try JSONDecoder().decode(Config.self,from:raw)
        let spacing = c.spacing ?? 125
        guard (0...22).contains(c.zoom), (1...32).contains(c.tiles.count),
              (20...1000).contains(spacing), c.region == nil || FlightRegion(rawValue:c.region ?? "") != nil
        else { throw InputError.config }
        let region=c.region.flatMap(FlightRegion.init(rawValue:))
        if let ref=region?.reference, abs(c.latitude-ref.x)>1e-9 || abs(c.longitude-ref.y)>1e-9 {
            throw InputError.config
        }
        guard let anchor=GeoAnchor(latitude:c.latitude,longitude:c.longitude,center:region?.origin ?? .zero)
        else { throw InputError.config }
        let meshCenter=region?.localMeshCenter ?? .zero
        let spawn=region?.spawn ?? .zero
        let route=region?.route ?? []
        let n = 1 << c.zoom
        var tiles = [EarthElevation.Key: TerrariumTile]()
        for t in c.tiles {
            let key = EarthElevation.Key(x:t.x,y:t.y)
            guard (0..<n).contains(t.x), (0..<n).contains(t.y), tiles[key] == nil else { throw InputError.config }
            let url = directory.appendingPathComponent("tiles",isDirectory:true).appendingPathComponent("\(t.x)-\(t.y).rgb")
            guard let data = try? read(url,maxBytes:256*256*3), let tile = TerrariumTile(rgb:Array(data),stride:3)
            else { throw InputError.tile(t.x,t.y) }
            tiles[key] = tile
        }
        guard let earth=EarthElevation(zoom:c.zoom,tiles:tiles),
              let grid=GroundMesh(count:129,spacing:spacing,origin:meshCenter+SIMD2(repeating:-64*spacing),
                                  sample:{ earth.height(world:$0,anchor:anchor) })
        else { throw InputError.coverage }
        guard grid.height(at:spawn) != nil, route.allSatisfy({grid.height(at:$0.point) != nil}) else {
            throw InputError.coverage
        }
        return SceneData(anchor:anchor,mesh:grid,spawn:spawn,yaw:region?.yaw ?? 0,route:route,region:region)
    }

    private static func read(_ url: URL,maxBytes: Int) throws -> Data {
        let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true,
              let size=info.fileSize, size > 0, size <= maxBytes else { throw InputError.config }
        let handle=try FileHandle(forReadingFrom:url)
        defer { try? handle.close() }
        let data=try handle.read(upToCount:maxBytes+1) ?? Data()
        guard data.count<=maxBytes else { throw InputError.config }
        return data
    }
}
