import Foundation
import TailfinCore

let times: [Double] = [-1, 0, 0.001, 0.016, 0.2, 0.21, 1, 17, 90]
let phases: [Double] = [-3, 0, 0.25, 3.14, 1000]
let climbs: [Double] = [-300, -220, -1, 0, 1, 240, 400]
let values = times.map(Atmosphere.flightTimeStep)
    + times.flatMap { t in phases.map { Atmosphere.turbulence(seconds: t, phase: $0) } }
    + climbs.map(Atmosphere.climbThrottleOffset)
    + Weather.allCases.map(\.turbulenceScale)
if CommandLine.arguments.count == 1 {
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

if CommandLine.arguments.contains("--render-inputs") {
    struct Report: Encodable {
        var styles: [String:[Double]]
        var light: [String:[Double]]
        var noise: [UInt32]
    }
    let styles=Dictionary(uniqueKeysWithValues:Weather.allCases.map { key in
        (key.rawValue,Mirror(reflecting:key.style).children.map { $0.value as! Double })
    })
    let light=Dictionary(uniqueKeysWithValues:Daylight.allCases.map { key in
        (key.rawValue,[key.anglesDegrees.x,key.anglesDegrees.y])
    })
    let params: [(Int,Int,UInt32)] = [(8,1,0),(12,3,1234),(19,7,4294967295),(32,6,42)]
    let noise=params.flatMap { CloudNoise.worley(size:$0.0,period:$0.1,seed:$0.2) }.map(\.bitPattern)
    FileHandle.standardOutput.write(try JSONEncoder().encode(Report(styles:styles,light:light,noise:noise)))
}
