// Tropical-water spectral formulas ported from Felix Yang's pinned MIT Tailfin.
import Foundation

public enum OceanReef {
    public static func tropical(latitude:Double)->Double {1-OceanSurface.smooth(24,36,abs(latitude))}
    /// A covered original terrain draw must use its actual geographic chart.
    /// Missing coordinates are not an instruction to choose temperate land.
    public static func admittedLandClimate(latitude:Double?)->Double? {
        guard let latitude,(-90...90).contains(latitude) else {return nil}
        return tropical(latitude:latitude)
    }
    /// The source geographic land climate is independent of a diagnostic
    /// override for the native water surface.
    public static func opticalTropics(latitude:Double?,localWater:Bool,waterOverride:Double?)->(land:Double,water:Double) {
        let geographic=latitude.map {tropical(latitude:$0)} ?? 0
        return (geographic,waterOverride ?? (localWater ? geographic:0))
    }
    public static func wind(_ velocity:SIMD2<Double>)->Double {max(0.25,hypot(velocity.x,velocity.y)/45)}
    public static func sunScale(elevation:Double,styleScale:Double)->Double {
        OceanSurface.smooth(-0.5,3,elevation)*styleScale
    }
    public static func state(wind:Double,patch:Double,lake:Double)->Double {
        min(1.75,max(0.25,wind))*(OceanSurface.smooth(0.16,0.85,patch)*0.75+0.68)*(1+(0.48-1)*lake)
    }
    public struct Profile:Encodable,Sendable {
        public let local,regional,reef,surrounding,cloud,shallow,depthTint,contrast,bathymetry,coastal,crest:Double
    }
    public static func profile(imagery:SIMD3<Double>,reference:SIMD3<Double>,near:SIMD3<Double>,
                               survey:SIMD3<Double>,patch:Double,tropical:Double,foamNoise:Double)->Profile {
        let s=OceanSurface.smooth
        func signal(_ c:SIMD3<Double>)->Double {s(0.024,0.14,min(c.y,c.z)-c.x)}
        func shoal(_ c:SIMD3<Double>)->Double {c.y*0.71+c.z*0.29-c.x*0.36}
        let reef=signal(imagery),local=signal(near),regional=signal(reference)
        let sand=shoal(imagery),basin=shoal(survey),surrounding=s(0.054,0.26,basin)
        let cloud=s(0.36,0.79,near.x)*(1-local)*(1-reef)
        let shallow=s(0.045,0.23,sand)*max(surrounding,reef,local)
        let depthTint=(sand+(basin-sand)*cloud*0.9)*1.88+(patch-0.5)*0.11
        let contrast=min(0.23,max(-0.26,(sand-shoal(near))*1.2))
        let bathymetry=max(shallow,reef*0.9)*0.9+regional*0.1
        let coastal=s(0.014,0.083,survey.y-survey.x)*(1-s(0.07,0.2,survey.x))
        let surfBand=max(regional,local)*(1-reef)*tropical*(1-surrounding*0.75)
        let highAlbedo=s(0.36,0.71,min(imagery.x,imagery.y))
        let crest=surfBand*highAlbedo*(1-cloud)*(foamNoise*0.35+0.61)
        return Profile(local:local,regional:regional,reef:reef,surrounding:surrounding,cloud:cloud,shallow:shallow,
            depthTint:depthTint,contrast:contrast,bathymetry:bathymetry,coastal:coastal,crest:crest)
    }
}
