import Foundation
import TailfinCore

let times: [Double] = [-1, 0, 0.001, 0.016, 0.2, 0.21, 1, 17, 90]
let phases: [Double] = [-3, 0, 0.25, 3.14, 1000]
let climbs: [Double] = [-300, -220, -1, 0, 1, 240, 400]
let values = times.map(Atmosphere.flightTimeStep)
    + times.flatMap { t in phases.map { Atmosphere.turbulence(seconds: t, phase: $0) } }
    + climbs.map(Atmosphere.climbThrottleOffset)
    + Weather.allCases.map(\.turbulenceScale)
if !CommandLine.arguments.contains("--lateral") {
    FileHandle.standardOutput.write(try JSONEncoder().encode(values))
}

if CommandLine.arguments.contains("--lateral") {
    // Separate output stream for the lateral replay.
    var control = LateralControl()
    control.reset(trackYaw: 3.12)
    let tuning = LateralTuning(rate: 45, acceleration: 96, bank: 36, pedal: 7,
                              autopilot: 21, ramp: 0.8, gain: 3.4, lag: 0.3)
    var states = [[Double]]()
    for i in 0..<480 {
        let track = control.step(dt: i % 11 == 0 ? 0.033 : 1.0 / 60, speedMps: i < 160 ? 41 : 82,
            rollAxis: i < 100 ? 1 : (i < 200 ? -1 : 0), rudderAxis: i % 80 < 20 ? 1 : 0,
            gust: 0.013, autopilotBank: i >= 320 ? -0.15 : nil,
            tuning: tuning, responseScale: i < 240 ? 1 : 1.25,
            autoLevel: i >= 280, level: i == 240)
        states.append([track, control.trackYaw, control.yaw, control.bankRight,
                       control.rollRate, control.aileron, control.rudder])
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(states))
}
