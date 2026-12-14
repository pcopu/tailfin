// The one-shot capture threshold and original modifier logic from MIT Tailfin.
public struct LightningShutter:Sendable {
    public enum State:Equatable,Sendable {case waiting,cancelled,unavailable}
    public enum Exposure:Equatable,Sendable {case none,capture,busy}
    public private(set) var armed=false
    public init(){}
    public mutating func toggle(available:Bool)->State {
        guard available else {armed=false;return .unavailable}
        armed.toggle()
        return armed ? .waiting : .cancelled
    }
    public mutating func cancel(){armed=false}
    public mutating func present(intensity:Double,available:Bool,paused:Bool,cleanCapture:Bool,
                                 presented:Bool,busy:Bool)->Exposure {
        guard available,!cleanCapture else {cancel();return .none}
        guard armed,!paused,presented,intensity.isFinite,intensity>=0.36 else {return .none}
        armed=false
        return busy ? .busy : .capture
    }
}
