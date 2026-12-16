// Draw admission for a private, already validated aircraft in the local inspector.
import Foundation

public struct HangarDrawPlan: Sendable {
    public enum Material: String, Encodable, Sendable {case opaque, cutout, decal, glass}
    public struct Draw: Encodable, Sendable {
        public let surface,start,count:Int
        public let material:Material
        public let usesLocalTexture:Bool
        public let cutoff,opacity:Float
        public let center:SIMD3<Double>
        public var blends:Bool { material == .glass || material == .decal }
    }

    public let exterior:AirframeMesh.HangarExterior
    public let normalRows:[SIMD3<Double>]
    public let opaque:[Draw]
    private let translucent:[Draw]

    public init(model:AirframeMesh,profile:FlightAirframe)throws {
        let exterior=try model.hangarExterior(profile)
        guard let inverse=exterior.sourceToStudio.inverse else {throw AirframeMesh.Issue.geometry}
        normalRows=[inverse.x,inverse.y,inverse.z]
        self.exterior=exterior
        var solid=[Draw](),alpha=[Draw]()
        for index in exterior.surfaces {
            let surface=model.surfaces[index],material:Material,opacity:Float
            if surface.decal {
                material = .decal;opacity=1
            } else if surface.optics.canopy || surface.airbusBlend {
                material = .glass
                opacity=surface.optics.canopy ? Float(AirframeOptics.canopyLook(inside:false,wetness:0).opacity) : 1
            } else if surface.cutoff != nil {
                material = .cutout;opacity=1
            } else {
                material = .opaque;opacity=1
            }
            var center=SIMD3<Double>.zero
            if material == .decal || material == .glass {
                var lo=SIMD3<Double>(repeating:.infinity),hi = -lo
                for vertex in model.vertices[surface.start..<(surface.start+surface.count)] {
                    let p=exterior.sourceToStudio.point(SIMD3<Double>(vertex.position))
                    for a in 0..<3 {lo[a]=min(lo[a],p[a]);hi[a]=max(hi[a],p[a])}
                }
                center=(lo+hi)*0.5
            }
            let draw=Draw(surface:index,start:surface.start,count:surface.count,material:material,
                usesLocalTexture:surface.paint != nil || model.airlinerMaps[index] != nil || model.cirrusInspection?.paintSurfaces.contains(index)==true,cutoff:surface.cutoff ?? -1,opacity:opacity,center:center)
            if draw.blends {alpha.append(draw)} else {solid.append(draw)}
        }
        if let draft=model.cirrusInspection {
            guard profile == .light else {throw AirframeMesh.Issue.geometry}
            var start=model.vertices.count
            for (index,decal) in draft.decals.enumerated() {
                var lo=SIMD3<Double>(repeating:.infinity),hi = -lo
                for v in decal.vertices {
                    let p=SIMD3<Double>(v.position)
                    for a in 0..<3 {lo[a]=min(lo[a],p[a]);hi[a]=max(hi[a],p[a])}
                }
                alpha.append(Draw(surface:model.surfaces.count+index,start:start,count:decal.vertices.count,material:.decal,
                    usesLocalTexture:true,cutoff:-1,opacity:1,center:(lo+hi)*0.5))
                start+=decal.vertices.count
            }
        }
        guard !solid.isEmpty else {throw AirframeMesh.Issue.geometry}
        self.opaque=solid;translucent=alpha
    }

    public static func vertices(for model:AirframeMesh)->[AirframeMesh.Vertex] {
        guard let draft=model.cirrusInspection else {return model.vertices}
        var stream=model.vertices
        for decal in draft.decals {stream.append(contentsOf:decal.vertices)}
        return stream
    }

    public func transparent(camera:HangarInspection.Camera)->[Draw] {
        let forward=camera.target-camera.position
        func depth(_ d:Draw)->Double {
            let p=d.center*forward
            return p.x+p.y+p.z
        }
        return translucent.sorted {
            let a=depth($0),b=depth($1)
            return a==b ? $0.surface<$1.surface : a>b
        }
    }

    /// This is the existing Metal airframe buffer layout, checked before upload.
    public static var acceptsAirframeBufferLayout:Bool {
        typealias V=AirframeMesh.Vertex
        return MemoryLayout<V>.stride==112 && MemoryLayout<V>.offset(of:\.position)==0
            && MemoryLayout<V>.offset(of:\.normal)==16 && MemoryLayout<V>.offset(of:\.color)==32
            && MemoryLayout<V>.offset(of:\.uv)==48 && MemoryLayout<V>.offset(of:\.localY)==56
            && MemoryLayout<V>.offset(of:\.cockpitLocal)==64 && MemoryLayout<V>.offset(of:\.cockpitNormal)==80
            && MemoryLayout<V>.offset(of:\.cockpitTangent)==96
    }
}
