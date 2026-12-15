// macOS physical virtual keys mapped to the original browser event codes.
enum FlightKeyboardMetal {
    /// AppKit dispatches chords to the responder chain. The flight may
    /// sample a bare Ctrl for throttle but must not also run Ctrl+letter.
    static func accepts(command:Bool,control:Bool,option:Bool,repeating:Bool)->Bool {
        !(command || control || option || repeating)
    }

    static let browser:[UInt16:String]=[
        0:"KeyA",1:"KeyS",2:"KeyD",3:"KeyF",4:"KeyH",5:"KeyG",8:"KeyC",12:"KeyQ",13:"KeyW",
        14:"KeyE",15:"KeyR",17:"KeyT",18:"Digit1",19:"Digit2",20:"Digit3",21:"Digit4",23:"Digit5",22:"Digit6",26:"Digit7",
        35:"KeyP",37:"KeyL",46:"KeyM",49:"Space",53:"Escape",123:"ArrowLeft",124:"ArrowRight",125:"ArrowDown",126:"ArrowUp",
    ]
}
