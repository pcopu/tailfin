// Device-independent smoothing and airflow from Felix Yang's MIT Tailfin.
import Foundation

public struct FlightAirMotion: Encodable, Sendable {
    public private(set) var fans: [FlightAudio.Fan]
    public private(set) var glass = 0.0, cabin = 0.0, piston = 0.0, pistonRate = 1.0
    public private(set) var elapsed = 0.0

    public init() {
        let initial = FlightAudio.Fan(pan: 0, level: 0, hz: 39, tone: 0.18, jetHz: 94, jetGain: 1.56,
                                      shearHz: 705, shearGain: 1.57, inletHz: 1550, inletGain: 0.75,
                                      spoolHz: 1360, spoolGain: 1.3)
        fans = [initial, initial]
    }
    public func detunedHz(_ side: Int) -> Double {
        let modulation = side == 0 ? 0.235 : 0.305
        return fans[side].hz + 0.084 * sin(elapsed * modulation * 2 * .pi)
    }

    /// Advance the *previous* target by the elapsed audio time before replacing it.
    public mutating func advance(toward t: FlightAudio.Targets, seconds: Double) {
        guard seconds.isFinite, seconds > 0 else { return }
        elapsed += seconds
        func follow(_ old: Double, _ goal: Double, _ tau: Double) -> Double {
            goal + (old - goal) * exp(-seconds / tau)
        }
        for side in 0..<2 {
            let a = fans[side], b = t.fans[side]
            fans[side] = FlightAudio.Fan(
                pan: follow(a.pan, b.pan, 0.22), level: follow(a.level, b.level, 0.131),
                hz: follow(a.hz, b.hz, 0.59), tone: follow(a.tone, b.tone, 0.29),
                jetHz: follow(a.jetHz, b.jetHz, 0.56), jetGain: follow(a.jetGain, b.jetGain, 0.22),
                shearHz: follow(a.shearHz, b.shearHz, 0.66), shearGain: follow(a.shearGain, b.shearGain, 0.30),
                inletHz: follow(a.inletHz, b.inletHz, 0.52), inletGain: follow(a.inletGain, b.inletGain, 0.29),
                spoolHz: follow(a.spoolHz, b.spoolHz, 0.74), spoolGain: follow(a.spoolGain, b.spoolGain, 0.34))
        }
        glass = follow(glass, t.glassGain, 0.33)
        cabin = follow(cabin, t.cabinGain, 0.163)
        piston = follow(piston, t.pistonGain, 0.163)
        pistonRate = follow(pistonRate, t.pistonRate, 0.134)
    }
}

/// The 118 Hz initial oscillator (later RPM / 20) is much faster than the
/// flight update cadence. Modulate the filtered brown noise in audio time.
public struct FlightSlipstream: Sendable {
    public struct Target: Encodable, Sendable {
        let gust, hz, flow, chop, depth: Double
        public init() { gust = 0.31; hz = 109; flow = 0; chop = 118; depth = 0 }
        public init(_ t: FlightAudio.Targets, aircraft: FlightAirframe?) {
            gust = aircraft == nil ? 0 : 0.31
            hz = t.windHz; flow = t.flow; chop = t.chopHz
            depth = aircraft == .light ? t.flow * 0.48 : 0
        }
    }
    private struct Biquad: Sendable {
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
        mutating func feed(_ x: Double, b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) -> Double {
            // Use this sample's coefficients for *all* history terms as the
            // cutoff moves. Transposed-form states retain stale coefficients.
            let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = x; y2 = y1; y1 = y
            return y
        }
    }
    private var left = Biquad(), right = Biquad(), flutter = Biquad()
    private var gust = 0.31, hz = 109.0, flow = 0.0, chop = 118.0, depth = 0.0, phase = 0.0
    private let noise: FlightThunder.Noise
    private let radians: Double
    private let kGust, kHz, kChop, kDepth: Double
    private var windIndex, flutterIndex: Int
    public init?(brown: FlightThunder.Noise, sampleRate: Int = 48000) {
        guard (8000...48000).contains(sampleRate), brown.left.count == brown.right.count,
              brown.left.count >= sampleRate * 6 else { return nil }
        noise = brown
        radians = 2 * .pi / Double(sampleRate)
        func coefficient(_ time: Double) -> Double { 1 - exp(-1 / (Double(sampleRate) * time)) }
        kGust = coefficient(0.19); kHz = coefficient(0.23)
        kChop = coefficient(0.09); kDepth = coefficient(0.17)
        windIndex = Int((Double(sampleRate) * 5.13).rounded())
        flutterIndex = Int((Double(sampleRate) * 1.11).rounded())
    }

    /// The caller owns both disjoint channel buffers. No heap allocation in the loop.
    public mutating func render(_ target: Target, count: Int,
                                left outL: UnsafeMutablePointer<Float>, right outR: UnsafeMutablePointer<Float>) {
        guard count > 0 else { return }
        let cut = radians * 12, alpha = sin(cut) / (2 * pow(10, 1.0 / 20))
        let norm = 1 / (1 + alpha), lp = (1 - cos(cut)) * 0.5 * norm
        let lpA1 = -2 * cos(cut) * norm, lpA2 = (1 - alpha) * norm
        let length = noise.left.count
        for i in 0..<count {
            let source = 0.5 * (Double(noise.left[flutterIndex]) + Double(noise.right[flutterIndex]))
            let filtered = flutter.feed(source, b0: lp, b1: 2 * lp, b2: lp, a1: lpA1, a2: lpA2)
            let gain = flow + sin(phase) * depth + filtered * gust
            let w = radians * hz, a = sin(w) / (2 * 0.82), inv = 1 / (1 + a)
            let b = a * inv, a1 = -2 * cos(w) * inv, a2 = (1 - a) * inv
            let l = left.feed(Double(noise.left[windIndex]), b0: b, b1: 0, b2: -b, a1: a1, a2: a2)
            let r = right.feed(Double(noise.right[windIndex]), b0: b, b1: 0, b2: -b, a1: a1, a2: a2)
            outL[i] = Float(l * gain); outR[i] = Float(r * gain)
            windIndex += 1; flutterIndex += 1
            if windIndex == length { windIndex = 0 }
            if flutterIndex == length { flutterIndex = 0 }
            phase += chop * radians
            if phase >= 2 * .pi { phase -= 2 * .pi }
            gust += (target.gust - gust) * kGust
            flow += (target.flow - flow) * kGust
            hz += (target.hz - hz) * kHz
            chop += (target.chop - chop) * kChop
            depth += (target.depth - depth) * kDepth
        }
    }
}

/// One renderer per channel. The flight thread publishes value-only targets;
/// the audio thread never waits for that publisher and can reuse its last target.
public final class SlipstreamChannel: @unchecked Sendable {
    private let gate = NSLock()
    private var incoming = FlightSlipstream.Target()
    private var current = FlightSlipstream.Target()
    private var source: FlightSlipstream
    public init(_ source: FlightSlipstream) { self.source = source }
    public func publish(_ target: FlightSlipstream.Target) {
        gate.lock(); incoming = target; gate.unlock()
    }
    public func render(count: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        if gate.try() { current = incoming; gate.unlock() }
        source.render(current, count: count, left: left, right: right)
    }
}
