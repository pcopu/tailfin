import Foundation

/// A private, offline directory convention. Only existing local inputs are
/// mapped to the existing launch options; no scene is admitted here.
public struct OfflineFlightLibrary: Sendable {
    public struct Report: Encodable, Equatable, Sendable {
        public let world,atlas,hangar,album,preferences:Bool
    }
    public enum Issue:LocalizedError {
        case directory,world,entry(String)
        public var errorDescription:String? {
            switch self {
            case .directory: "Use an existing canonical local flight-library directory."
            case .world: "The local flight library needs world/surface.json."
            case .entry(let name): "Invalid local flight-library entry: "+name
            }
        }
    }
    public enum Renderer:String,Sendable {
        case legacy
        case strictHDR="strict-hdr"

        public enum Frame:Sendable,Equatable {case hdr,legacy,withhold}

        public func admits(paired:Bool,hdr:Bool,originalCloudField:Bool)->Bool {
            self == .legacy || (paired && hdr && originalCloudField)
        }

        public func frame(hdrEncoded:Bool)->Frame {
            if hdrEncoded {return .hdr}
            return self == .strictHDR ? .withhold:.legacy
        }
    }

    public struct Launch:Sendable {
        public let library:OfflineFlightLibrary
        public let renderer:Renderer
        public var arguments:[String] {
            library.arguments+(renderer == .strictHDR ? ["--renderer","experimental-hdr","--cloud-field","original"]:[])
        }

        public init(_ arguments:[String])throws {
            guard arguments.count==1 ||
                (arguments.count==3 && arguments[1]=="--offline-renderer" && arguments[2]==Renderer.strictHDR.rawValue)
            else {throw Issue.directory}
            library=try OfflineFlightLibrary(root:URL(fileURLWithPath:arguments[0],isDirectory:true))
            renderer=arguments.count==3 ? .strictHDR:.legacy
        }
    }

    public let arguments:[String]
    public let report:Report
    public let worldDirectory:URL

    public init(root input:URL)throws {
        let root=input.standardizedFileURL
        guard input.isFileURL,root.path != "/",root.resolvingSymlinksInPath().path==root.path,
              (try? root.resourceValues(forKeys:[.isDirectoryKey]).isDirectory)==true else {throw Issue.directory}
        func entry(_ relative:String,directory:Bool) throws -> URL? {
            let url=root.appendingPathComponent(relative)
            // Inspect each expected ancestor/entry, including dangling links.
            var check=root
            for component in relative.split(separator:"/") {
                check=check.appendingPathComponent(String(component))
                if (try? FileManager.default.destinationOfSymbolicLink(atPath:check.path)) != nil {throw Issue.entry(relative)}
            }
            guard url.resolvingSymlinksInPath().path==url.path else {throw Issue.entry(relative)}
            guard FileManager.default.fileExists(atPath:url.path) else {return nil}
            let values=try url.resourceValues(forKeys:[.isDirectoryKey,.isRegularFileKey])
            guard directory ? values.isDirectory==true : values.isRegularFile==true else {throw Issue.entry(relative)}
            return url
        }
        guard let world=try entry("world",directory:true),try entry("world/surface.json",directory:false) != nil else {throw Issue.world}
        let atlas=try entry("atlas.json",directory:false)
        let hangar=try entry("hangar",directory:true)
        let album=try entry("album",directory:true)
        let state=try entry("state",directory:true)
        var args=["--world-surface",world.path]
        if let atlas {args += ["--atlas",atlas.path]}
        if let hangar {args += ["--hangar",hangar.path,"--airframe-rig","enabled"]}
        if let album {args += ["--album",album.path]}
        if let state {
            for (enabled,flag,name) in [(atlas != nil,"--atlas-state","atlas.json"),
                                        (hangar != nil,"--hangar-state","hangar.json"),
                                        (true,"--flight-handling","handling.json")] where enabled {
                _=try entry("state/"+name,directory:false)
                args += [flag,state.appendingPathComponent(name).path]
            }
        }
        worldDirectory=world
        arguments=args
        report=Report(world:true,atlas:atlas != nil,hangar:hangar != nil,album:album != nil,preferences:state != nil)
    }
}
