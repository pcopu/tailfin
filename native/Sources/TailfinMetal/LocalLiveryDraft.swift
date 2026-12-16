#if os(macOS)
import AppKit
import TailfinCore

/// A draft may be inspected, match an already prepared model, or be exported;
/// opening the inspector never changes saved finishes or the current flight.
@MainActor final class LocalLiveryDraft:NSObject,NSTextFieldDelegate {
    private let aircraft:LocalHangar.Aircraft,locale:String
    private var draft:AircraftFinish.Draft
    private let swatch=NSPopUpButton(frame:.zero,pullsDown:false)
    private let toggles=(0..<3).map {_ in NSButton(checkboxWithTitle:"",target:nil,action:nil)}
    private let inputs=(0..<3).map {_ in NSTextField(string:"")}
    private let status=NSTextField(wrappingLabelWithString:""),save:NSButton
    private var selection:LocalHangar.Choice?
    private let draftPreview:((AircraftFinish)->Void)?
    private let inspect=NSButton(title:"Preview Draft in 3D…",target:nil,action:nil)
    private var liveApply=false
    private let wing=NSImageView(frame:.zero),fin=NSImageView(frame:.zero),body=NSImageView(frame:.zero)
    private let finStatus=NSTextField(labelWithString:"A350 tail texture · preview")
    private let bodyStatus=NSTextField(labelWithString:"A350 fuselage texture · preview")
    private let githubWing=NSImageView(frame:.zero),xWing=NSImageView(frame:.zero)
    private var paintedFinKey:String?,paintedBodyKey:String?
    private var bodyWork:Task<Void,Never>?
    private var paintedWing:AircraftFinish.Scheme?
    private func t(_ key:String)->String {FlightLanguage.text(key,locale:locale)}
    private var matching:LocalHangar.Choice? {
        guard let finish=try? draft.finish(aircraft.profile) else {return nil}
        return aircraft.choices.first {$0.id != "stock" && $0.finish.matching(finish)}
    }
    private var composing:Bool {
        inputs.contains {($0.currentEditor() as? NSTextView)?.hasMarkedText() == true}
    }
    init(_ aircraft:LocalHangar.Aircraft,_ start:AircraftFinish,_ locale:String,_ save:NSButton,preview:((AircraftFinish)->Void)?=nil){
        self.aircraft=aircraft;self.locale=locale;self.save=save;self.draftPreview=preview;draft = .init(start)
        super.init()
        swatch.addItems(withTitles:AircraftFinish.schemes(aircraft.profile).map(\.name))
        swatch.target=self;swatch.action=#selector(change)
        inspect.target=self;inspect.action=#selector(inspectDraft)
        for (i,label) in [t("studio.airline"),"GitHub","X"].enumerated() {
            toggles[i].title=label;toggles[i].target=self;toggles[i].action=#selector(change)
            inputs[i].delegate=self;inputs[i].setAccessibilityLabel(label)
        }
        githubWing.imageScaling = .scaleProportionallyDown;xWing.imageScaling = .scaleProportionallyDown
        wing.imageScaling = .scaleProportionallyDown;fin.imageScaling = .scaleProportionallyDown;body.imageScaling = .scaleProportionallyDown
        wing.setAccessibilityLabel("A350 wing texture draft preview, not installed")
        reflect()
    }
    private func reflect(){
        swatch.selectItem(at:AircraftFinish.schemes(aircraft.profile).firstIndex(where:{$0.rawValue==draft.livery}) ?? 0)
        for slot in AircraftFinish.Slot.allCases {
            inputs[slot.rawValue].stringValue=draft[slot].text
            toggles[slot.rawValue].state=draft[slot].visible ? .on : .off
        }
        update()
    }
    private func read(){
        let schemes=AircraftFinish.schemes(aircraft.profile),index=swatch.indexOfSelectedItem
        if schemes.indices.contains(index) {draft.livery=schemes[index].rawValue}
        for slot in AircraftFinish.Slot.allCases {
            let i=slot.rawValue
            draft[slot] = .init(toggles[i].state == .on,inputs[i].stringValue)
        }
    }
    private func update(){
        for i in inputs.indices {inputs[i].isEnabled=toggles[i].state == .on}
        if aircraft.profile == .heavy,let scheme=AircraftFinish.Scheme(rawValue:draft.livery),scheme != paintedWing {
            wing.image=AirlinerWingPreview.raster(scheme)
            if wing.image != nil {paintedWing=scheme}
        }
        if aircraft.profile == .heavy,let finish=try? draft.finish(aircraft.profile) {
            let key=finish.livery+"|"+(finish.airline.visible ? finish.airline.text.uppercased():"")
            if key != paintedFinKey {
                fin.image=AirlinerWingPreview.fin(finish);paintedFinKey=key
            }
            finStatus.stringValue=fin.image == nil ? "Tail preview unavailable · Arial Bold required" : "A350 tail texture · preview"
            let bodyKey=finish.livery+"|"+(finish.airline.visible ? finish.airline.text:"")+"|"+(finish.github.visible ? finish.github.text:"")+"|"+(finish.x.visible ? finish.x.text:"")
            if bodyKey != paintedBodyKey {
                paintedBodyKey=bodyKey;body.image=nil;bodyWork?.cancel()
                if !aircraft.localBadges.has(finish) {
                    bodyStatus.stringValue="Add exact local sponsor outline files to preview these marks."
                } else {
                    bodyStatus.stringValue="Generating A350 fuselage preview…"
                    bodyWork=Task { [weak self] in
                        do {try await Task.sleep(nanoseconds:220_000_000)} catch {return}
                        guard let self,!Task.isCancelled,self.paintedBodyKey==bodyKey else {return}
                        self.body.image=AirlinerWingPreview.body(finish,art:self.aircraft.localBadges)
                        self.bodyStatus.stringValue=self.body.image == nil ? "Fuselage preview unavailable · Arial Bold required":"A350 fuselage texture · preview"
                    }
                }
            }
        } else if let base=aircraft.cirrusBase,let finish=try? draft.finish(.light) {
            let key=finish.livery+"|"+(finish.airline.visible ? finish.airline.text:"")+"|"+(finish.github.visible ? finish.github.text:"")+"|"+(finish.x.visible ? finish.x.text:"")
            if paintedBodyKey != key {
                paintedBodyKey=key;body.image=nil;bodyWork?.cancel()
                githubWing.image=AirlinerWingPreview.cirrusWing(.github,finish:finish,art:aircraft.localBadges)
                xWing.image=AirlinerWingPreview.cirrusWing(.x,finish:finish,art:aircraft.localBadges)
                if !FileManager.default.fileExists(atPath:base.path),
                   !FileManager.default.fileExists(atPath:base.deletingLastPathComponent().appendingPathComponent("fuselage_color.webp").path) {
                    bodyStatus.stringValue="Cirrus preview requires the local original fuselage color atlas."
                }
                else if !aircraft.localBadges.has(finish) {bodyStatus.stringValue="Add exact local sponsor outline files or hide those marks."}
                else {
                    bodyStatus.stringValue="Generating original Cirrus paint…"
                    bodyWork=Task { [weak self] in
                        do {try await Task.sleep(nanoseconds:220_000_000)} catch {return}
                        guard let self,!Task.isCancelled,self.paintedBodyKey==key else {return}
                        self.body.image=AirlinerWingPreview.cirrus(finish,base:base,art:self.aircraft.localBadges)
                        self.bodyStatus.stringValue=self.body.image == nil ? "Cirrus preview unavailable · check the local base PNG and Arial Bold":"Cirrus fuselage atlas · preview"
                    }
                }
            }
        } else {
            fin.image=nil;paintedFinKey=nil;body.image=nil;paintedBodyKey=nil;bodyWork?.cancel()
            githubWing.image=nil;xWing.image=nil
        }
        selection=matching
        let missingArtwork=(try? draft.finish(aircraft.profile)).map {!aircraft.localBadges.has($0)} ?? false
        save.isEnabled = !composing && draft.invalid.isEmpty && (!liveApply || !missingArtwork)
        inspect.isEnabled = !composing && draft.invalid.isEmpty && !missingArtwork
        save.title=liveApply ? "Apply for This Flight":(selection == nil ? "Export Paint Draft…" : t("studio.save"))
        if let bad=draft.invalid.first, !composing {
            let labels=[t("studio.airline"),"GitHub","X"]
            status.stringValue=labels[bad.rawValue]+": "+(bad.clean(draft[bad].text).unicodeScalars.count>bad.limit ?
                t("studio.limit").replacingOccurrences(of:"{{limit}}",with:String(bad.limit)) : t("studio.invalid"))
        } else {
            status.stringValue=liveApply ? (missingArtwork ? "Add matching local sponsor outlines or hide those marks.":"Only these paint textures change. Flight and camera are kept.") : selection == nil ? "Export for local baking. The draft alone does not repaint the aircraft." :
                "A matching prepared aircraft is available."
        }
    }
    @objc private func inspectDraft(){
        read()
        guard !composing,let finish=try? draft.finish(aircraft.profile),
              aircraft.localBadges.has(finish) else {return}
        draftPreview?(finish)
    }
    @objc private func change(){read();update()}
    @objc private func brand(){read();draft.preset(creator:false);reflect()}
    @objc private func creator(){read();draft.preset(creator:true);reflect()}
    @objc private func hide(){read();draft.hide();reflect()}
    @objc private func factory(){draft = .init(.factory(aircraft.profile));reflect()}
    func controlTextDidChange(_ obj:Notification){change()}
    private func panel()->NSStackView {
        let actions=NSStackView(views:[
            NSButton(title:"TAILFIN",target:self,action:#selector(brand)),NSButton(title:"Felix Yang",target:self,action:#selector(creator)),
            NSButton(title:t("studio.hide"),target:self,action:#selector(hide)),NSButton(title:t("studio.factory"),target:self,action:#selector(factory))])
        let rows:[NSView]=inputs.indices.map{NSStackView(views:[toggles[$0],inputs[$0]])}
        let preview:[NSView]
        if aircraft.profile == .heavy {
            wing.widthAnchor.constraint(equalToConstant:200).isActive=true
            wing.heightAnchor.constraint(equalToConstant:100).isActive=true
            fin.widthAnchor.constraint(equalToConstant:200).isActive=true
            fin.heightAnchor.constraint(equalToConstant:100).isActive=true
            let wingPanel=NSStackView(views:[NSTextField(labelWithString:"A350 wing texture · preview"),wing])
            let finPanel=NSStackView(views:[finStatus,fin])
            wingPanel.orientation = .vertical;finPanel.orientation = .vertical
            body.widthAnchor.constraint(equalToConstant:400).isActive=true
            body.heightAnchor.constraint(equalToConstant:100).isActive=true
            preview=[NSStackView(views:[wingPanel,finPanel]),bodyStatus,body]
        } else {
            body.widthAnchor.constraint(equalToConstant:260).isActive=true
            body.heightAnchor.constraint(equalToConstant:190).isActive=true
            for image in [githubWing,xWing] {
                image.widthAnchor.constraint(equalToConstant:150).isActive=true
                image.heightAnchor.constraint(equalToConstant:28).isActive=true
            }
            githubWing.setAccessibilityLabel("Cirrus GitHub wing marking")
            xWing.setAccessibilityLabel("Cirrus X wing marking")
            preview=[bodyStatus,body,NSTextField(labelWithString:"Cirrus wing decals · preview"),
                     NSStackView(views:[githubWing,xWing])]
        }
        let p=NSStackView(views:[swatch]+(liveApply ? []:[actions])+rows+preview+(draftPreview == nil ? []:[inspect])+[status])
        p.orientation = .vertical;p.alignment = .leading;p.spacing=9
        for input in inputs {input.widthAnchor.constraint(equalToConstant:260).isActive=true}
        status.widthAnchor.constraint(lessThanOrEqualToConstant:420).isActive=true
        p.frame.size=p.fittingSize
        return p
    }
    static func editLive(_ aircraft:LocalHangar.Aircraft,_ start:AircraftFinish,locale:String)->AircraftFinish? {
        let alert=NSAlert()
        alert.messageText="Paint this "+(aircraft.profile == .heavy ? "A350":"Cirrus")+" for this flight"
        alert.informativeText="The current palette stays fixed. Sponsor marks require matching original local outlines. No files are changed."
        let apply=alert.addButton(withTitle:"Apply for This Flight")
        alert.addButton(withTitle:FlightLanguage.text("studio.cancel",locale:locale))
        let editor=LocalLiveryDraft(aircraft,start,locale,apply)
        editor.swatch.isEnabled=false
        editor.liveApply=true
        editor.update();alert.accessoryView=editor.panel()
        guard alert.runModal() == .alertFirstButtonReturn else {return nil}
        editor.read()
        guard !editor.composing,let finish=try? editor.draft.finish(aircraft.profile),finish.livery==start.livery,
              aircraft.localBadges.has(finish) else {return nil}
        return finish
    }
    static func edit(_ aircraft:LocalHangar.Aircraft,_ start:AircraftFinish,locale:String,preview:((AircraftFinish)->Void)?=nil)->LocalHangar.Choice? {
        let alert=NSAlert()
        alert.messageText=FlightLanguage.text("studio.edit",locale:locale)
        alert.informativeText=aircraft.name
        let save=alert.addButton(withTitle:"Export Paint Draft…")
        alert.addButton(withTitle:FlightLanguage.text("studio.cancel",locale:locale))
        let editor=LocalLiveryDraft(aircraft,start,locale,save,preview:preview)
        alert.accessoryView=editor.panel()
        guard alert.runModal() == .alertFirstButtonReturn else {return nil}
        editor.read()
        guard !editor.composing,let finish=try? editor.draft.finish(aircraft.profile) else {return nil}
        if let matched=editor.matching {return matched}
        let panel=NSSavePanel();panel.nameFieldStringValue=aircraft.id+"-finish.json"
        guard panel.runModal() == .OK,let url=panel.url else {return nil}
        do {
            let encoder=JSONEncoder();encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
            try encoder.encode(finish).write(to:url,options:.withoutOverwriting)
        } catch {NSAlert(error:error).runModal()}
        return nil
    }
}
#endif
