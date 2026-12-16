// Composition and controls adapted from Felix Yang's MIT Tailfin inspection scene.
import Foundation

/// Session-local camera state. This owns no live flight, input latch, storage, or draw target.
public struct HangarInspection: Sendable {
    public enum Preset: String, CaseIterable, Sendable { case overview, profile, above, tail }
    public enum Key: String, Sendable {
        case left="ArrowLeft",right="ArrowRight",up="ArrowUp",down="ArrowDown",plus="+",equal="=",minus="-",home="Home"
    }
    public struct Bounds: Encodable, Sendable {
        public let center,size: SIMD3<Double>
        public init?(min: SIMD3<Double>, max: SIMD3<Double>) {
            let size = max - min
            let center = min + size / 2
            guard [size.x,size.y,size.z,center.x,center.y,center.z].allSatisfy(\.isFinite),
                  size.x > 0, size.y > 0, size.z > 0 else { return nil }
            self.size = size
            self.center = center
        }
    }
    public struct Viewport: Encodable, Sendable {
        public let width,height: Int
        public let aspect,ratio: Double
        public init?(width: Double, height: Double) {
            guard width.isFinite, height.isFinite, width >= 1, height >= 1 else { return nil }
            let ratio = min(2, 2250 / max(width, height))
            let w = floor(width * ratio), h = floor(height * ratio)
            guard w >= 1, h >= 1 else { return nil }
            self.width = Int(w)
            self.height = Int(h)
            self.aspect = width / height
            self.ratio = ratio
        }
    }
    public struct Camera: Encodable, Sendable {
        public let position,target: SIMD3<Double>
        public let verticalFOV,near,far,aspect: Double

        /// Multiply world-space [x,y,z,1] by these four rows. Metal depth is 0...w.
        /// The inspector can upload these to its own draw target without linking the flight camera.
        public var clipRows: [SIMD4<Double>]? {
            func cross(_ a: SIMD3<Double>,_ b: SIMD3<Double>) -> SIMD3<Double> {
                SIMD3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)
            }
            func dot(_ a: SIMD3<Double>,_ b: SIMD3<Double>) -> Double { a.x*b.x+a.y*b.y+a.z*b.z }
            func row(_ axis: SIMD3<Double>,_ add: Double=0) -> SIMD4<Double> {
                SIMD4(axis,add-dot(axis,position))
            }
            let forward = target - position
            let length = sqrt(dot(forward,forward))
            guard length.isFinite, length > 0 else { return nil }
            let f = forward / length
            let horizontal = cross(f,SIMD3(0,1,0))
            let h = sqrt(dot(horizontal,horizontal))
            guard h.isFinite, h > 0 else { return nil }
            let right = horizontal / h
            let up = cross(right,f)
            let perspective = 1 / tan(verticalFOV * .pi / 360)
            let depth = far/(far-near)
            return [row(right*(perspective/aspect)),row(up*perspective),row(f*depth,-near*depth),row(f)]
        }

