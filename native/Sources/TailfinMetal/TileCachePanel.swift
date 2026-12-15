#if os(macOS)
import AppKit
import TailfinCore

@MainActor enum TileCachePanel {
    /// The surrounding panel measures usage. Keep the existing owner-scoped
    /// cache actor as the only removal path; never clear on Return or Escape.
    static func confirm(_ cache:LocalTileDiskCache,count:Int,locale:String)async -> String? {
        guard count>0 else {return nil}
        func t(_ key:String)->String {FlightLanguage.text(key,locale:locale)}
        let alert=NSAlert()
        alert.messageText=t("cache.clear")+" · "+count.formatted(.number.locale(Locale(identifier:locale)))
        alert.informativeText=t("cache.detail")
        alert.addButton(withTitle:t("studio.cancel")).keyEquivalent="\u{1b}"
        alert.addButton(withTitle:t("space.confirm"))
        guard alert.runModal() == .alertSecondButtonReturn else {return nil}
        let success=await cache.clear()
        return t(success ? "cache.cleared":"cache.failed")
    }
}
#endif
