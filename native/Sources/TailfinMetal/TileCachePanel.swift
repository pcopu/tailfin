#if os(macOS)
import AppKit
import TailfinCore

@MainActor enum TileCachePanel {
    static func open(_ cache:LocalTileDiskCache) async {
        let alert=NSAlert()
        alert.messageText="Map cache"
        let stats=await cache.usage()
        if let stats {
            let bytes=ByteCountFormatter.string(fromByteCount:Int64(stats.bytes),countStyle:.file)
            alert.informativeText="\(stats.count) locally cached tiles · \(bytes)\nClearing this cache does not delete any supplied terrain, photo or settings file."
            if stats.count>0 {alert.addButton(withTitle:"Clear map cache")}
        } else {alert.informativeText="Cache usage unavailable."}
        alert.addButton(withTitle:"Cancel")
        guard alert.runModal() == .alertFirstButtonReturn,(stats?.count ?? 0)>0 else {return}
        let cleared=await cache.clear()
        let note=NSAlert()
        note.messageText=cleared ? "Map cache cleared" : "Some cache files could not be cleared"
        note.addButton(withTitle:"Done");_=note.runModal()
    }
}
#endif
