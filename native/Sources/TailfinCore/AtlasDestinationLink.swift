import Foundation

/// Copy the selected destination, never the live aircraft or current camera.
public enum AtlasDestinationLink {
    public static func make(landmark: String?, coordinate: SIMD2<Double>, deployment: String?) throws -> String {
        let code = landmark.flatMap(FlightPlaceCode.landmarkCode) ??
            (landmark == nil ? FlightPlaceCode.encode(coordinate) : nil)
        guard let code else { throw FlybyCaption.Issue.input }
        guard let deployment else { return code }
        var url = try FlybyCaption.base(deployment)
        url.percentEncodedQuery = "flight=" + code
        guard let result = url.url?.absoluteString else { throw FlybyCaption.Issue.input }
        return result
    }
}
