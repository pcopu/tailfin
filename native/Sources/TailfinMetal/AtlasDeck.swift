import Foundation
import TailfinCore

enum AtlasDeck {
    static func preflight(_ frame:FlightPlaceCode.Frame,terrain:URL) async throws -> PreparedFlyby {
        do {
            let input=try TerrainStreamInput.open(directory:terrain,geographicStart:SIMD2(frame.lat,frame.lon))
            let window=try await input.stream.update(around:input.start)
            return try PreparedFlyby.make(frame,anchor:input.anchor,mesh:window.mesh)
        } catch {throw LocalAtlas.Issue.terrain}
    }
}

#if os(macOS)
import AppKit

@MainActor final class AtlasPicker:NSObject,NSSearchFieldDelegate {
    private let atlas:LocalAtlas
    private let query=NSSearchField(frame:.zero),filter=NSPopUpButton(frame:.zero,pullsDown:false)
    private let results=NSPopUpButton(frame:.zero,pullsDown:false),notice=NSTextField(labelWithString:"")
    private var matches=[LocalAtlas.Destination]()
    private let selectButton:NSButton
    init(_ atlas:LocalAtlas,button:NSButton) {
        self.atlas=atlas;selectButton=button
        super.init()
        query.placeholderString="Search places, aliases, ICAO or country"
        query.delegate=self
        query.sendsSearchStringImmediately=true
        filter.addItem(withTitle:"All regions and landscapes")
        filter.addItems(withTitles:atlas.filters.map(\.label))
        filter.target=self;filter.action=#selector(refresh)
        refresh()
    }
    func controlTextDidChange(_ obj:Notification) {refresh()}
    @objc private func refresh() {
        let slot=filter.indexOfSelectedItem-1
        let group=atlas.filters.indices.contains(slot) ? atlas.filters[slot].id : ""
        matches=atlas.search(query.stringValue,filter:group)
        results.removeAllItems()
        results.addItems(withTitles:matches.map {$0.label+" · "+$0.localizedRegion})
        selectButton.isEnabled = !matches.isEmpty
        notice.stringValue=matches.isEmpty ? "No local catalog match." : "\(matches.count) matches · terrain coverage not checked"
    }
    private var selection:LocalAtlas.Destination? {
        matches.indices.contains(results.indexOfSelectedItem) ? matches[results.indexOfSelectedItem] : nil
    }
    static func choose(_ atlas:LocalAtlas)->LocalAtlas.Destination? {
        let alert=NSAlert()
        alert.messageText="Tailfin Offline Atlas"
        alert.informativeText="Browse the local catalog. The selected location will only open if the supplied terrain covers it."
        let select=alert.addButton(withTitle:"Check terrain and fly")
        alert.addButton(withTitle:"Cancel")
        let picker=AtlasPicker(atlas,button:select)
        let stack=NSStackView(views:[picker.query,picker.filter,picker.results,picker.notice])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing=8
        stack.frame=NSRect(x:0,y:0,width:420,height:120)
        picker.query.widthAnchor.constraint(equalToConstant:380).isActive=true
        picker.results.widthAnchor.constraint(equalToConstant:380).isActive=true
        alert.accessoryView=stack
        alert.window.initialFirstResponder=picker.query
        NSApp.activate(ignoringOtherApps:true)
        guard alert.runModal() == .alertFirstButtonReturn else {return nil}
        return picker.selection
    }
}
#endif
