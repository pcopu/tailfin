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

enum AtlasSelection {
    case destination(LocalAtlas.Destination,LocalAtlas.Mode)
    case flyby(String)
}

@MainActor enum AtlasFlybyReview {
    static func confirm(_ source:String,atlas:LocalAtlas,profile:FlightAirframe,allowAircraftChange:Bool)throws->AtlasFlyby.Preview? {
        let result=try AtlasFlyby.preview(source,atlas:atlas,profile:profile,allowAircraftChange:allowAircraftChange)
        let view=result.frame
        let fix=AtlasCoordinate.from(latitude:view.lat,longitude:view.lon)
        let alert=NSAlert()
        alert.messageText=result.label
        alert.informativeText=(fix?.formatted ?? "Flyby origin")+" · "+view.aircraft+" · "+String(Int(view.altM)) +
            " m · camera "+String(view.shotId) + "\nThe link is read locally. Flying requires supplied terrain."
        alert.addButton(withTitle:"Check terrain and fly")
        alert.addButton(withTitle:"Cancel")
        return alert.runModal() == .alertFirstButtonReturn ? result:nil
    }
    static func prompt(initial:String)->String? {
        let alert=NSAlert()
        alert.messageText="Load a Flyby"
        alert.informativeText="Paste a Tailfin code or link. No website will open."
        let input=NSTextField(string:initial)
        input.frame=NSRect(x:0,y:0,width:410,height:25)
        alert.accessoryView=input;alert.window.initialFirstResponder=input
        alert.addButton(withTitle:"Review");alert.addButton(withTitle:"Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else {return nil}
        return input.stringValue
    }
}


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
    private let preview = AtlasPreviewView(directory: ProcessInfo.processInfo.environment["TAILFIN_ATLAS_PREVIEW_DIRECTORY"])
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
            if AtlasFlyby.sharedInput(query.stringValue) {matches=[]}
            else if let point=AtlasCoordinate.parse(query.stringValue),let fix=point.destination() {matches=[fix]}
            else {matches=atlas.search(query.stringValue,filter:group)}
        }
        query.isEnabled=collection.indexOfSelectedItem==0
        filter.isEnabled=query.isEnabled
        results.removeAllItems()
        results.addItems(withTitles:matches.map {$0.label+" · "+$0.localizedRegion})
        if let previous,let index=matches.firstIndex(where:{$0.id==previous}) {results.selectItem(at:index)}
        let pasted=AtlasFlyby.sharedInput(query.stringValue)
        selectButton.isEnabled = !matches.isEmpty || pasted
        selectButton.title=pasted ? "Review Flyby":"Check terrain and fly"
        selectionChanged()
        if pasted {
            notice.stringValue="Flight link or code · reviewed locally before loading"
            return
        }
        if selection?.id==AtlasCoordinate.previewID {
            notice.stringValue="Coordinate preview only · terrain coverage not checked"
            return
        }
        notice.stringValue=matches.isEmpty ? "No local catalog match." : "\(matches.count) matches · terrain coverage not checked"
    }
    @objc private func selectionChanged() {
        preview.select(selection)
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
    static func choose(_ atlas:LocalAtlas,state:AtlasPreferences,stateFile:URL?)->AtlasSelection? {
        let alert=NSAlert()
        alert.messageText="Tailfin Offline Atlas"
        alert.informativeText="Browse the local catalog. The selected location will only open if the supplied terrain covers it."
        let select=alert.addButton(withTitle:"Check terrain and fly")
        alert.addButton(withTitle:"Cancel")
        alert.addButton(withTitle:"Load a Flyby…")
        let picker=AtlasPicker(atlas,button:select,state:state,stateFile:stateFile)
        let stack=NSStackView(views:[picker.collection,picker.query,picker.filter,picker.results,picker.mode,picker.save,picker.surprise,picker.notice,picker.preview])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing=8
        stack.frame=NSRect(x:0,y:0,width:420,height:228)
        picker.query.widthAnchor.constraint(equalToConstant:380).isActive=true
        picker.results.widthAnchor.constraint(equalToConstant:380).isActive=true
        picker.preview.widthAnchor.constraint(equalToConstant:380).isActive=true
        picker.preview.heightAnchor.constraint(equalToConstant:140).isActive=true
        if !picker.preview.isHidden { stack.frame.size.height += 148 }
        alert.accessoryView=stack
        alert.window.initialFirstResponder=picker.query
        NSApp.activate(ignoringOtherApps:true)
        let action=alert.runModal()
        if action == .alertThirdButtonReturn {
            return AtlasFlybyReview.prompt(initial:picker.query.stringValue).map(AtlasSelection.flyby)
        }
        guard action == .alertFirstButtonReturn else {return nil}
        if AtlasFlyby.sharedInput(picker.query.stringValue) {return .flyby(picker.query.stringValue)}
        guard let selection=picker.selection else {return nil}
        return .destination(selection,LocalAtlas.Mode.allCases[picker.mode.indexOfSelectedItem])
    }
}
#endif
