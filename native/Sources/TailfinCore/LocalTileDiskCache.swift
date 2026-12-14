// Native backing for the original Tailfin tile cache insertion-order policy.
import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

public actor LocalTileDiskCache {
    public struct Key:Hashable,Sendable {
        public enum Layer:String,Sendable {case dem,satNative="sat-native"}
        public let layer:Layer
        public let z,x,y:Int
        public init?(layer:Layer,z:Int,x:Int,y:Int) {
            guard (0...22).contains(z),(0..<(1<<z)).contains(x),(0..<(1<<z)).contains(y) else {return nil}
            self.layer=layer;self.z=z;self.x=x;self.y=y
        }
    }
    public struct Usage:Encodable,Equatable {
        public let count,bytes:Int
    }
    public static let maxEntries=2400,pruneInterval=64,retained=2040
    public enum Issue:LocalizedError {
        case path,busy,notInitialized
        public var errorDescription:String? {
            switch self {
            case .path: "Expected a dedicated regular Tailfin tile-cache folder, not a symlink."
            case .busy: "This tile cache is in use by another Tailfin process."
            case .notInitialized: "No cache has been built for this source revision."
            }
        }
    }
    private final class Lease {
        let fd:Int32
        init(_ u:URL)throws {
            let fd=open(u.path,O_WRONLY | O_CREAT | O_NOFOLLOW | O_CLOEXEC,0o600)
            guard fd>=0 else {throw Issue.path}
            var check=stat()
            guard fstat(fd,&check)==0,(check.st_mode & S_IFMT)==S_IFREG,check.st_nlink==1 else {close(fd);throw Issue.path}
            guard flock(fd,LOCK_EX | LOCK_NB)==0 else {close(fd);throw Issue.busy}
            self.fd=fd
        }
        deinit {close(fd)}
    }
    private struct Entry {
        let ordinal:UInt64
        let url:URL
    }
    private let folder:URL
    private let ownerNonce:String
    private let lease:Lease
    private var index=[Key:Entry](),next:UInt64=0
    private var writes=0
    private static let cap=256*256*3

    /// Namespace derives from an explicit immutable local-source revision.
    /// Provider/configuration parity and credentials remain outside this store.
    public init(parent:URL,namespace:String,create:Bool=true)throws {
        guard namespace.range(of:#"\A[a-f0-9]{64}\z"#,options:.regularExpression) != nil else {throw Issue.path}
        let root=parent.standardizedFileURL
        guard root.isFileURL,root.resolvingSymlinksInPath().path==root.path,
              (try root.resourceValues(forKeys:[.isDirectoryKey])).isDirectory==true else {throw Issue.path}
        let child=root.appendingPathComponent("tailfin-earth-tiles-v1-"+namespace,isDirectory:true)
        let fm=FileManager.default
        guard child.resolvingSymlinksInPath().path==child.path,
              (try? child.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) != true else {throw Issue.path}
        if !fm.fileExists(atPath:child.path) {
            guard create else {throw Issue.notInitialized}
            try fm.createDirectory(at:child,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
            try Data((namespace+"\n"+UUID().uuidString).utf8).write(to:child.appendingPathComponent("owner"),options:.withoutOverwriting)
        }
        guard (try child.resourceValues(forKeys:[.isDirectoryKey])).isDirectory==true else {throw Issue.path}
        let owner=child.appendingPathComponent("owner")
        let token=try HangarFinishes.read(owner,cap:101)
        guard let marker=String(data:token,encoding:.utf8) else {throw Issue.path}
        let lines=marker.split(separator:"\n",omittingEmptySubsequences:false)
        guard lines.count==2,lines[0]==namespace,let identity=UUID(uuidString:String(lines[1])),identity.uuidString==lines[1]
        else {throw Issue.path}
        let nonce=identity.uuidString
        ownerNonce=nonce
        lease=try Lease(child.appendingPathComponent("lock"))
        folder=child
        let items=try fm.contentsOfDirectory(atPath:child.path)
        guard items.count<=5200 else {throw Issue.path}
        var map=[Key:Entry](),highest:UInt64=0
        for name in items {
            let u=child.appendingPathComponent(name)
            guard let (key,ordinal)=Self.parse(name),Self.payload(u,owner:nonce) != nil else {continue}
            guard map.updateValue(Entry(ordinal:ordinal,url:u),forKey:key)==nil else {throw Issue.path}
            highest=max(highest,ordinal)
        }
        guard highest<UInt64.max-1 else {throw Issue.path}
        index=map;next=highest+1
    }

    private static func parse(_ name:String)->(Key,UInt64)? {
        guard name.hasSuffix(".tile"),name.utf8.count<=66 else {return nil}
        let parts=name.dropLast(5).split(separator:".",omittingEmptySubsequences:false)
        guard parts.count==5,let ordinal=UInt64(parts[0]),ordinal>0,String(ordinal)==parts[0],
              let layer=Key.Layer(rawValue:String(parts[1])),
              let z=Int(parts[2]),String(z)==parts[2],let x=Int(parts[3]),String(x)==parts[3],
              let y=Int(parts[4]),String(y)==parts[4],let key=Key(layer:layer,z:z,x:x,y:y) else {return nil}
        return (key,ordinal)
    }

    private static func info(_ url:URL,max:Int)->Int? {
        let info=try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard url.resolvingSymlinksInPath().path==url.path,info?.isRegularFile==true,info?.isSymbolicLink != true,
              let size=info?.fileSize,(1...max).contains(size) else {return nil}
        var file=stat()
        guard lstat(url.path,&file)==0,(file.st_mode&S_IFMT)==S_IFREG,file.st_nlink==1 else {return nil}
        return size
    }

    private static func signature(_ url:URL,_ owner:String)->Data {
        Data(("tailfin rgb v1 "+owner+" "+url.lastPathComponent+"\n").utf8)
    }
    private static func payload(_ url:URL,owner:String)->Int? {
        let header=signature(url,owner)
        guard let total=info(url,max:cap+header.count),total>header.count,
              let f=try? FileHandle(forReadingFrom:url) else {return nil}
        defer {try? f.close()}
        guard (try? f.read(upToCount:header.count))==header else {return nil}
        return total-header.count
    }

    public func usage()->Usage? {
        var bytes=0,count=0
        for entry in index.values {
            if Task.isCancelled {return nil}
            if let n=Self.payload(entry.url,owner:ownerNonce) {count+=1;bytes+=n}
        }
        return Usage(count:count,bytes:bytes)
    }

    public func get(_ key:Key)->Data? {
        guard let entry=index[key],let n=Self.payload(entry.url,owner:ownerNonce) else {return nil}
        let prefix=Self.signature(entry.url,ownerNonce)
        guard let data=try? HangarFinishes.read(entry.url,cap:Self.cap+prefix.count),data.count==prefix.count+n,
              data.prefix(prefix.count)==prefix else {return nil}
        return Data(data.dropFirst(prefix.count))
    }

    public func put(_ key:Key,data:Data) {
        guard (1...Self.cap).contains(data.count),next<UInt64.max-1 else {return}
        let id=next
        let prior=index[key]
        let new=folder.appendingPathComponent("\(id).\(key.layer.rawValue).\(key.z).\(key.x).\(key.y).tile")
        let entry=prior ?? Entry(ordinal:id,url:new)
        do {
            var blob=Self.signature(entry.url,ownerNonce);blob.append(data)
            if prior != nil {
                guard Self.payload(entry.url,owner:ownerNonce) != nil else {return}
                try blob.write(to:entry.url,options:.atomic)
            } else {
                try blob.write(to:entry.url,options:.withoutOverwriting)
                next+=1
            }
            index[key]=entry;writes+=1
            if writes>=Self.pruneInterval {
                writes=0
                if index.count>Self.maxEntries {
                    let old=index.sorted {$0.value.ordinal<$1.value.ordinal}.prefix(index.count-Self.retained)
                    for (key,entry) in old { _=erase(key,entry) }
                }
            }
        } catch {
            // Cache failure must never turn available source tiles into missing data.
        }
    }

    private func erase(_ key:Key,_ entry:Entry)->Bool {
        guard index[key]?.url==entry.url,Self.payload(entry.url,owner:ownerNonce) != nil else {return false}
        do {try FileManager.default.removeItem(at:entry.url);index.removeValue(forKey:key);return true}
        catch {return false}
    }
    /// Removes only owned indexed blobs; directory identity, source data and
    /// unrelated files or suspicious replacements are never removed.
    public func clear()->Bool {
        var ok=true
        for (key,entry) in Array(index) {if !erase(key,entry) {ok=false}}
        writes=0
        return ok
    }
}
