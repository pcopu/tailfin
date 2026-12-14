#if os(macOS)
import AppKit
import TailfinCore

/// Preflight counterpart of the original Hangar's aircraft and painted-livery choice.
@MainActor final class LocalHangarPicker:NSObject {
    private let planes:[LocalHangar.Aircraft],locale:String
    private let plane=NSPopUpButton(frame:.zero,pullsDown:false),paint=NSPopUpButton(frame:.zero,pullsDown:false)
    private let detail=NSTextField(wrappingLabelWithString:""),mark=NSTextField(wrappingLabelWithString:"")
    private let fly:NSButton
    private let fmt=NumberFormatter()
    init(planes:[LocalHangar.Aircraft],profile:FlightAirframe?,button:NSButton,locale:String) {
        self.planes=planes;self.fly=button;self.locale=locale
        fmt.locale=Locale(identifier:locale);fmt.maximumFractionDigits=2
        super.init()
        plane.addItems(withTitles:planes.map {$0.name+" · "+$0.tag})
        plane.selectItem(at:planes.firstIndex(where:{$0.profile==profile}) ?? 0)
        plane.target=self;plane.action=#selector(changeAircraft)
        paint.target=self;paint.action=#selector(changePaint)
        detail.maximumNumberOfLines=3;mark.maximumNumberOfLines=5
        changeAircraft()
    }
    private func t(_ key:String)->String { FlightLanguage.text(key,locale:locale) }
    private var current:LocalHangar.Aircraft? {
        planes.indices.contains(plane.indexOfSelectedItem) ? planes[plane.indexOfSelectedItem] : nil
    }
    private var choice:LocalHangar.Choice? {
        guard let current,current.choices.indices.contains(paint.indexOfSelectedItem) else {return nil}
        return current.choices[paint.indexOfSelectedItem]
    }
    @objc private func changeAircraft(){
        paint.removeAllItems()
        if let current {
            paint.addItems(withTitles:current.choices.map(\.label))
            if let selected=current.selected,let i=current.choices.firstIndex(where:{$0.id==selected}) {paint.selectItem(at:i)}
            else {paint.select(nil)}
        }
        changePaint()
    }
    @objc private func changePaint(){
        fly.isEnabled=choice != nil
        guard let current else {detail.stringValue="";mark.stringValue="";return}
        let span=fmt.string(from:NSNumber(value:current.wingspan)) ?? String(current.wingspan)
        detail.stringValue=t("hangar.span")+" "+span+" m · "+t("hangar.speed")+" "+String(Int(current.cruise))+" kt"
        guard let p=choice else {mark.stringValue="Saved paint unavailable locally. Choose an available paint or prepare its local GLB.";return}
        if p.id=="stock" {
            mark.stringValue="Local stock aircraft. No generated paint or markings are applied."
        } else {
            let marks=[p.finish.airline,p.finish.github,p.finish.x].filter(\.visible).map(\.text).joined(separator:" · ")
            let unbound=p.unbound.isEmpty ? "" : "\nNot applied: "+p.unbound.joined(separator:", ")
            mark.stringValue=(marks.isEmpty ? t("studio.hide") : marks)+unbound
        }
    }
    @objc private func editPaint(){
        guard let current else {return}
        let start=choice?.finish ?? current.savedFinish
        guard let selected=LocalLiveryDraft.edit(current,start,locale:locale),
              let i=current.choices.firstIndex(where:{$0.id==selected.id}) else {return}
        paint.selectItem(at:i)
        changePaint()
    }
    static func select(_ planes:[LocalHangar.Aircraft],profile:FlightAirframe?,locale:String,live:Bool=false,liveDraft:(()->Void)?=nil)->LocalHangar.Choice? {
        let box=NSAlert()
        box.messageText=FlightLanguage.text("tabs.hangar",locale:locale)
        box.informativeText=live ? "Apply a prepared finish to the current aircraft. Flight and camera stay unchanged." :
            "Board a locally prepared aircraft. No aircraft assets are downloaded."
        let go=box.addButton(withTitle:FlightLanguage.text(live ? "studio.save" : "hangar.switch",locale:locale))
        box.addButton(withTitle:"Cancel")
        if liveDraft != nil {box.addButton(withTitle:profile == .light ? "Paint Current Cirrus…":"Paint Current A350…")}
        let picker=LocalHangarPicker(planes:planes,profile:profile,button:go,locale:locale)
        let panel=NSStackView(views:[picker.plane,picker.detail,
            NSTextField(labelWithString:FlightLanguage.text("studio.paint",locale:locale)),picker.paint,picker.mark,
            NSButton(title:FlightLanguage.text("studio.edit",locale:locale),target:picker,action:#selector(editPaint))])
        panel.orientation = .vertical;panel.alignment = .leading;panel.spacing=9
        picker.mark.widthAnchor.constraint(lessThanOrEqualToConstant:420).isActive=true
        panel.frame.size=panel.fittingSize
        box.accessoryView=panel
        let choice=box.runModal()
        if choice == .alertThirdButtonReturn {liveDraft?();return nil}
        guard choice == .alertFirstButtonReturn else {return nil}
        return picker.choice
    }
}
#endif
