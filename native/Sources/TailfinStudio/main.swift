// Offline instrument adapter for Felix Yang's MIT Tailfin.
// The input is a local set of events. No arrangements, music or samples are bundled.
import Foundation

let rate = 24_000
let tau = Double.pi * 2

enum Instrument: String, Decodable { case nylon, piano, tine, ensemble, pulse, brush }
struct Note: Decodable {
    let instrument: Instrument
    let pitch: Int
    let beat, velocity, hold, pan: Double
    var valid: Bool {
        (32...96).contains(pitch) && (0...4).contains(beat) && (0.001...1).contains(velocity)
            && (0.1...5).contains(hold) && (-1...1).contains(pan)
    }
}
struct Bar: Decodable {
    let notes: [Note]
    let beatSeconds: Double
}
enum Program: String, Decodable {
    case morning = "first-light", coast = "salt-air", nocturne, driftwood
    var send: Double {
        switch self {
        case .morning: return 0.46
        case .coast: return 0.23
        case .nocturne: return 0.65
        case .driftwood: return 0.38
        }
    }
}
struct Score: Decodable {
    let program: Program
    let bars: [Bar]
    var valid: Bool {
        (8...96).contains(bars.count) && bars.allSatisfy {
            (0.65...1.35).contains($0.beatSeconds) && (1...32).contains($0.notes.count)
                && $0.notes.allSatisfy { $0.valid }
        }
    }
}
func hertz(_ key: Int) -> Double { 440 * pow(2, Double(key - 69) / 12) }
func frames(_ seconds: Double) -> Int { Int((seconds * Double(rate)).rounded()) }

// Seeded, fractional-period string model. Rounding at every delay write is important.
func pluck(_ midi: Int) -> [Float] {
    let hz = hertz(midi), length = Double(rate) / hz - 0.5
    let period = Int(length), f = length - Double(period)
    let pick = 0.138 + 0.019 * sin(Double(midi)), damping = 0.5 * exp(-1.64 / hz)
    var seed = UInt32((midi + 23) * 123477)
    var data = [Float](repeating: 0, count: frames(3.95)), mean = 0.0
    for i in 0...period + 2 {
        let t = Double(i) / Double(period + 2)
        seed = seed &* 1664525 &+ 1013904223
        let pressure = t < pick ? t / pick : (1 - t) / (1 - pick)
        let x = pressure - 0.5 + (Double(seed >> 9) / 4194304 - 1) * 0.109
        data[i] = Float(x)
        mean += x
    }
    for i in 0...period + 2 { data[i] = Float(Double(data[i]) - mean / Double(period + 3)) }
    var last = 0.0
    for i in period + 3 ..< data.count {
        let n = i - period
        let value = Double(data[n]) * (1 - f) + Double(data[n - 1]) * f
        data[i] = Float((last + value) * damping)
        last = value
    }
    return data
}

// Biquad filters for brush noise and the body and attack of a picked string.
struct Filter {
    let b0, b1, b2, a1, a2: Double
    var x1 = 0.0, x2 = 0.0
    enum Kind { case body, attack, brush }
    init(_ kind: Kind, hz: Double) {
        let omega = tau * hz / Double(rate), c = cos(omega), s = sin(omega)
        let q = kind == .brush ? 0.73 : kind == .body ? 1.33 : pow(10, -1.0 / 20)
        let a = s / (2 * q), gain = kind == .body ? pow(10, 2.3 / 40) : 1
        let norm = 1 / (1 + a / gain)
        a1 = -2 * c * norm
        a2 = (1 - a / gain) * norm
        switch kind {
        case .body: b0 = (1 + a * gain) * norm; b1 = a1; b2 = (1 - a * gain) * norm
        case .attack: b0 = (1 - c) * 0.5 * norm; b1 = b0 * 2; b2 = b0
        case .brush: b0 = a * norm; b1 = 0; b2 = -b0
        }
    }
    mutating func feed(_ x: Double) -> Double {
        let out = x * b0 + x1
        x1 = b1 * x + x2 - a1 * out
        x2 = b2 * x - a2 * out
        return out
    }
}

