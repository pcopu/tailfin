/// Builds a share only from the selected photo's validated archived state.
public enum AlbumFlybyShare {
    public static func make(_ photo: FlightAlbum.Photo, deployment: String? = nil) throws -> FlybyCaption {
        let f = photo.frame
        guard f.valid, let lat=f.lat, let lon=f.lon, (-85...85).contains(lat),
              let conditions=f.conditions, let airframe=FlightAirframe(rawValue:f.aircraft),
              let shot=FlightCameraMode(rawValue:f.shotId) else {throw FlightAlbum.Issue.badFrame}
        let framed=shot == .survey || shot == .formation
        var target:FlightPlaceCode.Frame.Orbit.Target?
        if let subject=conditions.subject, framed {
            guard f.orbit != nil,let anchor=GeoAnchor(latitude:lat,longitude:lon),
                  let offset=anchor.world(latitude:subject.latitude,longitude:subject.longitude),
                  (offset.x*offset.x+offset.y*offset.y).squareRoot()<=250_000
            else {throw FlightAlbum.Issue.badFrame}
            target = .init(x:offset.x,z:offset.y,fov:subject.fov,elevation:subject.elevation)
        }
        let view=f.orbit.map {
            FlightPlaceCode.Frame.Orbit(yaw:$0.yaw,pitch:$0.pitch,zoom:$0.zoom,target:target)
        }
        let frame=FlightPlaceCode.Frame(lat:lat,lon:lon,altM:max(4000,min(12000,f.altM)),headingDeg:f.headingDeg,
            aircraft:airframe == .light ? "sr22t" : "a350-1000",shotId:f.shotId,weather:f.weather,
            cloudCoverage:conditions.coverage,sunElevation:conditions.sunElevation,sunAzimuth:conditions.sunAzimuth,view:view)
        return try FlybyCaption.make(code:FlightPlaceCode.encodeFrame(frame),deployment:deployment)
    }
}
