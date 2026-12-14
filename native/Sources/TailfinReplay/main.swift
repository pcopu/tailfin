import Foundation
import TailfinCore

let times: [Double] = [-1, 0, 0.001, 0.016, 0.2, 0.21, 1, 17, 90]
let phases: [Double] = [-3, 0, 0.25, 3.14, 1000]
let climbs: [Double] = [-300, -220, -1, 0, 1, 240, 400]
let values = times.map(Atmosphere.flightTimeStep)
    + times.flatMap { t in phases.map { Atmosphere.turbulence(seconds: t, phase: $0) } }
    + climbs.map(Atmosphere.climbThrottleOffset)
    + Weather.allCases.map(\.turbulenceScale)
FileHandle.standardOutput.write(try JSONEncoder().encode(values))
