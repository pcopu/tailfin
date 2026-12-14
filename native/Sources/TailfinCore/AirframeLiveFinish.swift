import Foundation

/// Only render materials are replaced. The already-flying rig remains the
/// animation/physics owner. Reject any variant that changes its baked geometry,
/// primitive partition, control-node ownership, illumination or optic roles.
public enum AirframeLiveFinish {
    public enum Issue:LocalizedError {
        case geometry,material
        public var errorDescription:String? {
            switch self {
            case .geometry:"The prepared paint model does not match the current aircraft geometry."
            case .material:"The prepared paint model changes non-paint surface or lighting behavior."
            }
        }
    }
    public static func verify(aircraft:AirframeMesh,variant:AirframeMesh)throws {
        guard aircraft.vertices.count==variant.vertices.count,aircraft.surfaces.count==variant.surfaces.count,
              aircraft.pilotEye==variant.pilotEye else {throw Issue.geometry}
        func samePaint(_ lhs:Int?,_ rhs:Int?)->Bool {
            guard let lhs,let rhs else {return lhs==rhs}
            let a=aircraft.paints[lhs],b=variant.paints[rhs],x=a.sampler,y=b.sampler
            return a.bytes==b.bytes && a.mime==b.mime && x.mag==y.mag && x.min==y.min && x.wrapS==y.wrapS && x.wrapT==y.wrapT
        }
        // The existing bake emits only these known paint materials. The original
        // surface ownership/index is required as well as the names.
        let names:Set<String>=["Mat_FuselagePaint","GitHub_livery","X_livery","Skin","Wing","Fin"]
        for (a,b) in zip(aircraft.surfaces,variant.surfaces) {
            guard a.start==b.start,a.count==b.count,a.node==b.node,a.material==b.material,a.materialName==b.materialName,
                  a.start>=0,a.start+a.count<=aircraft.vertices.count else {throw Issue.geometry}
            let x=a.optics,y=b.optics
            guard a.cutoff==b.cutoff,a.decal==b.decal,x.prop==y.prop,x.lamp==y.lamp,
                  x.emission==y.emission,x.baseIntensity==y.baseIntensity,x.canopy==y.canopy,x.backlight==y.backlight,
                  x.pfd==y.pfd,x.mfd==y.mfd,x.airbusReadout==y.airbusReadout,x.airbusPanes==y.airbusPanes,
                  samePaint(x.emissionMap,y.emissionMap) else {throw Issue.material}
            let paintable=a.materialName.map(names.contains) ?? false
            if !paintable && !samePaint(a.paint,b.paint) {throw Issue.material}
            for i in a.start..<(a.start+a.count) {
                let av=aircraft.vertices[i],bv=variant.vertices[i]
                guard av.position==bv.position,av.normal==bv.normal,av.localY==bv.localY else {throw Issue.geometry}
                if !paintable || (a.paint != nil && b.paint != nil) {
                    guard av.uv==bv.uv else {throw Issue.geometry}
                }
                if !paintable && av.color != bv.color {throw Issue.material}
            }
        }
    }
}
