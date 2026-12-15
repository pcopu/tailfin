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
    private let detail=NSTextField(wrappingLabelWithString:"")
    private let linkStatus=NSTextField(wrappingLabelWithString:"")
    private let copyLink=NSButton(title:"Copy destination link",target:nil,action:nil)
    private let survey=NSButton(title:"Frame landmark",target:nil,action:nil)
    private let formation=NSButton(title:"Follow aircraft",target:nil,action:nil)
    private let deployment:String?
    private var launch:LocalAtlas.Mode?
    private let collection=NSPopUpButton(frame:.zero,pullsDown:false)
    private let save=NSButton(title:"Save place",target:nil,action:nil)
    private let surprise=NSButton(title:"Surprise me",target:nil,action:nil)
    private let query=NSSearchField(frame:.zero),filter=NSPopUpButton(frame:.zero,pullsDown:false)
    private let results=NSPopUpButton(frame:.zero,pullsDown:false),notice=NSTextField(labelWithString:"")
    private var matches=[LocalAtlas.Destination]()
    private let preview = AtlasPreviewView(directory: ProcessInfo.processInfo.environment["TAILFIN_ATLAS_PREVIEW_DIRECTORY"])
    private let selectButton:NSButton
    init(_ atlas:LocalAtlas,button:NSButton,state:AtlasPreferences,stateFile:URL?,deployment:String?) {
        self.atlas=atlas;selectButton=button;self.state=state;self.stateFile=stateFile;self.deployment=deployment
        super.init()
        query.placeholderString="Search places, ICAO, or enter coordinates"
        query.delegate=self
        query.sendsSearchStringImmediately=true
        copyLink.target=self;copyLink.action=#selector(copyDestination)
        copyLink.title=deployment == nil ? "Copy destination code" : "Copy destination link"
        survey.target=self;survey.action=#selector(launchSurvey)
        formation.target=self;formation.action=#selector(launchFormation)
        linkStatus.isSelectable=true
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
        selectButton.title=pasted ? "Review Flyby":"Fly here"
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
        survey.isEnabled=selection?.direct != nil
        formation.isEnabled=selection != nil
        copyLink.isEnabled=selection != nil
        linkStatus.stringValue=""
        detail.stringValue=selection.map { place in
            let coords=AtlasCoordinate.from(latitude:place.lat,longitude:place.lon)
            let fix=coords?.polarClamped == false ? coords?.formatted : nil
            let altitude=place.recommendedAltM.formatted(.number.locale(Locale(identifier:atlas.locale)))+" m"
            return [place.label,place.localizedRegion,fix,altitude].compactMap {$0}.joined(separator:" · ")
        } ?? ""
        save.title=selection.map {state.saved.contains($0.id)} == true ? "Remove from saved" : "Save place"
    }
    @objc private func launchSurvey() {
        guard selection?.direct != nil else {return}
        launch = .survey; NSApp.stopModal()
    }
    @objc private func launchFormation() {
        guard selection != nil else {return}
        launch = .formation; NSApp.stopModal()
    }
    @objc private func copyDestination() {
        guard let place=selection else {return}
        let id=place.id == AtlasCoordinate.previewID ? nil : place.id
        guard let text=try? AtlasDestinationLink.make(landmark:id,coordinate:SIMD2(place.lat,place.lon),deployment:deployment)
        else {linkStatus.stringValue="Destination link unavailable";return}
        let paste=NSPasteboard.general
        paste.clearContents()
        linkStatus.stringValue=paste.setString(text,forType:.string) ? "Copied" : text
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
    static func choose(_ atlas:LocalAtlas,state:AtlasPreferences,stateFile:URL?,deployment:String?=nil)->AtlasSelection? {
        let alert=NSAlert()
        alert.messageText="Tailfin Offline Atlas"
        alert.informativeText="Browse the local catalog. The selected location will only open if the supplied terrain covers it."
        let select=alert.addButton(withTitle:"Fly here")
        alert.addButton(withTitle:"Cancel")
        alert.addButton(withTitle:"Load a Flyby…")
        let picker=AtlasPicker(atlas,button:select,state:state,stateFile:stateFile,deployment:deployment)
        let actions=NSStackView(views:[picker.survey,picker.formation,picker.copyLink])
        actions.orientation = .horizontal
        let stack=NSStackView(views:[picker.collection,picker.query,picker.filter,picker.results,picker.detail,actions,picker.linkStatus,picker.save,picker.surprise,picker.notice,picker.preview])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing=8
        stack.frame=NSRect(x:0,y:0,width:440,height:280)
        picker.detail.widthAnchor.constraint(equalToConstant:420).isActive=true
        picker.linkStatus.widthAnchor.constraint(equalToConstant:420).isActive=true
        picker.query.widthAnchor.constraint(equalToConstant:380).isActive=true
        picker.results.widthAnchor.constraint(equalToConstant:380).isActive=true
        picker.preview.widthAnchor.constraint(equalToConstant:380).isActive=true
        picker.preview.heightAnchor.constraint(equalToConstant:140).isActive=true
        if !picker.preview.isHidden { stack.frame.size.height += 148 }
        alert.accessoryView=stack
        alert.window.initialFirstResponder=picker.query
        NSApp.activate(ignoringOtherApps:true)
        let action=alert.runModal()
        if let launch=picker.launch,let selection=picker.selection {return .destination(selection,launch)}
        if action == .alertThirdButtonReturn {
            return AtlasFlybyReview.prompt(initial:picker.query.stringValue).map(AtlasSelection.flyby)
        }
        guard action == .alertFirstButtonReturn else {return nil}
        if AtlasFlyby.sharedInput(picker.query.stringValue) {return .flyby(picker.query.stringValue)}
        guard let selection=picker.selection else {return nil}
        return .destination(selection,selection.direct == nil ? .formation : .chase)
    }
}
#endif
