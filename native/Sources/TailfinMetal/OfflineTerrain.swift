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
        let mesh: GroundMesh
        let spawn: SIMD2<Double>
        let yaw: Double
        let route: [ScenicRoute.Waypoint]
    }

    static func load(directory: URL) throws -> SceneData {
        let raw = try read(directory.appendingPathComponent("terrain.json"), maxBytes: 16_384)
        let c = try JSONDecoder().decode(Config.self,from:raw)
        let spacing = c.spacing ?? 125
        guard (0...22).contains(c.zoom), (1...32).contains(c.tiles.count),
              (20...1000).contains(spacing), c.region == nil || c.region == "swiss-alps"
        else { throw InputError.config }
        let alpine = c.region == "swiss-alps"
        if alpine && (abs(c.latitude-46.58)>1e-9 || abs(c.longitude-7.98)>1e-9) {
            throw InputError.config
        }
        let referenceCenter = alpine ? SIMD2<Double>(0,-12000) : .zero
        guard let anchor=GeoAnchor(latitude:c.latitude,longitude:c.longitude,center:referenceCenter) else { throw InputError.config }
        let meshCenter = alpine ? SIMD2<Double>(0,4000) : .zero
        let spawn = alpine ? SIMD2<Double>(4200,1800) : .zero
        let route = alpine ? ScenicRoute.alpine : []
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
        return SceneData(mesh:grid,spawn:spawn,yaw:alpine ? 0.34 : 0,route:route)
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
