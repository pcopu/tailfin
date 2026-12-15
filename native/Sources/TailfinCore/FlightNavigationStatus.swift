// Navigation identity follows the admitted native scene; pending routes never
// relabel the old flight and cannot clear a newer route's loading indicator.
public struct FlightNavigationStatus: Equatable, Sendable {
    public struct Pending: Equatable, Sendable {
        public let token: Int
        public let label: String
        public let destinationID: String?
    }
    public private(set) var location: String?
    public private(set) var destinationID: String?
    public private(set) var pending: Pending?
    public init(location: String? = nil) { self.location=location }
    public mutating func start(token: Int,label: String,destinationID: String? = nil) {
        pending=Pending(token:token,label:label,destinationID:destinationID)
    }
    @discardableResult
    public mutating func finish(token: Int,committed: Bool) -> Bool {
        guard let attempt=pending,attempt.token==token else {return false}
        if committed {location=attempt.label;destinationID=attempt.destinationID}
        pending=nil
        return true
    }
    public mutating func arrive(at label: String,destinationID: String? = nil) {
        pending=nil;location=label;self.destinationID=destinationID
    }
    public mutating func cancel() {pending=nil}
}
