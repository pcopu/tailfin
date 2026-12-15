// Preserves original Tailfin momentary steering taps across render frames.
public struct FlightKeyLatch: Sendable {
    private var down = Set<String>()
    private var pending = Set<String>()
    private static let momentary: Set<String> = [
        "KeyA", "KeyD", "ArrowLeft", "ArrowRight", "KeyQ", "KeyE", "KeyL"
    ]
    public init() {}
    public mutating func press(_ code: String, paused: Bool, repeatKey: Bool = false) {
        guard !repeatKey else { return }
        if Self.momentary.contains(code) {
            guard !paused else { return }
            pending.insert(code)
        }
        down.insert(code)
    }
    public mutating func release(_ code: String) { down.remove(code) }
    public mutating func clear() { down.removeAll(); pending.removeAll() }
    public mutating func sample(dt: Double, paused: Bool) -> Set<String> {
        if dt <= 0 && paused { clear() }
        guard dt > 0, !pending.isEmpty else { return down }
        let keys = down.union(pending)
        pending.removeAll(keepingCapacity: true)
        return keys
    }
}
