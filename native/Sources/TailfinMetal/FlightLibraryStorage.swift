// Native counterpart of the Tailfin Device Storage view: measure the user's
// configured storage only. Do not count source assets, scan arbitrary folders,
// or read any image content to display its size.
import Foundation
import TailfinCore

struct FlightLibraryStorage: Sendable {
    let atlas:URL?,handling:URL?,finishes:URL?,album:FlightAlbum?
    var configured:Bool {atlas != nil || handling != nil || finishes != nil || album != nil}
    struct Report:Sendable {
        let originals:Int?,photoBytes:Int?,recent:[String]?,recentBytes:Int?,settingsBytes:Int?
        let recentVersion:AtlasPreferences.History?
    }
    private enum Issue:Error {case unavailable}

    private func size(_ file:URL,limit:Int)throws ->Int {
        let u=file.standardizedFileURL
        guard u.isFileURL,u.resolvingSymlinksInPath().path==u.path else {throw Issue.unavailable}
        let meta=try u.resourceValues(forKeys:[.isSymbolicLinkKey,.isRegularFileKey,.fileSizeKey])
        guard meta.isRegularFile==true,meta.isSymbolicLink != true,
              let bytes=meta.fileSize,(1...limit).contains(bytes) else {throw Issue.unavailable}
        return bytes
    }
    private func settingsFile(_ url:URL?,limit:Int)throws -> Int {
        guard let url else {return 0}
        guard url.isFileURL,(try? url.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) != true
        else {throw Issue.unavailable}
        guard FileManager.default.fileExists(atPath:url.path) else {return 0}
        return try size(url,limit:limit)
    }
    private func photos()throws -> (Int,Int) {
        guard let album else {return (0,0)}
        let records=try album.list()
        var total=0
        for record in records {
            try Task.checkCancellation()
            let dir=album.directory.appendingPathComponent(record.id.uuidString,isDirectory:true)
            let original=try size(dir.appendingPathComponent("original.png"),limit:64*1024*1024)
            let thumbnail=try size(dir.appendingPathComponent("thumbnail.png"),limit:2*1024*1024)
            let (next,overflow)=total.addingReportingOverflow(original+thumbnail)
            guard !overflow else {throw Issue.unavailable}
            total=next
        }
        return (records.count,total)
    }
    private func preferences()throws -> (AtlasPreferences.History,Int,Int) {
        let history=try atlas.map {try AtlasPreferences.load($0).history} ?? AtlasPreferences().history
        let bytes=try settingsFile(atlas,limit:AtlasPreferences.fileLimit)
        // Count both recent ID and exact-coordinate payloads once, apart from settings.
        let payload=try history.payloadBytes()
        guard bytes>=payload else {throw Issue.unavailable}
        return (history,payload,bytes-payload)
    }
    func measure()->Report {
        let photos=try? photos(),prefs=try? preferences()
        let controls=try? settingsFile(handling,limit:4096)
        let paint=try? settingsFile(finishes,limit:32768)
        let settings:Int?
        if let controls,let paint,let prefs {settings=controls+paint+prefs.2} else {settings=nil}
        return Report(originals:photos?.0,photoBytes:photos?.1,recent:prefs?.0.ids,
                      recentBytes:prefs?.1,settingsBytes:settings,recentVersion:prefs?.0)
    }

    /// A pending confirmation is not permission to clear newer visits.
    /// Reopen the current record so intervening bookmark edits survive.
    func clearRecent(confirmed:AtlasPreferences.History)->Bool {
        guard let atlas,!confirmed.ids.isEmpty else {return false}
        do {
            var latest=try AtlasPreferences.load(atlas)
            guard latest.history == confirmed else {return false}
            latest.clearRecent()
            try latest.write(atlas)
            return try AtlasPreferences.load(atlas)==latest
        } catch {return false}
    }
}

#if os(macOS)
import AppKit

