import Foundation
import TailfinCore

/// App launch routing for caller-supplied terrain; never fetches a remote source.
enum LocalDestinations {
    private struct Header:Decodable {let region:String;let latitude,longitude:Double;let zoom:Int;let spacing:Double?}
    struct Selection {
        let region:FlightRegion
        let directory:URL
        let rolling:Bool
        func load() async throws -> (OfflineTerrain.SceneData,TerrainStream?) {
            if rolling {
                let input=try TerrainStreamInput.open(directory:directory)
                guard input.region==region else {throw Issue.region}
                let first=try await input.stream.update(around:input.start)
                guard first.mesh.height(at:input.start) != nil else {throw Issue.layout}
                return (OfflineTerrain.SceneData(anchor:input.anchor,mesh:first.mesh,spawn:input.start,yaw:input.yaw,
                                                 route:input.route,region:region),input.stream)
            }
            let scene=try OfflineTerrain.load(directory:directory)
            guard scene.region==region else {throw Issue.region}
            return (scene,nil)
        }
    }
    enum Issue:LocalizedError {
        case unknown,layout,region
        var errorDescription:String? {
            switch self {
            case .unknown: "Unknown destination. Use --list-destinations."
            case .layout: "Expected a local destination folder containing exactly one of terrain.json or stream.json, with regular manifests and a local tiles folder."
            case .region: "The terrain manifest's region must match the selected destination."
            }
        }
    }

    static func select(root:URL, identifier:String) throws -> Selection {
        guard let region=FlightRegion(rawValue:identifier) else {throw Issue.unknown}
        let parent=root.standardizedFileURL.resolvingSymlinksInPath()
        let child=parent.appendingPathComponent(region.rawValue,isDirectory:true)
        let tileDir=child.appendingPathComponent("tiles",isDirectory:true)
        for directory in [child,tileDir] {
            let info=try directory.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
            guard directory.resolvingSymlinksInPath().path==directory.path,
                  info.isDirectory==true,info.isSymbolicLink != true else {throw Issue.layout}
        }
        let contents=try FileManager.default.contentsOfDirectory(atPath:child.path)
        let local=contents.contains("terrain.json"), rolling=contents.contains("stream.json")
        guard local != rolling else {throw Issue.layout}
        let manifest=child.appendingPathComponent(local ? "terrain.json" : "stream.json")
        let info=try manifest.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,let bytes=info.fileSize,(1...16_384).contains(bytes)
        else {throw Issue.layout}
        let f=try FileHandle(forReadingFrom:manifest)
        defer {try? f.close()}
        let data=try f.read(upToCount:bytes+1) ?? Data()
        guard data.count==bytes else {throw Issue.layout}
        let header=try JSONDecoder().decode(Header.self,from:data)
        guard header.region==region.rawValue,abs(header.latitude-region.reference.x)<1e-9,
              abs(header.longitude-region.reference.y)<1e-9,(0...22).contains(header.zoom),
              (20...1000).contains(header.spacing ?? 125) else {throw Issue.region}
        return Selection(region:region,directory:child,rolling:rolling)
    }
}
