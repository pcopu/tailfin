#if os(macOS)
import AppKit
import TailfinCore

/// Preflight counterpart of the original Hangar's aircraft and painted-livery choice.
@MainActor final class LocalHangarPicker:NSObject {
    private let planes:[LocalHangar.Aircraft],locale:String
    private let plane=NSPopUpButton(frame:.zero,pullsDown:false),paint=NSPopUpButton(frame:.zero,pullsDown:false)
    private let detail=NSTextField(wrappingLabelWithString:""),mark=NSTextField(wrappingLabelWithString:"")
    private let fly:NSButton,source:LocalHangar
    private let inspect=NSButton(title:"Inspect in 3D…",target:nil,action:nil)
    private let active:FlightAirframe?
    private var pendingPaint:[String:String]=[:]
    private let fmt=NumberFormatter()
    init(planes:[LocalHangar.Aircraft],profile:FlightAirframe?,button:NSButton,locale:String,live:Bool,source:LocalHangar) {
        active=live ? profile:nil
        self.planes=planes;self.fly=button;self.locale=locale;self.source=source
        fmt.locale=Locale(identifier:locale);fmt.maximumFractionDigits=2
        super.init()
        plane.setAccessibilityLabel(t("tabs.hangar"))
        paint.setAccessibilityLabel(t("studio.paint"))
        plane.autoenablesItems=false
        paint.autoenablesItems=false
        for card in planes {
            let status=card.choices.isEmpty ? " · No local model":card.profile==active ? " · "+t("hangar.current"):""
            plane.addItem(withTitle:card.name+" · "+card.tag+status)
            plane.lastItem?.isEnabled = !card.choices.isEmpty
        }
        let requested=planes.firstIndex(where:{$0.profile==profile && !$0.choices.isEmpty})
        if let i=requested ?? planes.firstIndex(where:{!$0.choices.isEmpty}) {plane.selectItem(at:i)}
        plane.target=self;plane.action=#selector(changeAircraft)
        paint.target=self;paint.action=#selector(changePaint)
        inspect.target=self;inspect.action=#selector(inspectAircraft)
        detail.maximumNumberOfLines=3;mark.maximumNumberOfLines=5
        changeAircraft()
    }
    private func t(_ key:String)->String { FlightLanguage.text(key,locale:locale) }
    private var current:LocalHangar.Aircraft? {
        planes.indices.contains(plane.indexOfSelectedItem) ? planes[plane.indexOfSelectedItem] : nil
    }
    private var choice:LocalHangar.Choice? {
        guard let current,let id=paint.selectedItem?.representedObject as? String else {return nil}
        return current.choices.first(where:{$0.id==id})
    }
    @objc private func changeAircraft(){
        paint.removeAllItems()
        if let current {
            for p in current.choices {
                let item=NSMenuItem(title:p.label,action:nil,keyEquivalent:"")
                item.representedObject=p.id
                paint.menu?.addItem(item)
            }
            if let selected=pendingPaint[current.id] ?? current.selected,let i=current.choices.firstIndex(where:{$0.id==selected}) {
                paint.selectItem(at:i)
            }
            else {paint.select(nil)}
        }
        changePaint()
    }
    @objc private func changePaint(){
        fly.isEnabled=choice != nil;inspect.isEnabled=choice != nil
        guard let current else {detail.stringValue="";mark.stringValue="";return}
        let span=fmt.string(from:NSNumber(value:current.wingspan)) ?? String(current.wingspan)
        let family=t(current.profile == .heavy ? "hangar.widebody":"hangar.piston")
        let cruise=fmt.string(from:NSNumber(value:current.cruise)) ?? String(Int(current.cruise))
        detail.stringValue=family+"\n"+t("hangar.span")+" "+span+" m · "+t("hangar.speed")+" "+cruise+" kt"
        fly.title=current.profile==active ? t("studio.save"):t("hangar.switch")
        paint.isEnabled = !current.choices.isEmpty
        guard !current.choices.isEmpty else {mark.stringValue="No local model for this aircraft.";return}
        guard let p=choice else {mark.stringValue="Saved paint unavailable locally. Choose an available paint or prepare its local GLB.";return}
        pendingPaint[current.id]=p.id
        if p.paintsStock {
            mark.stringValue="The selected local finish is rendered natively on the stock aircraft."
        } else if p.id=="stock" {
            mark.stringValue="Local stock aircraft. No generated paint or markings are applied."
        } else {
            let marks=[p.finish.airline,p.finish.github,p.finish.x].filter(\.visible).map(\.text).joined(separator:" · ")
            let unbound=p.unbound.isEmpty ? "" : "\nNot applied: "+p.unbound.joined(separator:", ")
            mark.stringValue=(marks.isEmpty ? t("studio.hide") : marks)+unbound
        }
    }
    @objc private func inspectAircraft(){
        guard let plane=current,let selected=choice else {return}
        HangarPreviewMetal.present(title:plane.name,label:selected.label,close:t("album.cancel")) {
            let board=try source.switching(to:plane.profile,id:selected.id,optics:true)
            return try HangarPreviewMetal.make(board,span:plane.wingspan)
        }
    }

