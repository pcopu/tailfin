// Optional caller-owned originals from Tailfin's pinned SR22T texture set.
// This descriptor never fetches assets, rewrites a GLB or accepts arbitrary WebP.
import Foundation

public struct CirrusFlightAtlas:Sendable {
    public enum Role:String,CaseIterable,Codable,Sendable {
        case fuselageColor="fuselage_color",fuselageNormal="fuselage_normal",fuselageArm="fuselage_arm"
        case cockpitColor="cockpit_color",cockpitNormal="cockpit_normal",cockpitArm="cockpit_arm",propBlur="prop_blur"
        public var width:Int {
            switch self {
            case .fuselageColor,.fuselageNormal:4096
            case .propBlur:1024
            default:2048
            }
        }
        public var srgb:Bool {self == .fuselageColor || self == .cockpitColor || self == .propBlur}
        public var sha256:String {
            switch self {
            case .fuselageColor:"24d8b513ae57791dad0f3634f1c38e100cd09005c9771e0ab8e3e4665a4f3a9e"
            case .fuselageNormal:"ab7ac5887c4dee231ca9b0258916c5e67b40a53b2ae27387ec28ffd6a62d05a8"
            case .fuselageArm:"e46267895ba5b11ec73eb4ffa1da9c7d6727070722363a291f4f1428a49a9dab"
            case .cockpitColor:"a47d9d6ca666b60fa71273d2db878c93913261d82e7f5730dd31b987367dc46c"
            case .cockpitNormal:"f5a5dfb393ba73262137748426e85a6c2f6ebe945c883cd0526682557e4d5e29"
            case .cockpitArm:"01edf0fef38c48bf0e680a68aaeabff17e031bfa7827466163f0b303190bffff"
            case .propBlur:"ae284f3d887ac03af0c67c6ac7e1db479a07c0f2b5ead73b9cb3c0ee9cd6d166"
            }
        }
        var index:Int {Self.allCases.firstIndex(of:self)!}
    }

    public enum Part:String,Codable,Sendable,CaseIterable {
        case fuselage,cockpit,propeller
        public var color:Role {
            switch self {case .fuselage:.fuselageColor;case .cockpit:.cockpitColor;case .propeller:.propBlur}
        }
        public var normal:Role? {
            switch self {case .fuselage:.fuselageNormal;case .cockpit:.cockpitNormal;case .propeller:nil}
        }
        public var arm:Role? {
            switch self {case .fuselage:.fuselageArm;case .cockpit:.cockpitArm;case .propeller:nil}
        }
        static func resolve(material:String?,prop:AirframeOptics.Prop,cabin:AircraftCockpitRole?)->Part? {
            if material=="Mat_FuselagePaint" {return .fuselage}
            if prop == .blur {return .propeller}
            if cabin?.canUseAtlas==true {return .cockpit}
            return nil
        }
        func maps()throws->AirframeOptics.SurfaceMaps? {
            guard let normal,let arm else {return nil}
            let outside=self == .fuselage
            return try .init(normal:normal.index,arm:arm.index,ao:arm.index,scale:outside ? 0.63:0.35,
                             strength:outside ? 0.86:0.55,roughness:1,metalness:outside ? 1:0,cirrusFuselage:outside)
        }
    }

    public struct Issue:LocalizedError {
        let name:String
        public var errorDescription:String? {"Missing, altered, or unverified original SR22T texture: "+name}
    }
    let paints:[AirframeMesh.Paint]
    public init(directory:URL)throws {
        let root=directory.standardizedFileURL
        guard root.isFileURL,root.resolvingSymlinksInPath().path==root.path,
              (try? root.resourceValues(forKeys:[.isDirectoryKey]).isDirectory)==true
        else {throw Issue(name:"local atlas folder")}
        paints=try Role.allCases.map { role in
            let name=role.rawValue+".webp"
            guard let bytes=try? HangarFinishes.read(root.appendingPathComponent(name),cap:2_000_000),
                  LocalDigest.sha256(bytes)==role.sha256 else {throw Issue(name:name)}
            return .init(bytes:bytes,mime:"image/webp",sampler:.init(mag:9729,min:9987,wrapS:33071,wrapT:33071),authored:role)
        }
    }

    public func prepare(_ stock:Data)throws->AirframeMesh {
        let model=try AirframeMesh(data:stock,optics:true,cirrusAtlas:self)
        guard model.admitsSwitch(to:.light,optics:true) else {throw AirframeMesh.Issue.geometry}
        return model
    }
}
