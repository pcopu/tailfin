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

public extension AirframeLiveFinish {
    struct GeneratedSlot:Encodable,Sendable,Equatable {
        public let surface:Int,name:String,mipmapped:Bool
    }

    /// The original recipe also paints Nacelle/Gold vertex factors. Only
    /// same-scheme changes can leave those and the rig completely untouched.
    static func generatedSlots(_ model:AirframeMesh,finish:AircraftFinish,artwork:Set<SponsorPaint.Service>=[])throws->[GeneratedSlot] {
        let required:Set<String>=["Skin","Wing","Fin"]
        guard finish.paintAirframe == .heavy,let old=model.sealedPaint,old.source=="522c6550e0181cd64bef41434d4a724f6037a105",
              old.aircraft=="a350-1000",Set(old.bound)==required,old.unbound.isEmpty,
              try old.forAircraft(.heavy).livery==finish.livery,
              (!finish.github.visible || artwork.contains(.github)),
              (!finish.x.visible || artwork.contains(.x)),AirlinerBodyPaint.draw(finish) != nil else {throw Issue.material}
        var found=Set<String>(),slots=[GeneratedSlot]()
        for (i,surface) in model.surfaces.enumerated() {
            guard let name=surface.materialName,required.contains(name) else {continue}
            guard let paint=surface.paint,model.paints.indices.contains(paint),surface.count>0,
                  surface.start>=0,surface.start+surface.count<=model.vertices.count,
                  !surface.decal,surface.cutoff==nil,surface.optics.prop == .none,
                  model.vertices[surface.start..<(surface.start+surface.count)].allSatisfy({
                      $0.color==SIMD4(repeating:1) && $0.uv.x.isFinite && $0.uv.y.isFinite
                  }) else {throw Issue.material}
            found.insert(name)
            slots.append(GeneratedSlot(surface:i,name:name,mipmapped:(9984...9987).contains(model.paints[paint].sampler.min)))
        }
        guard found==required,slots.count<=256 else {throw Issue.material}
        return slots
    }
}

public extension AirframeLiveFinish {
    struct CirrusGeneratedSlot:Encodable,Sendable,Equatable {
        public let surface:Int,name:String,mipmapped:Bool,flipY:Bool,width:Int,height:Int
    }

    /// Dedicated projected BLEND decals, never MASK/opaque substitutes.
    /// Even hidden marks need their transparent replacements to clear prior paint.
    static func generatedCirrusSlots(_ model:AirframeMesh,finish:AircraftFinish,
                                     artwork:Set<SponsorPaint.Service>=[])throws->[CirrusGeneratedSlot] {
        let required:Set<String>=["Mat_FuselagePaint","GitHub_livery","X_livery"]
        guard finish.paintAirframe == .light,let old=model.sealedPaint,
              old.source=="522c6550e0181cd64bef41434d4a724f6037a105",old.aircraft=="sr22t",
              old.bound.count==required.count,Set(old.bound)==required,old.unbound.isEmpty,
              try old.forAircraft(.light).livery==finish.livery,
              (!finish.github.visible || artwork.contains(.github)),(!finish.x.visible || artwork.contains(.x)),
              CirrusPaint.draw(finish) != nil else {throw Issue.material}
        var names=Set<String>(),slots=[CirrusGeneratedSlot]()
        for (i,surface) in model.surfaces.enumerated() {
            guard let name=surface.materialName,required.contains(name) else {continue}
            let decal=name != "Mat_FuselagePaint",v:SIMD4<Float>=SIMD4(1,1,1,decal ? 0.94:1)
            guard surface.decal==decal,surface.cutoff==nil,surface.optics.prop == .none,
                  let index=surface.paint,model.paints.indices.contains(index),
                  surface.count>0,surface.start>=0,surface.start+surface.count<=model.vertices.count,
                  model.vertices[surface.start..<(surface.start+surface.count)].allSatisfy({
                      $0.color==v && $0.uv.x.isFinite && $0.uv.y.isFinite
                  }) else {throw Issue.material}
            names.insert(name)
            slots.append(.init(surface:i,name:name,mipmapped:(9984...9987).contains(model.paints[index].sampler.min),
                               flipY:decal,width:decal ? 1536:4096,height:decal ? 256:4096))
        }
        guard names==required,slots.count<=256 else {throw Issue.material}
        return slots
    }
}
