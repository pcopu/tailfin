import Foundation

// Local native material controls for the original MIT Tailfin rig bindings.
import Foundation

public enum AirframeOptics {
    public enum AirbusSpecial:Int,Codable,Sendable {
        case none,plate,backlit,lamps,glass,skylight,beacon,skin,wing
        public var doubleSided:Bool {self == .glass || self == .skylight}
        public func wetRoughness(_ wet:Double)->Float? {
            let w=min(1,max(0,wet))
            switch self {
            case .skin:return Float(0.255-0.092*w)
            case .wing:return Float(0.32-0.095*w)
            default:return nil
            }
        }
        public func glow(sun:Double,inside:Bool,base:Float,elapsed:Double=0,allowFlashes:Bool=true)->Float {
            let d=AirframeOptics.smooth(sun,-5,19)
            if self == .lamps && inside {return Float(0.4+0.75*d)}
            if self == .glass && !inside {return Float((1-d)*0.69)}
            if self == .beacon && !inside {
                return allowFlashes && elapsed.truncatingRemainder(dividingBy:1.28)<0.105 ? 7:0.02
            }
            return base
        }
        public var emission:SIMD3<Float>? {
            let rgb:SIMD3<Float>
            switch self {
            case .backlit:rgb=SIMD3(151,140,106)
            case .lamps:rgb=SIMD3(255,180,90)
            case .glass:rgb=SIMD3(255,195,124)
            default:return nil
            }
            func linear(_ x:Float)->Float {let v=x/255;return v<0.04045 ? v/12.92:pow((v+0.055)/1.055,2.4)}
            return SIMD3(linear(rgb.x),linear(rgb.y),linear(rgb.z))
        }
    }
    public static func airbusSpecial(_ name:String?,group:Int)->AirbusSpecial {
        guard group==1 || group==2 else {return .none}
        switch name {
        case "Plate":return .plate
        case "Backlit":return .backlit
        case "Lamps":return .lamps
        case "Glass":return .glass
        case "Skylight":return .skylight
        case "Beacon" where group==1:return .beacon
        case "Skin" where group==1:return .skin
        case "Wing" where group==1:return .wing
        default:return .none
        }
    }

    public static let airbusLampPositions=(cool:SIMD4<Float>(-0.47,1.13,-31.42,2.3),
                                           warm:SIMD4<Float>(-0.26,1.547,-31.148,2.6))

    public static func airbusCabin(sun:Double)->SIMD2<Float> {
        let t=min(1,max(0,(sun+5)/24))
        let d=t*t*(3-2*t)
        return SIMD2(Float(0.08+0.64*d),Float(0.61+0.28*d))
    }
    public static func airbusCoating(_ material:String?)->Int {
        switch material {
        case "Seat":1
        case "Leather":2
        case "Glare","Grip","Panel":3
        default:0
        }
    }
    public static func airbusDraw(group:Int,inside:Bool)->Bool {
        group == (inside ? 2:1)
    }

    public enum Prop:Int,Codable,Sendable {case none,blade,blur}
    public enum Lamp:Int,Codable,Sendable {case none,tail,navigation,landing}
    public struct Binding:Sendable {
        public let prop:Prop,lamp:Lamp
        public let emission:SIMD3<Float>,baseIntensity:Float
        public let emissionMap:Int?
        public let canopy,backlight,pfd,mfd,airbusReadout,airbusPanes:Bool
        public static let inert=Binding(prop:.none,lamp:.none,emission:.zero,baseIntensity:1,emissionMap:nil,canopy:false,backlight:false,pfd:false,mfd:false,airbusReadout:false,airbusPanes:false)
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
    public struct SurfaceMaps: Codable,Sendable {
        public let normal,arm,ao:Int?
        public let scale,strength,roughness,metalness:Float
        public let cirrusFuselage:Bool
        public init(normal:Int?,arm:Int?,ao:Int?,scale:Float,strength:Float,roughness:Float,metalness:Float,
                    cirrusFuselage:Bool)throws {
            guard scale.isFinite,abs(scale)<=8,(0...1).contains(strength),(0...1).contains(roughness),
                  (0...1).contains(metalness) else {throw AirframeMesh.Issue.geometry}
            self.normal=normal;self.arm=arm;self.ao=ao;self.scale=scale;self.strength=strength
            self.roughness=roughness;self.metalness=metalness;self.cirrusFuselage=cirrusFuselage
        }
        public func factors(cirrus:Bool,wet:Float)->SIMD4<Float> {
            if cirrus && cirrusFuselage {return SIMD4(0.63,0.86,1-0.25*wet,1)}
            return SIMD4(scale,strength,roughness,metalness)
        }
    }
    public struct CanopyLook:Sendable {
        public let opacity,roughness,environment:Double
        public func alpha(localY:Double,incidence:Double)->Double {
            let tint=AirframeOptics.smooth(localY,0.59,0.79)
            return AirframeOptics.mix(opacity*(1+tint*0.54),0.86,pow(1-min(1,abs(incidence)),4))
        }
    }
    private static func smooth(_ x:Double,_ a:Double,_ b:Double)->Double {
        let t=min(1,max(0,(x-a)/(b-a)))
        return t*t*(3-2*t)
    }
    private static func mix(_ a:Double,_ b:Double,_ t:Double)->Double {a*(1-t)+b*t}
    public static func canopy(node:String?,material:String?)->Bool {
        material=="Mat_CanopyGlass" || node=="Canopy_Glass"
    }
    public static func canopyLook(inside:Bool,wetness:Double)->CanopyLook {
        .init(opacity:inside ? 0.055 : 0.39+wetness*0.065,
              roughness:0.078+wetness*0.085,environment:inside ? 0.21 : 0.82)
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
