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
    case flyby(AtlasFlyby.Preview)
}

@MainActor enum AtlasFlybyReview {
    /// Edit -> review -> fly. Invalid codes and incompatible aircraft stay in
    /// the edit flow; neither Cancel nor Back starts a flight or a web request.
    static func confirm(_ initial:String,editing:Bool,atlas:LocalAtlas,profile:FlightAirframe,
                        allowAircraftChange:Bool,locale:String)->AtlasFlyby.Preview? {
        func t(_ key:String)->String {FlightLanguage.text(key,locale:locale)}
        var source=initial,edit=editing,warning:String?
        while true {
            if edit {
                let alert=NSAlert()
                alert.messageText=t("flyby.load")+" · "+t("flyby.title")
                alert.informativeText=[warning,t("flyby.placeholder"),"Read locally. No website will open."]
                    .compactMap {$0}.joined(separator:"\n")
                let input=NSTextField(string:source)
                input.setAccessibilityLabel(t("flyby.placeholder"))
                input.frame=NSRect(x:0,y:0,width:430,height:25)
                alert.accessoryView=input;alert.window.initialFirstResponder=input
                alert.addButton(withTitle:"Review")
                alert.addButton(withTitle:t("studio.cancel")).keyEquivalent="\u{1b}"
                alert.addButton(withTitle:t("flyby.paste"))
                let response=alert.runModal()
                if response == .alertThirdButtonReturn {
                    guard let pasted=NSPasteboard.general.string(forType:.string),
                          !pasted.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {
                        source=input.stringValue;warning=t("flyby.manual");continue
                    }
                    source=pasted
                } else if response == .alertFirstButtonReturn {source=input.stringValue}
                else {return nil}
            }
            edit=true;warning=nil
            let preview:AtlasFlyby.Preview
            do {
                preview=try AtlasFlyby.preview(source,atlas:atlas,profile:profile,allowAircraftChange:allowAircraftChange)
            } catch let issue as AtlasFlyby.Issue {
                warning=issue.localizedDescription;continue
            } catch {
                warning=t("flyby.invalid");continue
            }
            let view=preview.frame
            let fix=preview.coordinates ?? preview.label
            let model=view.airframe == .heavy ? "Airbus A350-1000":"Cirrus SR22T G7"
            let numeric=Locale(identifier:locale)
            let altitude=(preview.place?.recommendedAltM ?? view.altM).rounded().formatted(.number.locale(numeric))
            var lines=[model+" · "+t(preview.cameraKey)]
            if preview.kind != "coordinates" {lines.append(fix)}
            lines.append(t("flight.heading")+" "+preview.heading+" · "+altitude+" m")
            if preview.kind=="view" {
                lines.append(t("weather."+view.weather)+" · "+t("sky.elevation")+" "+view.sunElevation.formatted(.number.locale(numeric))+"°")
            }
            lines.append("Flying requires local terrain coverage.")
            let alert=NSAlert()
            alert.messageText=preview.kind=="coordinates" ? fix:preview.label
            alert.informativeText=lines.joined(separator:"\n")
            alert.addButton(withTitle:t("atlas.fly"))
            alert.addButton(withTitle:t("studio.cancel")).keyEquivalent="\u{1b}"
            alert.addButton(withTitle:t("flyby.back"))
            let response=alert.runModal()
            if response == .alertFirstButtonReturn {return preview}
            if response != .alertThirdButtonReturn {return nil}
        }
    }
}

