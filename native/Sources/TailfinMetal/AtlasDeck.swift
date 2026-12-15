import Foundation
import TailfinCore

enum AtlasDeck {
    static func preflight(_ frame:FlightPlaceCode.Frame,surface:URL) async throws -> PreparedFlyby {
        do {
            let input=try LocalSurfaceInput.open(surface)
            let window=try await input.initial(SIMD2(frame.lat,frame.lon))
            return try PreparedFlyby.make(frame,anchor:input.anchor,mesh:window.surface.mesh)
        } catch {throw LocalAtlas.Issue.terrain}
    }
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
    private let atlas:LocalAtlas,stateFile:URL?
    private var state:AtlasPreferences
    private let mode=NSPopUpButton(frame:.zero,pullsDown:false)
    private let collection=NSPopUpButton(frame:.zero,pullsDown:false)
    private let save=NSButton(title:"Save place",target:nil,action:nil)
    private let surprise=NSButton(title:"Surprise me",target:nil,action:nil)
    private let query=NSSearchField(frame:.zero),filter=NSPopUpButton(frame:.zero,pullsDown:false)
    private let results=NSPopUpButton(frame:.zero,pullsDown:false),notice=NSTextField(labelWithString:"")
    private var matches=[LocalAtlas.Destination]()
    private let selectButton:NSButton
    init(_ atlas:LocalAtlas,button:NSButton,state:AtlasPreferences,stateFile:URL?) {
        self.atlas=atlas;selectButton=button;self.state=state;self.stateFile=stateFile
        super.init()
        query.placeholderString="Search places, ICAO, or enter coordinates"
        query.delegate=self
        query.sendsSearchStringImmediately=true
        mode.addItems(withTitles:["Fly here · Chase","Survey · Frame landmark","Formation · Follow aircraft"])
        mode.selectItem(at:2)
        mode.menu?.autoenablesItems=false
        filter.addItem(withTitle:"All regions and landscapes")
        filter.addItems(withTitles:atlas.filters.map(\.label))
        filter.target=self;filter.action=#selector(filterChanged)
        collection.addItems(withTitles:["All destinations","Saved","Recent choices"])
        collection.target=self;collection.action=#selector(collectionChanged)
        surprise.target=self;surprise.action=#selector(shuffle)
        save.target=self;save.action=#selector(toggleSave)
        save.isHidden=stateFile==nil
        collection.isHidden=stateFile==nil
        results.target=self;results.action=#selector(selectionChanged)
        refresh()
    }
    func controlTextDidChange(_ obj:Notification) {
        collection.selectItem(at:0);refresh(preserve:false)
    }
    @objc private func filterChanged() {
        collection.selectItem(at:0);refresh(preserve:false)
    }
    @objc private func collectionChanged() {
        filter.selectItem(at:0);query.stringValue="";refresh(preserve:false)
    }
    @objc private func shuffle() {
        let ordered=atlas.search("",filter:"")
        guard let result=AtlasSurprise.choose(matches:matches.map(\.id),ordered:ordered.map(\.id),
                                              selected:selection?.id,unit:Double.random(in:0..<1)) else {return}
        if result.resetCollection {
            collection.selectItem(at:0);collectionChanged()
        }
        guard let index=matches.firstIndex(where:{$0.id==result.id}) else {return}
        results.selectItem(at:index);selectionChanged()
    }
    private func refresh(preserve:Bool=true) {
        let previous=preserve ? selection?.id:nil
        let slot=filter.indexOfSelectedItem-1
        let group=atlas.filters.indices.contains(slot) ? atlas.filters[slot].id : ""
        switch collection.indexOfSelectedItem {
        case 1: matches=atlas.linked(state.saved)
        case 2: matches=atlas.linked(state.recent)
        default:
            if let point=AtlasCoordinate.parse(query.stringValue),let fix=point.destination() {matches=[fix]}
            else {matches=atlas.search(query.stringValue,filter:group)}
        }
        query.isEnabled=collection.indexOfSelectedItem==0
        filter.isEnabled=query.isEnabled
        results.removeAllItems()
        results.addItems(withTitles:matches.map {$0.label+" · "+$0.localizedRegion})
        if let previous,let index=matches.firstIndex(where:{$0.id==previous}) {results.selectItem(at:index)}
        selectButton.isEnabled = !matches.isEmpty
        selectionChanged()
        if selection?.id==AtlasCoordinate.previewID {
            notice.stringValue="Coordinate preview only · terrain coverage not checked"
            return
        }
        notice.stringValue=matches.isEmpty ? "No local catalog match." : "\(matches.count) matches · terrain coverage not checked"
    }
    @objc private func selectionChanged() {
        save.isEnabled=selection != nil && selection?.id != AtlasCoordinate.previewID
        let canDirect=selection?.direct != nil
        mode.item(at:0)?.isEnabled=canDirect
        mode.item(at:1)?.isEnabled=canDirect
        if !canDirect && mode.indexOfSelectedItem<2 {mode.selectItem(at:2)}
        save.title=selection.map {state.saved.contains($0.id)} == true ? "Remove from saved" : "Save place"
    }
    @objc private func toggleSave() {
        guard let stateFile,let selection,selection.id != AtlasCoordinate.previewID else {return}
        var updated=state
        updated.toggle(selection.id)
        do {try updated.write(stateFile);state=updated;refresh()}
        catch {notice.stringValue="Could not save the local Atlas preferences."}
    }

    private var selection:LocalAtlas.Destination? {
        matches.indices.contains(results.indexOfSelectedItem) ? matches[results.indexOfSelectedItem] : nil
    }
    static func choose(_ atlas:LocalAtlas,state:AtlasPreferences,stateFile:URL?)->(LocalAtlas.Destination,LocalAtlas.Mode)? {
        let alert=NSAlert()
        alert.messageText="Tailfin Offline Atlas"
        alert.informativeText="Browse the local catalog. The selected location will only open if the supplied terrain covers it."
        let select=alert.addButton(withTitle:"Check terrain and fly")
        alert.addButton(withTitle:"Cancel")
        let picker=AtlasPicker(atlas,button:select,state:state,stateFile:stateFile)
        let stack=NSStackView(views:[picker.collection,picker.query,picker.filter,picker.results,picker.mode,picker.save,picker.surprise,picker.notice])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing=8
        stack.frame=NSRect(x:0,y:0,width:420,height:228)
        picker.query.widthAnchor.constraint(equalToConstant:380).isActive=true
        picker.results.widthAnchor.constraint(equalToConstant:380).isActive=true
        alert.accessoryView=stack
        alert.window.initialFirstResponder=picker.query
        NSApp.activate(ignoringOtherApps:true)
        guard alert.runModal() == .alertFirstButtonReturn else {return nil}
        guard let selection=picker.selection else {return nil}
        return (selection,LocalAtlas.Mode.allCases[picker.mode.indexOfSelectedItem])
    }
}
#endif
