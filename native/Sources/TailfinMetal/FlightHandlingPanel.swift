#if os(macOS)
import AppKit
import TailfinCore

@MainActor enum FlightHandlingPanel {
    static func choose(_ current:FlightHandling,persistent:Bool)->FlightHandling? {
        let box=NSAlert()
        box.messageText="Flight handling"
        box.informativeText=persistent ? "Changes are saved to your local handling file." : "Changes apply only to this flight session."
        box.addButton(withTitle:"Apply")
        box.addButton(withTitle:"Cancel")
        let response=NSPopUpButton(frame:.zero,pullsDown:false)
        let modes=FlightHandling.Response.allCases
        response.addItems(withTitles:modes.map {$0.rawValue.capitalized})
        response.selectItem(at:modes.firstIndex(of:current.turnResponse) ?? 1)
        let toggle=NSButton(checkboxWithTitle:"Level wings when bank control is released",target:nil,action:nil)
        toggle.state=current.autoLevel ? .on : .off
        let stack=NSStackView(views:[NSTextField(labelWithString:"Turn response"),response,toggle])
        stack.orientation = .vertical;stack.alignment = .leading;stack.spacing=8;stack.frame.size=stack.fittingSize
        box.accessoryView=stack
        guard box.runModal() == .alertFirstButtonReturn,modes.indices.contains(response.indexOfSelectedItem) else {return nil}
        return FlightHandling(turnResponse:modes[response.indexOfSelectedItem],autoLevel:toggle.state == .on)
    }
}
#endif
