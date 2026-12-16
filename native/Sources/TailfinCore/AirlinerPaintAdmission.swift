import Foundation

/// The same admitted native exterior paint plan is used for deployed local
/// finishes and temporary A350 inspection. This never writes or generates a GLB.
public enum AirlinerPaintAdmission {
    public struct Slots: Encodable, Sendable {
        public let skin,wing,fin,accents:Int
    }

    public static func prepare(_ stock:Data,finish:AircraftFinish,
                               artwork:Set<SponsorPaint.Service>)throws->(model:AirframeMesh,slots:Slots) {
        guard finish.paintAirframe == .heavy,
              !finish.github.visible || artwork.contains(.github),
              !finish.x.visible || artwork.contains(.x),
              AirlinerBodyPaint.draw(finish) != nil,AirlinerFinPaint.draw(finish) != nil
        else {throw AirframeLiveFinish.Issue.material}
        let model=try AirframeMesh(data:stock,finish:finish,optics:true,paintAirliner:true)
        guard model.admitsSwitch(to:.heavy,optics:true) else {throw AirframeLiveFinish.Issue.material}
        var counts=[String:Int]()
        for (index,role) in model.airlinerMaps {
            let surface=model.surfaces[index]
            let vertices=model.vertices[surface.start..<(surface.start+surface.count)]
            var lo=SIMD2<Float>(repeating:.infinity),hi = -lo
            for v in vertices {
                lo=SIMD2(min(lo.x,v.uv.x),min(lo.y,v.uv.y))
                hi=SIMD2(max(hi.x,v.uv.x),max(hi.y,v.uv.y))
            }
            guard hi.x>lo.x,hi.y>lo.y else {throw AirframeLiveFinish.Issue.material}
            counts[role,default:0]+=1
        }
        guard Set(counts.keys)==["Skin","Wing","Fin"] else {throw AirframeLiveFinish.Issue.material}
        return (model,.init(skin:counts["Skin",default:0],wing:counts["Wing",default:0],
                           fin:counts["Fin",default:0],accents:model.appliedFinishAccents))
    }
}

public extension AirframeMesh {
    /// Authored non-texture paint targets; geometry and other material factors
    /// are unchanged when previewing another scheme.
    var airlinerAccentSurfaceIndices:Set<Int> {
        Set(surfaces.indices.filter { i in
            let m=surfaces[i].materialName
            return surfaces[i].airbusGroup==1 && (m=="Nacelle" || m=="Gold")
        })
    }
}
