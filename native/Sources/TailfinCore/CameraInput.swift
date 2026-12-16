// Pointer sensitivity, clamps and camera order ported from Felix Yang's MIT Tailfin.
import Foundation

public enum FlightCameraMode: Int, CaseIterable, Sendable {
    case chase = 1, cockpit, wing, airToAir, valley, survey, formation
}

public struct CameraInput: Sendable {
    public private(set) var mode: FlightCameraMode = .chase
    public private(set) var orbitYaw = 0.0, orbitPitch = 0.0, zoom = 1.0
    public private(set) var cockpitYaw = 0.0, cockpitPitch = 0.0

    public struct Saved:Codable,Sendable,Equatable {
        public let yaw,pitch,zoom:Double
        public func valid(for mode:FlightCameraMode)->Bool {
            let framing=mode == .survey || mode == .formation
            return (-3.142...3.142).contains(yaw) && (-1.571...1.571).contains(pitch)
                && (framing ? 0.05...19 : 0.62...2.15).contains(zoom) && (mode != .cockpit || zoom==1)
        }
    }
    public var saved:Saved {
        mode == .cockpit ? Saved(yaw:cockpitYaw,pitch:cockpitPitch,zoom:1) : Saved(yaw:orbitYaw,pitch:orbitPitch,zoom:zoom)
    }
    public mutating func restore(_ saved:Saved,mode:FlightCameraMode)->Bool {
        guard saved.valid(for:mode) else {return false}
        select(mode)
        if mode == .cockpit {(cockpitYaw,cockpitPitch)=(saved.yaw,saved.pitch)}
        else {(orbitYaw,orbitPitch,zoom)=(saved.yaw,saved.pitch,saved.zoom)}
        return true
    }

    public mutating func restoreFlyby(_ view:FlightPlaceCode.Frame.Orbit,mode:FlightCameraMode) {
        select(mode)
        if mode == .cockpit {(cockpitYaw,cockpitPitch)=(view.yaw,view.pitch)}
        else {(orbitYaw,orbitPitch,zoom)=(view.yaw,view.pitch,view.zoom)}
    }

    public init() {}

    /// User camera cuts never reset an already selected shot. Forced scene
    /// restores still use select/restoreFlyby and intentionally reset motion.
    @discardableResult
    public mutating func cut(to next: FlightCameraMode, cockpitPitchDegrees: Double = 0) -> Bool {
        guard next != mode else { return false }
        select(next,cockpitPitchDegrees:cockpitPitchDegrees)
        return true
    }

    public mutating func select(_ mode: FlightCameraMode, cockpitPitchDegrees: Double = 0) {
        self.mode = mode
        orbitYaw = 0; orbitPitch = 0; zoom = 1
        if mode == .cockpit {
            cockpitYaw = 0
            cockpitPitch = Self.clamp(cockpitPitchDegrees,-34,38) * (.pi/180)
        }
    }

    /// The stage director uses an absolute, immediately applied cockpit look.
    public mutating func setCockpitLook(yawDegrees:Double,pitchDegrees:Double) {
        guard yawDegrees.isFinite,pitchDegrees.isFinite else {return}
        _=cut(to:.cockpit)
        cockpitYaw=Self.clamp(yawDegrees,-78,78)*(.pi/180)
        cockpitPitch=Self.clamp(pitchDegrees,-34,38)*(.pi/180)
    }

    public mutating func drag(horizontal dx: Double, vertical dy: Double, subjectFOV: Double = 26) {
        guard dx.isFinite, dy.isFinite, dx.magnitude <= 1_000_000, dy.magnitude <= 1_000_000 else { return }
        let rad = Double.pi/180
        switch mode {
        case .cockpit:
            cockpitYaw = Self.clamp(cockpitYaw + dx*0.0042,-78*rad,78*rad)
            cockpitPitch = Self.clamp(cockpitPitch - dy*0.0036,-34*rad,38*rad)
        case .formation:
            orbitYaw = Self.clamp(orbitYaw+dx*0.00165,-0.52,0.955)
            orbitPitch = Self.clamp(orbitPitch-dy*0.0023,-0.3,0.99)
        case .survey:
            let scale = Self.fov(subjectFOV)*zoom*0.000021
            orbitYaw = Self.clamp(orbitYaw-dx*scale,-1.85,1.85)
            orbitPitch = Self.clamp(orbitPitch+dy*scale,-1.2,1.2)
        default:
            var theta = (orbitYaw-dx*0.0055).truncatingRemainder(dividingBy:2 * .pi)
            if theta > .pi { theta -= 2 * .pi }
            if theta < -.pi { theta += 2 * .pi }
            orbitYaw = theta
            orbitPitch = Self.clamp(orbitPitch+dy*0.0042,-0.45,0.85)
        }
    }

    public mutating func scroll(_ dy: Double, subjectFOV: Double = 26) {
        guard dy.isFinite, mode != .cockpit else { return }
        let next=zoom*exp(dy*0.0011)
        if mode == .formation || mode == .survey {
            let fov=Self.fov(subjectFOV)
            zoom=Self.clamp(next,3.5/fov,57/fov)
        } else {
            zoom=Self.clamp(next,0.62,2.15)
        }
    }

    private static func fov(_ f: Double) -> Double { f.isFinite && f>0 ? f : 26 }
    private static func clamp(_ x: Double,_ a: Double,_ b: Double) -> Double { min(b,max(a,x)) }
}
