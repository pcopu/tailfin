#if os(macOS)
import AppKit
import TailfinCore

@MainActor enum FlightHandlingPanel {
    static func choose(_ current:FlightHandling,persistent:Bool,experimentalLightning:Bool)->FlightHandling? {
        let box=NSAlert()
        box.messageText="Flight options"
        box.informativeText=persistent ? "Changes are saved to your local handling file." : "Changes apply only to this flight session."
        box.addButton(withTitle:"Apply")
        box.addButton(withTitle:"Cancel")
        let response=NSPopUpButton(frame:.zero,pullsDown:false)
        let modes=FlightHandling.Response.allCases
        response.addItems(withTitles:modes.map {$0.rawValue.capitalized})
        response.selectItem(at:modes.firstIndex(of:current.turnResponse) ?? 1)
        let toggle=NSButton(checkboxWithTitle:"Level wings when bank control is released",target:nil,action:nil)
        toggle.state=current.autoLevel ? .on : .off
        let flash=NSPopUpButton(frame:.zero,pullsDown:false)
        flash.addItems(withTitles:["Follow system Reduce Motion","Reduce flashes","Full lightning effects"])
        flash.selectItem(at:current.reduceFlashes.map {$0 ? 1 : 2} ?? 0)
        let note=NSTextField(labelWithString:experimentalLightning ?
            "Reduced mode softens flashes and suppresses visible channels." :
            "Flash level applies when experimental storm lightning is enabled.")
        let stack=NSStackView(views:[NSTextField(labelWithString:"Turn response"),response,toggle,
                                    NSTextField(labelWithString:"Lightning flashes"),flash,note])
        stack.orientation = .vertical;stack.alignment = .leading;stack.spacing=8;stack.frame.size=stack.fittingSize
        box.accessoryView=stack
        guard box.runModal() == .alertFirstButtonReturn,modes.indices.contains(response.indexOfSelectedItem) else {return nil}
        let reduce:Bool?=flash.indexOfSelectedItem==0 ? nil : flash.indexOfSelectedItem==1
        return FlightHandling(turnResponse:modes[response.indexOfSelectedItem],autoLevel:toggle.state == .on,reduceFlashes:reduce)
    }
}
#endif