        public func project(_ point: SIMD3<Double>) -> SIMD4<Double>? {
            guard let rows = clipRows else { return nil }
            func dot(_ row: SIMD4<Double>) -> Double { row.x*point.x+row.y*point.y+row.z*point.z+row.w }
            return SIMD4(dot(rows[0]),dot(rows[1]),dot(rows[2]),dot(rows[3]))
        }
    }
    public struct Lighting: Encodable, Sendable {
        public let gradient: [Double]
        public let skyColors: [UInt32]
        public let glowCenter: SIMD2<Double>
        public let glowRadius: Double
        public let glowColors: [UInt32]
        public let key,edge,rim: SIMD3<Double>
        public let keyColor,edgeColor,rimColor,hemisphereSky,hemisphereGround: UInt32
        public let keyStrength,edgeStrength,rimStrength,hemisphereStrength: Double
        public let shadowHalfExtent,shadowNear,shadowFar,shadowBias,shadowNormalBias: Double
        public let shadowSize,shadowRadius: Int
        fileprivate init(scale: Double) {
            gradient = [0,0.47,0.68,1]
            skyColors = [0x0a182a,0x35536e,0x52697b,0x111e2d]
            glowCenter = SIMD2(130,286)
            glowRadius = 680
            glowColors = [0xffe0b340,0xffce9100]
            key = SIMD3(-1,1.5,-1.1)*scale
            edge = SIMD3(0.9,0.54,1.4)
            rim = SIMD3(-0.22,0.1,1)
            keyColor = 0xffefd8; edgeColor = 0xc6e6ff; rimColor = 0xffcc8d
            hemisphereSky = 0xe1eeff; hemisphereGround = 0x8fa1c1
            keyStrength = 2.5; edgeStrength = 3.3; rimStrength = 1.5; hemisphereStrength = 1.38
            shadowHalfExtent = scale*0.72; shadowNear = 0.1; shadowFar = scale*4
            shadowBias = -0.00025; shadowNormalBias = scale*0.0004
            shadowSize = 1536; shadowRadius = 3
        }
    }

    public private(set) var preset: Preset = .overview
    /// Dragging deselects the highlighted button, but does not change its composition target.
    public private(set) var selectedPreset: Preset? = .overview
    public private(set) var yaw,pitch,zoom: Double

    public init(still: Bool = false) {
        yaw = still ? 0.37 : 0.63
        pitch = still ? 0.215 : 0.29
        zoom = still ? 0.93 : 1
    }
    public mutating func pose(_ view: Preset) {
        preset = view
        selectedPreset = view
        zoom = 1
        switch view {
        case .overview: yaw = 0.63; pitch = 0.29
        case .profile: yaw = 0; pitch = 0.156
        case .above: yaw = -.pi/2; pitch = 1.56
        case .tail: yaw = -0.23; pitch = 0.13
        }
    }
    /// Use incremental right/down point deltas, like the original browser canvas.
    public mutating func orbit(dx: Double, dy: Double) {
        guard dx.isFinite, dy.isFinite, (yaw+dx*0.009).isFinite else { return }
        yaw += dx*0.009
        pitch = min(1.56,max(-1.56,pitch+dy*0.007))
        selectedPreset = nil
    }
    public mutating func magnify(_ factor: Double) {
        guard factor.isFinite, factor > 0 else { return }
        zoom = min(3.75, max(0.62, zoom*factor))
    }
    public mutating func buttonZoom(inward: Bool) { magnify(inward ? 1.25 : 1/1.25) }
    @discardableResult public mutating func wheel(deltaY: Double, control: Bool, command: Bool) -> Bool {
        guard !control, !command, deltaY.isFinite else { return false }
        magnify(exp(max(-0.28,min(0.28,-deltaY*0.002))))
        return true
    }
    @discardableResult public mutating func key(_ name: String, command: Bool, control: Bool, option: Bool) -> Bool {
        guard !command, !control, !option, let key = Key(rawValue:name) else { return false }
        switch key {
        case .left: orbit(dx:-18,dy:0)
        case .right: orbit(dx:18,dy:0)
        case .up: orbit(dx:0,dy:18)
        case .down: orbit(dx:0,dy:-18)
        case .plus,.equal: magnify(1.2)
        case .minus: magnify(1/1.2)
        case .home: pose(.overview)
        }
        return true
    }
    public static func lighting(bounds: Bounds, span: Double) -> Lighting? {
        guard span.isFinite,span > 0 else { return nil }
        return Lighting(scale:max(bounds.size.z,span))
    }
    public func camera(bounds: Bounds, span: Double, viewport: Viewport) -> Camera? {
        guard span.isFinite, span > 0,viewport.aspect.isFinite else { return nil }
        let length = bounds.size.z, scale = max(length,span)
        let extent,vertical: Double
        switch preset {
        case .tail: extent = length*0.4; vertical = bounds.size.y*1.25
        case .profile: extent = length; vertical = scale*0.48
        case .overview: extent = max(length,0.8*span); vertical = scale*0.48
        case .above: extent = scale; vertical = length*1.18
        }
        let distance = max(extent/viewport.aspect,vertical)*3.04/zoom
        guard distance.isFinite else { return nil }
        let target = bounds.center + (preset == .tail ? SIMD3(0,bounds.size.y*0.14,length*0.386) : .zero)
        let direction = SIMD3(-cos(yaw)*cos(pitch),sin(pitch),-sin(yaw)*cos(pitch))
        return Camera(position:target+direction*distance,target:target,verticalFOV:22,near:scale*0.005,far:scale*14,aspect:viewport.aspect)
    }
}

extension AirframeMesh {
    public struct HangarExterior: Sendable {
        /// Surface indices into the admitted model; the flight buffer is not mutated.
        public let surfaces: [Int]
        public let bounds: HangarInspection.Bounds
        public let sourceToStudio: AirframeAffine
        public let opaquePropBlades: [Int]
    }
    /// Only an admitted actual local model may be shown, never the developer silhouette.
    public func hangarExterior(_ profile: FlightAirframe) throws -> HangarExterior {
        guard admitsSwitch(to:profile,optics:true) else { throw Issue.geometry }
        let frame: AirframeAffine
        let exterior: [Int]
        if profile == .heavy {
            guard let root = nodeOrder.first(where:{ nodeNames[$0] == "Airframe" }),
                  let inverse = restWorld[root]?.inverse, restNodes[root].basis == nil else { throw Issue.geometry }
            let scale = restNodes[root].scale
            // The original clones only Airframe and resets its position and quaternion, not its scale.
            let normalized = AirframeAffine(x:SIMD3(scale.x,0,0),y:SIMD3(0,scale.y,0),z:SIMD3(0,0,scale.z),origin:.zero)
            frame = inverse.followed(by:normalized)
            exterior = surfaces.indices.filter { surfaces[$0].airbusGroup == 1 }
        } else {
            // The Cirrus clone is the unchanged glTF scene wrapper. Its blurred prop geometry
            // is invisible, but Three's precise Box3 still includes hidden children in its fit.
            exterior = Array(surfaces.indices)
            frame = .identity
        }
        var lo = SIMD3<Double>(repeating:.infinity), hi = SIMD3<Double>(repeating:-.infinity)
        for index in exterior {
            let surface = surfaces[index]
            for vertex in vertices[surface.start..<(surface.start+surface.count)] {
                let p = frame.point(SIMD3<Double>(vertex.position))
                for axis in 0..<3 { lo[axis] = min(lo[axis],p[axis]); hi[axis] = max(hi[axis],p[axis]) }
            }
        }
        let drawn = exterior.filter { profile != .light || surfaces[$0].materialName != "Mat_PropBlur" }
        guard !drawn.isEmpty, let bounds = HangarInspection.Bounds(min:lo,max:hi) else { throw Issue.geometry }
        let blades = profile == .light ? drawn.filter { surfaces[$0].materialName == "Mat_PropBlade" } : []
        return HangarExterior(surfaces:drawn,bounds:bounds,sourceToStudio:frame,opaquePropBlades:blades)
    }
}
