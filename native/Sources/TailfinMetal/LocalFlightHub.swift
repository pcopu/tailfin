import Foundation
import TailfinCore

enum LocalFlightHub {
    struct Destination:Encodable,Sendable {
        let id,label,icao:String
        let terrain:String?
        let tourWaypoints:Int
    }
    static func inventory(_ root:URL)->[Destination] {
        FlightRegion.allCases.map { region in
            let candidate=try? LocalDestinations.select(root:root,identifier:region.rawValue)
            return Destination(id:region.rawValue,label:region.label,icao:region.icao,
                terrain:candidate.map {$0.rolling ? "rolling" : "fixed"},tourWaypoints:region.route.count)
        }
    }
}

#if os(macOS)
import AppKit

@MainActor extension LocalFlightHub {
    static func choose(_ root:URL,defaultAircraft:FlightAirframe?) -> (destination:String,aircraft:FlightAirframe)? {
        let choices=inventory(root).filter {$0.terrain != nil}
        guard !choices.isEmpty else {return nil}
        let alert=NSAlert()
        alert.messageText="Tailfin local flight deck"
        alert.informativeText="Select an aircraft and a destination from this local terrain library. Nothing is downloaded."
        let destination=NSPopUpButton(frame:.zero,pullsDown:false)
        for c in choices {
            destination.addItem(withTitle:c.label+" · "+c.icao+" · "+(c.terrain ?? ""))
        }
        let aircraft=NSPopUpButton(frame:.zero,pullsDown:false)
        aircraft.addItems(withTitles:["Cirrus SR22T G7","Airbus A350-1000"])
        aircraft.selectItem(at:defaultAircraft == .heavy ? 1 : 0)
        let panel=NSStackView(views:[NSTextField(labelWithString:"Destination"),destination,
                                    NSTextField(labelWithString:"Aircraft"),aircraft])
        panel.orientation = .vertical;panel.alignment = .leading;panel.spacing=6
        panel.frame=NSRect(x:0,y:0,width:270,height:105)
        alert.accessoryView=panel
        alert.addButton(withTitle:"Fly")
        alert.addButton(withTitle:"Cancel")
        NSApp.activate(ignoringOtherApps:true)
        guard alert.runModal() == .alertFirstButtonReturn,choices.indices.contains(destination.indexOfSelectedItem)
        else {return nil}
        return (choices[destination.indexOfSelectedItem].id,aircraft.indexOfSelectedItem==1 ? .heavy : .light)
    }
}
#endif