func wave(_ harmonics: [Double]) -> [Double] {
    var table = [Double](repeating: 0, count: 8192)
    for i in table.indices {
        for (k, gain) in harmonics.enumerated() {
            table[i] += gain * sin(tau * Double(i * (k + 1)) / Double(table.count))
        }
    }
    let peak = table.map { abs($0) }.max()!
    return table.map { $0 / peak }
}
let strings = wave([1, 0.35, 0.19, 0.08, 0.066, 0.041, 0.038, 0.016])
let keys = wave([1, 0.12, 0.16, 0.034, 0.036, 0.027])

struct Synth {
    private var guitar = [Int: [Float]]()
    private var seed: UInt32 = 481
    private var bus: [SIMD2<Float>]
    init(count: Int) { bus = .init(repeating: .zero, count: count) }

    mutating func play(_ n: Note, at: Double, beat: Double) {
        let theta = (1 + n.pan) * Double.pi / 4
        let pan = SIMD2<Float>(Float(cos(theta)), Float(sin(theta)))
        let hold = n.hold * beat, start = frames(at)
        let pad = n.instrument == .ensemble, bass = n.instrument == .pulse
        let brush = n.instrument == .brush, nylon = n.instrument == .nylon
        let tail = pad ? 3.59 : brush ? 0 : nylon ? 0.83 : 1.2
        let count = min(frames(hold + tail), nylon ? frames(3.95) : Int.max)
        let peak = n.velocity * (pad ? 0.365 : bass ? 0.73 : nylon ? 0.805 : brush ? 0.8 : 0.52)
        let attack = pad ? 0.91 : brush ? 0.016 : (nylon || bass) ? 0.006 : 0.009
        let fall = brush ? hold : bass ? 0.33 : min(hold, 0.74)
        let drop = log(brush ? 0.0001 / peak : bass ? 0.001 : 0.45) / (fall - attack)
        let end = pad ? hold - 0.37 : hold
        let release = pad ? 0.65 : bass ? 0.01 : nylon ? 0.107 : 0.14
        let pitch = hertz(n.pitch), bend = log(45.0 / 122) / 0.108
        var body = Filter(.body, hz: 198)
        var filter = brush ? Filter(.brush, hz: n.pitch == 60 ? 1950 : 7300)
                           : Filter(.attack, hz: 2210 + n.velocity * 3900)
        if nylon && guitar[n.pitch] == nil { guitar[n.pitch] = pluck(n.pitch) }
        let string = guitar[n.pitch] ?? []
        var phase = 0.0, phase2 = 0.0
        let speed = pitch * Double(keys.count) / Double(rate)
        for i in 0..<count {
            let t = Double(i) / Double(rate)
            var amplitude = peak
            if t < attack { amplitude *= t / attack }
            else if pad { amplitude *= 1 - 0.16 * min(1, (t - attack) / max(0.001, hold * 0.8 - attack)) }
            else if !nylon { amplitude *= exp(drop * (min(t, fall) - attack)) }
            if t > end { amplitude *= exp((end - t) / release) }
            let sample: Double
            switch n.instrument {
            case .nylon:
                sample = filter.feed(body.feed(Double(string[i])))
            case .brush:
                seed = seed &* 1664525 &+ 1013904223
                sample = filter.feed(Double(seed) / 2147483648 - 1)
            case .pulse:
                sample = sin(phase)
                phase += tau * 122 * exp(bend * min(t, 0.108)) / Double(rate)
            case .ensemble:
                let detune = exp2((5 - 6.75 * min(t / (1.37 * hold), 1)) / 1200)
                sample = strings[Int(phase) & 8191] + strings[Int(phase2) & 8191]
                phase += speed * detune
                phase2 += speed / detune
            case .piano, .tine:
                // As in the source, no authorized piano bank means electric synthesis.
                sample = keys[Int(phase) & 8191]
                phase += speed
            }
            // Spill releases over the loop boundary instead of abruptly chopping them.
            bus[(start + i) % bus.count] += pan * Float(amplitude * sample)
        }
    }

