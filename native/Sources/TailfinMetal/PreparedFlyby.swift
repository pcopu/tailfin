import Foundation
import TailfinCore

struct PreparedFlyby:Sendable {
    let anchor:GeoAnchor
    let position:SIMD3<Double>
    let yaw:Double
    let weather:Weather
    let sun:SIMD2<Double>
    let coverage:Double
    let camera:FlightCameraMode
    let orbit:FlightPlaceCode.Frame.Orbit?
    let subject:SurveyCamera.Subject?

    func retainingConditions(weather:Weather,sun:SIMD2<Double>,coverage:Double)->Self {
        Self(anchor:anchor,position:position,yaw:yaw,weather:weather,sun:sun,coverage:coverage,
             camera:camera,orbit:orbit,subject:subject)
    }

    struct Report:Encodable {
        let frame:FlightPlaceCode.Frame
        let position:[Double]
        let yaw:Double
        let subjectPosition:[Double]?
        let canonicalCode:String
        let liveShareCode:String?
    }
    func report(_ f:FlightPlaceCode.Frame)->Report {
        var cameraInput=CameraInput()
        cameraInput.select(camera)
        if let orbit {cameraInput.restoreFlyby(orbit,mode:camera)}
        let target=subject.flatMap { t in
            anchor.coordinates(at:t.point).map {
                FlightAlbum.Conditions.Subject(location:$0,fov:t.fov,elevation:t.elevation)
            }
        }
        return Report(frame:f,position:[position.x,position.y,position.z],yaw:yaw,
               subjectPosition:subject.map {[$0.point.x,$0.elevation ?? 0,$0.point.y]},
               canonicalCode:FlightPlaceCode.encodeFrame(f),
               liveShareCode:FlightPlaceCode.share(location:SIMD2(f.lat,f.lon),altitude:position.y,heading:f.headingDeg,
                                                  airframe:f.airframe,weather:weather,coverage:coverage,
                                                  sun:sun,camera:cameraInput,target:target))
    }

    static func subjectPoint(_ frame:FlightPlaceCode.Frame,anchor:GeoAnchor)throws->SIMD2<Double>? {
        guard let target=frame.view?.target else {return nil}
        let local=GeoAnchor(latitude:frame.lat,longitude:frame.lon)
        guard let coordinate=local?.coordinates(at:SIMD2(target.x,target.z)),
              let world=anchor.world(latitude:coordinate.x,longitude:coordinate.y)
        else {throw TerrainStream.Issue.coverage}
        return world
    }

    static func make(_ f:FlightPlaceCode.Frame,anchor:GeoAnchor,mesh:GroundMesh)throws -> Self {
        guard let start=anchor.world(latitude:f.lat,longitude:f.lon),let ground=mesh.height(at:start),
              let weather=Weather(rawValue:f.weather),let camera=FlightCameraMode(rawValue:f.shotId)
        else {throw TerrainStream.Issue.coverage}
        var subject:SurveyCamera.Subject?
        if let target=f.view?.target {
            guard let world=try subjectPoint(f,anchor:anchor),
                  let elevation=target.elevation ?? mesh.height(at:world)
            else {throw TerrainStream.Issue.coverage}
            subject=SurveyCamera.Subject(point:world,elevation:elevation,fov:target.fov)
        }
        return Self(anchor:anchor,position:SIMD3(start.x,max(ground+65,f.altM),start.y),yaw:-f.headingDeg * .pi/180,
                    weather:weather,sun:SIMD2(f.sunElevation,f.sunAzimuth),coverage:f.cloudCoverage,
                    camera:camera,orbit:f.view,subject:subject)
    }
}