@MainActor enum FlightStoragePanel {
    static func open(_ storage:FlightLibraryStorage,cache:LocalTileDiskCache?,
                     locale:String,over parent:NSWindow) async -> Bool {
        func t(_ key:String)->String {FlightLanguage.text(key,locale:locale)}
        let numeric=Locale(identifier:locale)
        func number(_ n:Int)->String {n.formatted(.number.locale(numeric))}
        func size(_ n:Int?)->String {
            guard let n else {return t("space.na")}
            if n<1000 {return number(n)+" B"}
            let power=n<1_000_000 ? 1 : n<1_000_000_000 ? 2:3
            let value=Double(n)/pow(1000.0,Double(power))
            return value.formatted(.number.precision(.fractionLength(0...1)).locale(numeric))+" "+["B","kB","MB","GB"][power]
        }
        func line(_ name:String,_ count:Int?,_ bytes:Int?) ->String {
            let detail=count.map {" · "+number($0)} ?? ""
            return t(name)+detail+"   "+size(bytes)
        }
        var notice:String?
        while NSApp.modalWindow === parent && !Task.isCancelled {
            let stats=await cache?.usage()
            let usage=await Task.detached(priority:.userInitiated) { storage.measure() }.value
            guard NSApp.modalWindow === parent,!Task.isCancelled else {return false}
            let tileBytes:Int?=cache == nil ? 0:stats?.bytes
            let metrics=[tileBytes,usage.photoBytes,usage.recentBytes,usage.settingsBytes]
            let valid=metrics.compactMap {$0}
            let qualifier=t(valid.count==metrics.count ? "space.total":"space.partial")
            let panel=NSAlert()
            panel.messageText=t("space.title")
            var lines=[qualifier+": "+size(valid.isEmpty ? nil:valid.reduce(0,+))]
            if cache != nil {lines.append(line("cache.title",stats?.count,tileBytes))}
            if storage.album != nil {lines.append(line("tabs.album",usage.originals,usage.photoBytes))}
            if storage.atlas != nil {lines.append(line("space.places",usage.recent?.count,usage.recentBytes))}
            if storage.atlas != nil || storage.handling != nil || storage.finishes != nil {
                lines.append(line("space.settings",nil,usage.settingsBytes))
                if storage.atlas != nil {lines.append(t("space.saved"))}
            }
            if let notice {lines.append(notice)}
            panel.informativeText=lines.joined(separator:"\n")
            panel.addButton(withTitle:t("flyby.back")).keyEquivalent="\u{1b}"
            var actions=["back"]
            if cache != nil {
                actions.append("cache")
                panel.addButton(withTitle:t("cache.clear")+"…").isEnabled=(stats?.count ?? 0)>0
            }
            if storage.album != nil {actions.append("album");panel.addButton(withTitle:t("space.manage"))}
            if storage.atlas != nil {
                actions.append("recent")
                panel.addButton(withTitle:t("space.recent")+"…").isEnabled=usage.recent?.isEmpty==false
            }
            let index=panel.runModal().rawValue-NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
            guard actions.indices.contains(index) else {return false}
            notice=nil
            switch actions[index] {
            case "album":return true
            case "cache":
                if let cache,let stats {notice=await TileCachePanel.confirm(cache,count:stats.count,locale:locale)}
            case "recent":
                guard let confirmed=usage.recentVersion,!confirmed.ids.isEmpty else {continue}
                let prompt=NSAlert()
                prompt.messageText=t("space.recent")
                prompt.informativeText=t("space.places")+": "+number(confirmed.ids.count)
                prompt.addButton(withTitle:t("studio.cancel")).keyEquivalent="\u{1b}"
                prompt.addButton(withTitle:t("space.confirm"))
                guard prompt.runModal() == .alertSecondButtonReturn else {continue}
                notice=t(storage.clearRecent(confirmed:confirmed) ? "space.removed":"space.failed")
            default:return false
            }
        }
        return false
    }
}
#endif