    /// Approximate hall reflections and compression, with preroll for seamless repeats.
    func pcm(send: Double) -> [Int16] {
        var pcm = [Int16](repeating: 0, count: bus.count * 2)
        func channel(_ side: Int) {
            let offset = side * frames(0.004)
            let a = frames(0.033) + offset, b = frames(0.047) + offset, c = frames(0.113) + offset
            var room = [Float](repeating: 0, count: c), level: Float = 0
            for i in -frames(4)..<bus.count {
                let dry = bus[(i + bus.count) % bus.count][side]
                let p = (i + frames(4)) % c
                let echoes = 0.35 * room[(p + c - a) % c] + 0.28 * room[(p + c - b) % c] + 0.37 * room[p]
                room[p] = dry + echoes * 0.62
                let value = dry + echoes * Float(send)
                level += (abs(value) - level) * (abs(value) > level ? 0.0026 : 0.000102)
                guard i >= 0 else { continue }
                let gain: Float = level > 0.15849 ? pow(0.15849 / level, 1 - 1 / 2.2) : 1
                pcm[i * 2 + side] = Int16((32767 * tanh(value * gain * 0.82)).rounded()).littleEndian
            }
        }
        channel(0); channel(1)
        return pcm
    }
}

func render(_ score: Score) -> Data {
    let count = frames(score.bars.reduce(0) { $0 + 4 * $1.beatSeconds })
    var synth = Synth(count: count), start = 0.055
    for bar in score.bars {
        for n in bar.notes { synth.play(n, at: start + n.beat * bar.beatSeconds, beat: bar.beatSeconds) }
        start += 4 * bar.beatSeconds
    }
    let samples = synth.pcm(send: score.program.send)
    var wav = Data()
    func text(_ s: String) { wav.append(contentsOf: s.utf8) }
    func dword(_ n: Int) { withUnsafeBytes(of: UInt32(n).littleEndian) { wav.append(contentsOf: $0) } }
    func word(_ n: Int) { withUnsafeBytes(of: UInt16(n).littleEndian) { wav.append(contentsOf: $0) } }
    text("RIFF"); dword(36 + count * 4); text("WAVEfmt "); dword(16); word(1); word(2)
    dword(rate); dword(rate * 4); word(4); word(16); text("data"); dword(count * 4)
    samples.withUnsafeBytes { wav.append(contentsOf: $0) }
    return wav
}

func run() throws {
    let args = CommandLine.arguments
    if args.count == 3, args[1] == "--inspect-pluck", let pitch = Int(args[2]), (32...96).contains(pitch) {
        let data = pluck(pitch).withUnsafeBytes { Data($0) }
        try FileHandle.standardOutput.write(contentsOf: data)
        return
    }
    guard args.count == 1 else { throw CocoaError(.fileReadInvalidFileName) }
    var input = Data()
    while let chunk = try FileHandle.standardInput.read(upToCount: 65536), !chunk.isEmpty {
        guard input.count + chunk.count <= 1_000_000 else { throw CocoaError(.fileReadTooLarge) }
        input.append(chunk)
    }
    let score = try JSONDecoder().decode(Score.self, from: input)
    guard score.valid else { throw CocoaError(.fileReadCorruptFile) }
    try FileHandle.standardOutput.write(contentsOf: render(score))
}
do { try run() }
catch {
    FileHandle.standardError.write(Data("TailfinStudio: expected 8–96 bounded bars of local events on stdin.\n".utf8))
    exit(1)
}
