import Foundation

public enum AircraftCockpitRole:String,Codable,Sendable {
    case hull,interior,trim,carbon,metal
    public var canUseAtlas:Bool {self == .interior || self == .trim}
    public static func resolve(material:String?,node:String?,parent:String?)->Self? {
        if material=="Mat_CockpitPanel" {return .carbon}
        if material=="Mat_CockpitMetal" {return .metal}
        guard material=="Mat_CockpitLeather" else {return nil}
        func isOwned(_ name:String)->Bool {
            node==name || parent==name || (node?.hasPrefix(name+"_") ?? false)
        }
        if isOwned("Fuselage_Body") {return .hull}
        if isOwned("Cockpit_Interior") {return .interior}
        return .trim
    }
}

/// Source-valid atlas section only. The leather/carpet/hull procedural layers
/// have not been translated and must not be inferred from a missing map.
public enum CirrusCabinSheen {
    public struct Atlas:Sendable {
        public let color:SIMD3<Double>
        public let roughness:Double
    }
    public static func mappedAtlas(u:Double,v:Double)->Atlas? {
        let b=1-v
        guard (0...1).contains(u),(0...1).contains(v) else {return nil}
        func linear(_ rgb:Int)->SIMD3<Double> {
            func c(_ x:Int)->Double {
                let t=Double(x&255)/255
                return t<0.04045 ? t*0.0773993808 : pow(t*0.9478672986+0.0521327014,2.4)
            }
            return SIMD3(c(rgb>>16),c(rgb>>8),c(rgb))
        }
        if u<0.5 && b<0.5 {return Atlas(color:linear(0xc99a74)*0.22,roughness:0.48)}
        if u>=0.5 && b>=0.43 && b<0.5 {return Atlas(color:linear(0x888d96)*0.18,roughness:0.48)}
        return nil
    }
    public static func directionalAlbedo(dotNV:Double,roughness r:Double)->Double {
        let a = -1.9362+r*1.0678+r*r*0.4573-0.8469/(r+0.1)
        let b = -0.6014+r*0.5538-r*r*0.4670-0.1255/(r+0.1)
        return min(1,max(0,exp(a*sat(dotNV)+b)))
    }
    public struct Response:Sendable {
        public let direct,indirect:SIMD3<Double>
        public let directRetained,indirectRetained:Double
    }
    /// Independent r187 Charlie/Neubelt and fitted IBL terms. Input irradiance
    /// is already cosine-normalized as read from the roughest PMREM level.
    public static func evaluate(color:SIMD3<Double>,roughness r:Double,
                                nv:Double,nl:Double,nh:Double,
                                direct:SIMD3<Double>,indirect:SIMD3<Double>,ao:Double)->Response {
        let v=sat(nv),l=sat(nl),h=sat(nh)
        let av=directionalAlbedo(dotNV:v,roughness:r),al=directionalAlbedo(dotNV:l,roughness:r)
        let peak=max(color.x,color.y,color.z)
        let inv=1/max(1e-12,r*r)
        let d=(2+inv)*pow(max(1-h*h,0.0078125),inv*0.5)/(2*Double.pi)
        let visibility=sat(1/(4*(v+l-v*l)))
        return Response(direct:direct*color*(l*d*visibility),indirect:indirect*color*(av*ao),
                        directRetained:1-peak*max(av,al),indirectRetained:1-peak*av)
    }
    private static func sat(_ x:Double)->Double {min(1,max(0,x))}
}
