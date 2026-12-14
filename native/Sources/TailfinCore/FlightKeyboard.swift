// Native interpretation of Felix Yang's MIT Tailfin keyboard bindings.
public enum FlightKeyboard {
    public struct Axes:Sendable {
        public let roll,throttle,rudder:Double
        public let level:Bool
    }
    public enum Discrete:Equatable,Sendable {
        case camera(FlightCameraMode),autopilot,flaps,weather,daylight,pause,hud,controls,showControls,reset,fullscreen
    }
    public static func axes(_ keys:Set<String>)->Axes {
        func has(_ values:String...)->Bool {values.contains(where:keys.contains)}
        func axis(_ pos:Bool,_ neg:Bool)->Double {(pos ? 1 : 0)-(neg ? 1 : 0)}
        return Axes(roll:axis(has("KeyD","ArrowRight"),has("KeyA","ArrowLeft")),
                    throttle:axis(has("KeyW","ArrowUp","ShiftLeft","ShiftRight"),has("KeyS","ArrowDown","ControlLeft","ControlRight")),
                    rudder:axis(has("KeyE"),has("KeyQ")),level:has("KeyL"))
    }
    public static func discrete(_ key:String)->Discrete? {
        switch key {
        case "KeyP": .autopilot
        case "KeyG": .flaps
        case "KeyM": .weather
        case "KeyT": .daylight
        case "Space": .pause
        case "KeyH": .hud
        case "KeyC": .controls
        case "Escape": .showControls
        case "KeyR": .reset
        case "KeyF": .fullscreen
        default:
            if key.utf8.count==6,key.hasPrefix("Digit"),let digit=Int(key.suffix(1)),let mode=FlightCameraMode(rawValue:digit) {
                .camera(mode)
            } else {nil}
        }
    }
    public static func nextFlaps(_ amount:Double)->Double {amount<0.25 ? 0.5 : amount<0.75 ? 1 : 0}
}
