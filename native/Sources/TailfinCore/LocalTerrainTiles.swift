import Foundation

/// Reads an explicitly supplied Terrarium directory. The provider neither
/// knows nor contacts any map origin. No network download is implied.
public struct LocalTerrainTiles: Sendable {
    public enum Issue: Error, Equatable { case directory, invalidAddress, invalidTile(TerrainStream.Address) }
    private let root:URL

    public init(directory:URL) throws {
        guard directory.isFileURL else { throw Issue.directory }
        let root=directory.standardizedFileURL.resolvingSymlinksInPath()
        guard (try? root.resourceValues(forKeys:[.isDirectoryKey]).isDirectory)==true else { throw Issue.directory }
        self.root=root
    }

    public func read(_ address:TerrainStream.Address) throws -> TerrariumTile? {
        guard (0...22).contains(address.zoom),address.x>=0,address.y>=0,address.x<(1<<address.zoom),
              address.y<(1<<address.zoom) else { throw Issue.invalidAddress }
        let dir=root.appendingPathComponent(String(address.zoom),isDirectory:true)
        let path=dir.appendingPathComponent("\(address.x)-\(address.y).rgb")
        guard dir.resolvingSymlinksInPath().path==dir.path,
              path.resolvingSymlinksInPath().path==path.path else { throw Issue.invalidTile(address) }
        let info:URLResourceValues
        do { info=try path.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey]) }
        catch let error as NSError where error.domain==NSCocoaErrorDomain
            && [NSFileNoSuchFileError,NSFileReadNoSuchFileError].contains(error.code) { return nil }
        guard let count=info.fileSize,info.isRegularFile==true,info.isSymbolicLink != true,count==256*256*3
        else { throw Issue.invalidTile(address) }
        let f=try FileHandle(forReadingFrom:path)
        defer { try? f.close() }
        let data=try f.read(upToCount:count+1) ?? Data()
        guard data.count==count,let tile=TerrariumTile(rgb:Array(data),stride:3) else { throw Issue.invalidTile(address) }
        return tile
    }
}
