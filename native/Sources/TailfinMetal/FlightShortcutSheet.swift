// The original Flight Options keyboard guide, filtered for this launch's
// local capabilities. Kept independent of AppKit for source comparison.
enum FlightShortcutSheet {
    static func rows(audio: Bool, album: Bool) -> [(key:String, action:String)] {
        let items:[(key:String, action:String)]=[
            ("A D","keys.bank"),("L","keys.level"),("Q E","keys.rudder"),
            ("W S","keys.throttle"),("P","flight.auto"),("G","flight.flaps"),
            ("1 – 7","keys.views"),("M","sky.weather"),("T","sky.time"),
            ("B","keys.radio"),("H","keys.hud"),("K","menu.photograph"),
            ("⇧ K","hud.shutter"),("Space","keys.pause"),("F","keys.fullscreen"),
            ("Esc","menu.title")
        ]
        return items.filter { row in
            switch row.key {
            case "B": audio
            case "K","⇧ K": album
            default: true
            }
        }
    }
}

#if os(macOS)
import AppKit
import TailfinCore

@MainActor extension FlightShortcutSheet {
    static func present(locale:String,audio:Bool,album:Bool,share:Bool) {
        func t(_ key:String)->String {FlightLanguage.text(key,locale:locale)}
        let rows=[(key:t("keys.drag"),action:"keys.look"),(key:t("keys.scroll"),action:"keys.zoom")]
            + Self.rows(audio:audio,album:album)
        let split=(rows.count+1)/2
        let columns=[rows[..<split],rows[split...]].map { entries -> NSView in
            let grid=NSGridView(views:entries.map { item -> [NSView] in
                let key=NSTextField(labelWithString:item.key)
                key.font = .monospacedSystemFont(ofSize:12,weight:.semibold)
                return [key,NSTextField(labelWithString:t(item.action))]
            })
            grid.columnSpacing=12;grid.rowSpacing=8
            return grid
        }
        let grid=NSStackView(views:columns)
        grid.orientation = .horizontal;grid.alignment = .top;grid.spacing=30
        // The native build also exposes local actions not on the web keyboard.
        var extra=["← → · ↑ ↓ / ⇧ ⌃  "+t("keys.bank")+" · "+t("keys.throttle"),
                   "[ ]  "+t("flight.selected")+"  ·  C / Y  "+t("menu.title")+"  ·  R  Reset flight"]
        if audio {extra.append("U  Audio on/off  ·  ⇧ U  Sound mix  ·  − / =  "+t("radio.music"))}
        if album {extra.append("I  "+t("hud.album")+"  ·  O  Open folder  ·  V  Revisit latest")}
        if share {extra.append("J  Copy location  ·  ⇧ J  Copy framed view")}
        let hints=NSTextField(labelWithString:extra.joined(separator:"\n"))
        hints.font = .systemFont(ofSize:12);hints.textColor = .secondaryLabelColor
        let panel=NSStackView(views:[grid,hints])
        panel.orientation = .vertical;panel.alignment = .leading;panel.spacing=18
        panel.frame.size=panel.fittingSize
        let box=NSAlert()
        box.messageText=t("keys.title");box.accessoryView=panel
        box.addButton(withTitle:t("flyby.back")).keyEquivalent="\u{1b}"
        box.runModal()
    }
}

/// A command-line AppKit executable has no nib-provided Edit menu. Send
/// standard editing commands through the responder chain so Cmd+V reaches
/// the active Atlas, Flyby or paint field rather than a flight shortcut.
@MainActor enum FlightEditingMenu {
    static func install() {
        let bar=NSApp.mainMenu ?? NSMenu()
        if bar.items.isEmpty {
            let app=NSMenu(title:"Tailfin")
            app.addItem(withTitle:"Quit Tailfin",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
            let item=NSMenuItem();bar.addItem(item);item.submenu=app
        }
        let paste=NSSelectorFromString("paste:")
        if !bar.items.contains(where:{$0.submenu?.items.contains(where:{$0.action==paste})==true}) {
            let edit=NSMenu(title:"Edit")
            func add(_ title:String,_ action:String,_ key:String,_ shift:Bool=false) {
                let item=edit.addItem(withTitle:title,action:NSSelectorFromString(action),keyEquivalent:key)
                item.keyEquivalentModifierMask=shift ? [.command,.shift]:[.command]
            }
            add("Undo","undo:","z");add("Redo","redo:","z",true)
            edit.addItem(.separator())
            add("Cut","cut:","x");add("Copy","copy:","c");add("Paste","paste:","v")
            add("Select All","selectAll:","a")
            let item=NSMenuItem();bar.addItem(item);item.submenu=edit
        }
        NSApp.mainMenu=bar
    }
}
#endif