@MainActor final class AtlasPicker:NSObject,NSSearchFieldDelegate {
    private let atlas:LocalAtlas,stateFile:URL?
    private var state:AtlasPreferences
    private let locale:String
    private func t(_ id:String)->String {FlightLanguage.text(id,locale:locale)}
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
    init(_ atlas:LocalAtlas,button:NSButton,state:AtlasPreferences,stateFile:URL?,deployment:String?,
         activeID:String?,locale:String) {
        self.locale=locale
        self.atlas=atlas;selectButton=button;self.state=state;self.stateFile=stateFile;self.deployment=deployment
        super.init()
        filter.autoenablesItems=false;results.autoenablesItems=false
        query.placeholderString=t("atlas.placeholder")
        query.setAccessibilityLabel(t("atlas.find"))
        collection.setAccessibilityLabel(t("atlas.destinations"))
        filter.setAccessibilityLabel(t("atlas.filter"))
        results.setAccessibilityLabel(t("atlas.results"))
        survey.title=t("atlas.frame");formation.title=t("atlas.follow")
        surprise.title=t("atlas.shuffle")
        query.delegate=self
        query.sendsSearchStringImmediately=true
        copyLink.target=self;copyLink.action=#selector(copyDestination)
        copyLink.title=deployment == nil ? "Copy destination code" : t("atlas.copy")
        survey.target=self;survey.action=#selector(launchSurvey)
        formation.target=self;formation.action=#selector(launchFormation)
        linkStatus.isSelectable=true
        filter.addItem(withTitle:t("atlas.all"))
        for group in atlas.filters {
            filter.menu?.addItem(NSMenuItem(title:group.label,action:nil,keyEquivalent:""))
        }
        filter.target=self;filter.action=#selector(filterChanged)
        collection.addItems(withTitles:[t("atlas.destinations"),t("atlas.saved"),t("atlas.recent")])
        collection.target=self;collection.action=#selector(collectionChanged)
        surprise.target=self;surprise.action=#selector(shuffle)
        save.target=self;save.action=#selector(toggleSave)
        save.isHidden=stateFile==nil
        collection.isHidden=stateFile==nil
        results.target=self;results.action=#selector(selectionChanged)
        refresh(activeID:activeID)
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
    private func refresh(preserve:Bool=true,activeID:String?=nil) {
        let previous=activeID ?? (preserve ? selection?.id:nil)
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
        // Search/filter are escape paths from Saved and Recent, including
        // empty collections. A menu item is keyed by id, never localized title.
        results.removeAllItems()
        for place in matches {
            let text=[place.label,place.icao,place.localizedRegion].compactMap {$0}.joined(separator:" · ")
            let item=NSMenuItem(title:text,action:nil,keyEquivalent:"")
            item.representedObject=place.id
            results.menu?.addItem(item)
        }
        results.isEnabled = !matches.isEmpty
        if !matches.isEmpty {
            results.selectItem(at:matches.firstIndex(where:{$0.id==previous}) ?? 0)
        }
        let pasted=AtlasFlyby.sharedInput(query.stringValue)
        selectButton.isEnabled = !matches.isEmpty || pasted
        selectButton.title=pasted ? t("flyby.load")+"…":t("atlas.fly")
        selectionChanged()
        if pasted {
            notice.stringValue="Flight link or code · reviewed locally before loading"
            return
        }
        if selection?.id==AtlasCoordinate.previewID {
            notice.stringValue=t("atlas.coordinates")+" · terrain coverage not checked"
            return
        }
        let empty=collection.indexOfSelectedItem==1 ? "atlas.emptySaved":collection.indexOfSelectedItem==2 ? "atlas.emptyRecent":"atlas.none"
        notice.stringValue=matches.isEmpty ? t(empty):t("atlas.results")+": "+String(matches.count)+" · terrain coverage not checked"
    }
    @objc private func selectionChanged() {
        preview.select(selection)
        save.isEnabled=selection != nil && selection?.id != AtlasCoordinate.previewID
        survey.isEnabled=selection?.direct != nil
        formation.isEnabled=selection != nil
        copyLink.isEnabled=selection != nil
        linkStatus.stringValue=""
        detail.stringValue=selection.map { place in
            let typed=place.id==AtlasCoordinate.previewID
            let fix=AtlasCoordinate.display(latitude:place.lat,longitude:place.lon,precise:typed)
            let category=atlas.filters.first(where:{$0.id==place.category})?.label
            let altitude=place.recommendedAltM.formatted(.number.locale(Locale(identifier:locale)))+" m"
            let first=[typed ? nil:place.label,place.localizedRegion,category].compactMap {$0}.joined(separator:" · ")
            return first+"\n"+[fix,altitude].compactMap {$0}.joined(separator:" · ")
        } ?? ""
        save.title=selection.map {state.saved.contains($0.id)} == true ? t("atlas.remove") : t("atlas.bookmark")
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
        linkStatus.stringValue=paste.setString(text,forType:.string) ? t("flyby.copied") : text
    }
    @objc private func toggleSave() {
        guard let stateFile,let selection,selection.id != AtlasCoordinate.previewID else {return}
        do {
            // Do not resurrect a separately cleared history, or overwrite
            // bookmarks added elsewhere while the picker was open.
            var updated=try AtlasPreferences.load(stateFile)
            let wantsSave = !state.saved.contains(selection.id)
            if updated.saved.contains(selection.id) != wantsSave {
                updated.toggle(selection.id)
                try updated.write(stateFile)
            }
            state=updated;refresh()
        }
        catch {notice.stringValue="Could not save the local Atlas preferences."}
    }

    private var selection:LocalAtlas.Destination? {
        guard let id=results.selectedItem?.representedObject as? String else {return nil}
        return matches.first(where:{$0.id==id})
    }
    static func choose(_ atlas:LocalAtlas,state:AtlasPreferences,stateFile:URL?,deployment:String?=nil,
                       profile:FlightAirframe,allowAircraftChange:Bool,locale:String,activeID:String?=nil)->AtlasSelection? {
        func t(_ id:String)->String {FlightLanguage.text(id,locale:locale)}
        let alert=NSAlert()
        alert.messageText=t("tabs.atlas")
        alert.informativeText="Browse the local catalog. The selected location will only open if the supplied terrain covers it."
        let select=alert.addButton(withTitle:t("atlas.fly"))
        alert.addButton(withTitle:t("studio.cancel")).keyEquivalent="\u{1b}"
        alert.addButton(withTitle:t("flyby.load")+"…")
        let picker=AtlasPicker(atlas,button:select,state:state,stateFile:stateFile,deployment:deployment,
                               activeID:activeID,locale:locale)
        let views=NSStackView(views:[picker.survey,picker.formation])
        let tools=NSStackView(views:[picker.save,picker.surprise,picker.copyLink])
        views.orientation = .horizontal;tools.orientation = .horizontal
        let stack=NSStackView(views:[picker.collection,picker.query,picker.filter,picker.results,picker.detail,
                                     views,tools,picker.linkStatus,picker.notice,picker.preview])
        stack.orientation = .vertical;stack.alignment = .leading;stack.spacing=8
        for field:NSView in [picker.detail,picker.linkStatus,picker.query,picker.results,picker.preview] {
            field.widthAnchor.constraint(equalToConstant:480).isActive=true
        }
        picker.detail.heightAnchor.constraint(greaterThanOrEqualToConstant:50).isActive=true
        picker.linkStatus.heightAnchor.constraint(greaterThanOrEqualToConstant:18).isActive=true
        picker.preview.heightAnchor.constraint(equalToConstant:140).isActive=true
        stack.frame.size=stack.fittingSize
        alert.accessoryView=stack
        alert.window.initialFirstResponder=picker.query
        NSApp.activate(ignoringOtherApps:true)
        while true {
            let action=alert.runModal()
            if let launch=picker.launch,let selection=picker.selection {return .destination(selection,launch)}
            let source=picker.query.stringValue
            let shared=AtlasFlyby.sharedInput(source)
            if action == .alertThirdButtonReturn || (action == .alertFirstButtonReturn && shared) {
                if let preview=AtlasFlybyReview.confirm(source,editing:!shared,atlas:atlas,profile:profile,
                                                       allowAircraftChange:allowAircraftChange,locale:locale) {
                    return .flyby(preview)
                }
                continue
            }
            guard action == .alertFirstButtonReturn,let selection=picker.selection else {return nil}
            return .destination(selection,selection.direct == nil ? .formation : .chase)
        }
    }
}
#endif
