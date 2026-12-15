#if os(macOS)
import AppKit
import TailfinCore

/// Shows only locally materialized text. A recipient is chosen and any send
/// is initiated by the user in the OS share picker, never by Tailfin.
@MainActor final class NativeFlybyShare:NSObject {
    private let payload:FlybyCaption
    private let locale:String
    private let status=NSTextField(labelWithString:"")
    private var picker:NSSharingServicePicker?
    private let field:NSTextField

    init(_ payload:FlybyCaption,locale:String) {
        self.payload=payload;self.locale=locale
        field=NSTextField(wrappingLabelWithString:payload.caption)
        field.isSelectable=true
        super.init()
    }

    private func text(_ key:String)->String {FlightLanguage.text("flyby."+key,locale:locale)}

    /// True only when the pilot explicitly chose Import. Photo sharing
    /// has no flight viewport and therefore omits the navigation action.
    @discardableResult func present(allowImport:Bool=false)->Bool {
        let alert=NSAlert()
        alert.messageText=text("title")
        alert.informativeText=text("privacy")
        alert.addButton(withTitle:"Done")
        if allowImport {alert.addButton(withTitle:text("load")+"…")}
        let share=NSButton(title:text("share")+"…",target:self,action:#selector(share(_:)))
        let copy=NSButton(title:"Copy caption",target:self,action:#selector(copyCaption))
        let buttons=NSStackView(views:[share,copy])
        buttons.orientation = .horizontal;buttons.spacing=10
        let stack=NSStackView(views:[field,buttons,status])
        stack.orientation = .vertical;stack.alignment = .leading;stack.spacing=8
        field.widthAnchor.constraint(equalToConstant:405).isActive=true
        status.widthAnchor.constraint(equalToConstant:405).isActive=true
        stack.frame.size=stack.fittingSize
        alert.accessoryView=stack
        let response=alert.runModal()
        picker=nil
        return allowImport && response == .alertSecondButtonReturn
    }

    @objc private func copyCaption() {
        let paste=NSPasteboard.general
        paste.clearContents()
        if paste.setString(payload.caption,forType:.string) {status.stringValue=text("copied")}
        else {status.stringValue=text("manual")}
    }

    @objc private func share(_ sender:NSButton) {
        let items:[Any]=[payload.caption]
        guard !NSSharingService.sharingServices(forItems:items).isEmpty else {copyCaption();return}
        let candidate=NSSharingServicePicker(items:items)
        picker=candidate
        candidate.show(relativeTo:sender.bounds,of:sender,preferredEdge:.minY)
    }
}
#endif
