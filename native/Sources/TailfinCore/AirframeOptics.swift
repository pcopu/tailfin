// Local native material controls for the original MIT Tailfin rig bindings.
import Foundation

public enum AirframeOptics {
    public enum Prop:Int,Codable,Sendable {case none,blade,blur}
    public enum Lamp:Int,Codable,Sendable {case none,tail,navigation,landing}
    public struct Binding:Sendable {
        public let prop:Prop,lamp:Lamp
        public let emission:SIMD3<Float>,baseIntensity:Float
        public let emissionMap:Int?
        public static let inert=Binding(prop:.none,lamp:.none,emission:.zero,baseIntensity:1,emissionMap:nil)
        public func opacity(_ effects:AirframeControls.Effects)->Float {
            switch prop {case .none:1;case .blade:Float(effects.bladeOpacity);case .blur:Float(effects.blurOpacity)}
        }
        public func intensity(_ effects:AirframeControls.Effects)->Float {
            let supplied=baseIntensity==0 ? nil : baseIntensity
            switch lamp {
            case .none:return baseIntensity
            case .tail:return max(0.8,supplied ?? 1.2)*Float(effects.tail)
            case .navigation:return max(1,supplied ?? 1.5)*Float(effects.nav)
            case .landing:return max(1,supplied ?? 1.8)*Float(effects.landing)
            }
        }
    }
    public static func prop(node:String?,material:String?)->Prop {
        if node=="Prop_BlurDisk" || material=="Mat_PropBlur" {return .blur}
        return ["Mat_PropBlade","Mat_PropTip"].contains(material ?? "") ? .blade : .none
    }
    public static func lamp(node:String?,material:String?)->Lamp {
        if node=="NavLight_Tail" || material=="Mat_NavWhite" {return .tail}
        if ["NavLight_Port","NavLight_Stbd"].contains(node ?? "") || ["Mat_NavRed","Mat_NavGreen"].contains(material ?? "") {return .navigation}
        if ["LandingLight_L","LandingLight_R"].contains(node ?? "") || material=="Mat_LandingBeam" {return .landing}
        return .none
    }
}
