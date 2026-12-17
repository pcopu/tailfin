// Only the already committed full three-band local analytic field can
// lend its exact packed textures to a temporarily translated same-cap view.
import TailfinCore

struct PolarPackedTranslation:Sendable {
    let old,held:PolarSurface.Wide

    init(from old:PolarSurface.Wide,to next:PolarSurface.Wide,shift:SIMD2<Double>)throws {
        guard shift.x.isFinite,shift.y.isFinite,shift != .zero,
              let oldProfile=old.nearProfile,oldProfile==next.nearProfile,
              next.farCenter==old.farCenter-shift,next.midCenter==old.midCenter-shift,
              next.nearCenter==old.nearCenter-shift,
              let om=old.rings.mid,let on=old.rings.detail,
              let nm=next.rings.mid,let nn=next.rings.detail else {throw TerrainCascade.Issue.invalid}
        for (prior,held) in [(old.rings.far,next.rings.far),(om,nm),(on,nn)] {
            let snapshot=try TerrainOriginRebase.convert(prior.surface,origin:shift,scale:1)
            guard PolarBandReuse.matches(prior.surface,ring:prior),
                  PolarBandReuse.matches(snapshot,ring:held) else {throw TerrainCascade.Issue.invalid}
        }
        self.old=old;held=next
    }
}
