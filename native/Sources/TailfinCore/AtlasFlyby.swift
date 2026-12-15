// Offline input routing from Felix Yang's MIT Tailfin global-geocoder/flyby-link.
import Foundation

public enum AtlasFlyby {
    public struct Preview:Encodable,Sendable {
        public let label:String
        public let frame:FlightPlaceCode.Frame
        public let kind:String
        public let place:LocalAtlas.Destination?
        // The launch can be kilometres behind the destination. Show the
        // selected fix, while retaining the offset frame for flight admission.
        public var coordinates:String? {
            AtlasCoordinate.display(latitude:place?.lat ?? frame.lat,longitude:place?.lon ?? frame.lon)
        }
        public var destinationID:String? {kind=="landmark" ? place?.id:nil}
        public var heading:String {
            let bearing=(place?.headingDeg ?? frame.headingDeg).truncatingRemainder(dividingBy:360)
            let value=(Int(bearing.rounded())+360) % 360
            return String(format:"%03d°",value)
        }
        public var cameraKey:String {
            switch FlightCameraMode(rawValue:frame.shotId) {
            case .chase: "camera.chase"
            case .cockpit: "camera.cockpit"
            case .wing: frame.airframe == .heavy ? "camera.window":"camera.wing"
            case .airToAir: "camera.airToAir"
            case .valley: "camera.valley"
            case .survey: "camera.survey"
            case .formation: "camera.formation"
            case nil: "flight.camera"
            }
        }
        enum CodingKeys:String,CodingKey {case label,frame,kind}
    }

    /// Detection includes intentionally malformed shared links, which should
    /// be rejected as links instead of silently becoming a place-name search.
    public static func sharedInput(_ raw:String)->Bool {
        guard raw.utf16.count<=2048 else {return false}
        let text=raw.trimmingCharacters(in:.whitespacesAndNewlines)
        if text.hasPrefix("?") {
            return URLComponents(string:"https://tailfin.invalid/"+text)?.queryItems?.contains {$0.name=="flight"} ?? false
        }
        return text.range(of:#"^(?:tf[0-9]*:|https?://|#flight=|#tailfin(?:\s|$))"#,
                          options:[.regularExpression,.caseInsensitive]) != nil
    }

    /// Pasted URL strings are inspected as data, never opened. An invalid
    /// framed share never degrades into an unrelated coordinate flight.
    public static func preview(_ raw:String,atlas:LocalAtlas,profile:FlightAirframe,allowAircraftChange:Bool)throws->Preview {
        guard raw.utf16.count<=2048 else {throw LocalAtlas.Issue.invalid}
        if let view=FlightPlaceCode.decodeFrame(raw) {
            guard allowAircraftChange || view.airframe==profile else {throw Issue.aircraft}
            return Preview(label:"Framed Flyby",frame:view,kind:"view",place:nil)
        }
        if let key=FlightPlaceCode.landmarkID(raw),let place=atlas.destinations.first(where:{$0.id==key}) {
            return Preview(label:place.label,frame:try place.frame(profile,mode:.formation),kind:"landmark",place:place)
        }
        let point=FlightPlaceCode.decode(raw).flatMap { AtlasCoordinate.from(latitude:$0.x,longitude:$0.y) }
            ?? AtlasCoordinate.parse(raw)
        if let point,let place=point.destination() {
            return Preview(label:place.label,frame:try place.frame(profile,mode:.formation),kind:"coordinates",place:place)
        }
        throw LocalAtlas.Issue.invalid
    }
    public enum Issue:LocalizedError {
        case aircraft
        public var errorDescription:String? {"This Flyby needs a different aircraft. Open it from the launch Atlas with the matching local airframe."}
    }
}
