/// Opt-in policy shared by the flight window and portable replay. Encoding
/// failure never submits the partly written HDR command. GPU failure keeps
/// subsequent frames on the known renderer until the application is reopened.
public struct LiveHDRPolicy:Sendable {
    public enum Choice:Sendable,Equatable {case legacy,hold,experimental(UInt64)}
    public enum Stage:String,Sendable {
        case scene,bake,depth,raw,resolve,composite,lightning,windshield,bloom,display
    }
    public static func stages(cloudy:Bool,lightning:Bool=false,waterReflection:Bool=false,cloudSurfaceShadow:Bool=false,windshield:Bool=false,bloom:Bool=false)->[Stage] {
        var result:[Stage]
        if cloudy {result=(waterReflection || cloudSurfaceShadow ? [.bake,.scene] : [.scene,.bake])+[.depth,.raw,.resolve,.composite]}
        else {result=(lightning || windshield) ? [.scene,.depth] : [.scene]}
        if lightning {result.append(.lightning)}
        if windshield {result.append(.windshield)}
        if bloom {result.append(.bloom)}
        result.append(.display)
        return result
    }
    public struct PassCursor:Sendable {
        private let required:[Stage]
        private var next=0
        public init(cloudy:Bool,lightning:Bool=false,waterReflection:Bool=false,cloudSurfaceShadow:Bool=false,windshield:Bool=false,bloom:Bool=false) {required=LiveHDRPolicy.stages(cloudy:cloudy,lightning:lightning,waterReflection:waterReflection,cloudSurfaceShadow:cloudSurfaceShadow,windshield:windshield,bloom:bloom)}
        public var complete:Bool {next==required.count}
        @discardableResult public mutating func append(_ stage:Stage)->Bool {
            guard !complete,required[next]==stage else {return false}
            next+=1
            return true
        }
    }
    public static func wantsExperimental(_ option:String?)->Bool? {
        switch option {
        case nil,"legacy": false
        case "experimental-hdr": true
        default: nil
        }
    }
    public private(set) var enabled:Bool
    private var serial:UInt64=0
    private var pending:UInt64?
    public init(requested:Bool=false,available:Bool=false) {enabled=requested && available}
    public var inFlight:Bool {pending != nil}
    public mutating func begin()->Choice {
        guard enabled else {return .legacy}
        guard pending==nil else {return .hold}
        serial &+= 1
        pending=serial
        return .experimental(serial)
    }
    public mutating func finish(_ id:UInt64,succeeded:Bool) {
        guard pending==id else {return}
        pending=nil
        if !succeeded {enabled=false}
    }
}