    @objc private func editPaint(){
        guard let current else {return}
        let start=choice?.finish ?? current.savedFinish
        let preview:((AircraftFinish)->Void)?
        if current.choices.contains(where:{$0.id=="stock"}) {
            let source=self.source,close=t("album.cancel")
            preview={finish in
                HangarPreviewMetal.present(title:current.name,label:"Paint draft · Preview only. Nothing saved.",close:close) {
                    let art=current.localBadges
                    if current.profile == .light {
                        let draft=try source.inspectCirrusDraft(finish,art:art)
                        return try HangarPreviewMetal.make(model:draft.model,profile:.light,span:current.wingspan,
                                                          paint:(finish,art),cirrus:draft.base)
                    }
                    let model=try source.inspectAirlinerDraft(finish,art:art).model
                    return try HangarPreviewMetal.make(model:model,profile:.heavy,span:current.wingspan,paint:(finish,art))
                }
            }
        } else {preview=nil}
        guard let selected=LocalLiveryDraft.edit(current,start,locale:locale,preview:preview),
              let i=current.choices.firstIndex(where:{$0.id==selected.id}) else {return}
        paint.selectItem(at:i)
        changePaint()
    }
    static func select(_ planes:[LocalHangar.Aircraft],profile:FlightAirframe?,locale:String,source:LocalHangar,live:Bool=false,liveDraft:(()->Void)?=nil)->LocalHangar.Choice? {
        guard planes.contains(where:{!$0.choices.isEmpty}) else {return nil}
        let box=NSAlert()
        box.messageText=FlightLanguage.text("tabs.hangar",locale:locale)
        box.informativeText=live ? "Choose a local aircraft or paint. Aircraft changes preserve the current flight and reset camera offsets." :
            "Board a locally prepared aircraft. No aircraft assets are downloaded."
        let go=box.addButton(withTitle:FlightLanguage.text("hangar.switch",locale:locale))
        box.addButton(withTitle:FlightLanguage.text("studio.cancel",locale:locale)).keyEquivalent="\u{1b}"
        if liveDraft != nil {box.addButton(withTitle:profile == .light ? "Paint Current Cirrus…":"Paint Current A350…")}
        let picker=LocalHangarPicker(planes:planes,profile:profile,button:go,locale:locale,live:live,source:source)
        let panel=NSStackView(views:[picker.plane,picker.detail,
            NSTextField(labelWithString:FlightLanguage.text("studio.paint",locale:locale)),picker.paint,picker.mark,picker.inspect,
            NSButton(title:FlightLanguage.text("studio.edit",locale:locale),target:picker,action:#selector(editPaint))])
        panel.orientation = .vertical;panel.alignment = .leading;panel.spacing=9
        for field:NSView in [picker.plane,picker.detail,picker.paint,picker.mark] {
            field.widthAnchor.constraint(equalToConstant:440).isActive=true
        }
        picker.mark.heightAnchor.constraint(greaterThanOrEqualToConstant:52).isActive=true
        panel.frame.size=panel.fittingSize
        box.accessoryView=panel
        let choice=box.runModal()
        if choice == .alertThirdButtonReturn {liveDraft?();return nil}
        guard choice == .alertFirstButtonReturn else {return nil}
        return picker.choice
    }
}
#endif
