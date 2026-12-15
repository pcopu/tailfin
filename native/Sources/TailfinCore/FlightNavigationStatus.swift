// Navigation identity follows the admitted native scene; pending routes never
// relabel the old flight and cannot clear a newer route's loading indicator.
public struct FlightNavigationStatus: Equatable, Sendable {
    public struct Pending: Equatable, Sendable {
        public let token: Int
        public let label: String
    }
    public private(set) var location: String?
    public private(set) var pending: Pending?
    public init(location: String? = nil) { self.location=location }
    public mutating func start(token: Int,label: String) { pending=Pending(token:token,label:label) }
    @discardableResult
    public mutating func finish(token: Int,committed: Bool) -> Bool {
        guard let attempt=pending,attempt.token==token else {return false}
        if committed {location=attempt.label}
        pending=nil
        return true
    }
    public mutating func arrive(at label: String) {pending=nil;location=label}
    public mutating func cancel() {pending=nil}
}
