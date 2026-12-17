/// Primary-pointer capture lifetime from the pinned browser flight bindings.
/// Positions are window-local, with positive Y down (browser client coordinates).
public struct FlightCameraGesture: Sendable {
    private var pointer: Int?
    private var position = SIMD2<Double>.zero

    public init() {}

    public mutating func press(id: Int, button: Int, at point: SIMD2<Double>, controlled: Bool) {
        guard controlled else { clear(); return }
        guard button == 0, pointer == nil, point.x.isFinite, point.y.isFinite else { return }
        pointer = id
        position = point
    }

    public mutating func move(id: Int, to point: SIMD2<Double>, controlled: Bool) -> SIMD2<Double>? {
        guard controlled else { clear(); return nil }
        guard pointer == id, point.x.isFinite, point.y.isFinite else { return nil }
        let delta = point - position
        position = point
        return delta
    }

    public mutating func release(id: Int) { if pointer == id { clear() } }
    public mutating func clear() { pointer = nil }

    /// Wheel zoom is independent of a held pointer. Cockpit wheel input is not consumed.
    public mutating func acceptsWheel(controlled: Bool, cockpit: Bool) -> Bool {
        guard controlled else { clear(); return false }
        return !cockpit
    }
}
