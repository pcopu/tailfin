#if os(macOS)
import AppKit

@MainActor enum FlightAudioPanel {
    static func choose(effects:Double,music:Double)->(effects:Double,music:Double)? {
        let alert=NSAlert()
        alert.messageText="Audio mix"
        alert.informativeText="Effects and local radio music can be adjusted independently."
        alert.addButton(withTitle:"Apply")
        alert.addButton(withTitle:"Cancel")
        let fx=NSSlider(value:effects,minValue:0,maxValue:1,target:nil,action:nil)
        let radio=NSSlider(value:music,minValue:0,maxValue:1,target:nil,action:nil)
        fx.setAccessibilityLabel("Flight effects volume")
        radio.setAccessibilityLabel("Radio music volume")
        NSLayoutConstraint.activate([fx.widthAnchor.constraint(equalToConstant:230),radio.widthAnchor.constraint(equalToConstant:230)])
        let stack=NSStackView(views:[NSTextField(labelWithString:"Flight effects"),fx,NSTextField(labelWithString:"Radio music"),radio])
        stack.orientation = .vertical;stack.alignment = .leading;stack.spacing=8;stack.frame.size=stack.fittingSize
        alert.accessoryView=stack
        guard alert.runModal() == .alertFirstButtonReturn else {return nil}
        return (fx.doubleValue,radio.doubleValue)
    }
}
#endif
