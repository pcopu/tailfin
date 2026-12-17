import Foundation
import TailfinCore

/// Overcast-only source moonlight without adding a visible change to air shafts.
enum StrictWetNightCloudKey {
    static func blackAmber(_ rgb:SIMD3<Float>)->Bool {
        rgb.x.bitPattern==0 && rgb.y.bitPattern==0 && rgb.z.bitPattern==0
    }

    static func ownsCacheTextures(ids:[ObjectIdentifier],compatible:[Bool])->Bool {
        ids.count==4 && Set(ids).count==4 && compatible==[true,true,true,true]
    }

    static func freshBands(nearWrite:Bool,farWrite:Bool,completedKey:Bool,nearPlacement:Bool,farPlacement:Bool)->Bool {
        (nearWrite || (completedKey && nearPlacement)) && (farWrite || (completedKey && farPlacement))
    }

    struct Request {
        let command,drawable:ObjectIdentifier
        let camera:StrictRenderCameraExposure.Camera
        let solar,wind,hero:SIMD2<Double>
        let elapsed:Double
        let key:CloudVolumeKey

        init?(command:ObjectIdentifier,drawable:ObjectIdentifier,camera native:NativeCloudCamera,
              solar:SIMD2<Double>,phase:StrictRenderCloudPhase.CameraPhase?,chart:GeoAnchor?,
              origin:SIMD2<Double>,wind:SIMD2<Double>,hero:SIMD2<Double>,elapsed:Double) {
            guard let chart,let phase,phase.chart==chart,phase.origin==origin,
                  phase.sample.wind==wind,phase.sample.hero==hero,
                  phase.knownTop(for:.overcastRain)==Weather.overcastRain.style.cloudTop,
                  elapsed.isFinite,elapsed>=0,(-12..<(-4)).contains(solar.x),solar.y.isFinite,
                  let key=CloudVolumeKey.originalNight(elevation:solar.x),
                  let camera=StrictRenderCameraExposure.Camera(native),
                  native.near==0.08 || native.near==55 else {return nil}
            // Bounds on actual Float words, not guessed scene/altitude limits.
            // The existing 51 km cap and positive .038 ray denominator keep
            // the resulting squared cache coordinates below 2^69.
            let domain:Float=16_777_216
            let words=[native.eye.x,native.eye.y,native.eye.z,wind.x,wind.y,hero.x,hero.y].map {Float($0)}
            let lens=[Float(native.lens.x),Float(native.lens.y)]
            guard words.allSatisfy({(-domain...domain).contains($0)}),
                  lens.allSatisfy({(Float(1.0/65_536)...Float(65_536)).contains($0)}) else {return nil}
            self.command=command;self.drawable=drawable;self.camera=camera
            self.solar=solar;self.wind=wind;self.hero=hero;self.elapsed=elapsed;self.key=key
        }

        func admits(command:ObjectIdentifier,drawable:ObjectIdentifier,camera:NativeCloudCamera,
                    solar:SIMD2<Double>,wind:SIMD2<Double>,hero:SIMD2<Double>,elapsed:Double,
                    weather:Weather,overrideStyle:Bool,effects:Bool,env:FlightAtmosphere)->Bool {
            self.command==command && self.drawable==drawable &&
                self.camera==StrictRenderCameraExposure.Camera(camera) && self.solar==solar &&
                self.wind==wind && self.hero==hero && self.elapsed==elapsed &&
                weather == .overcastRain && !overrideStyle && effects && env.enabled &&
                Float(env.rain)==Float(Weather.overcastRain.style.rainIntensity) && Float(env.imc)==0 &&
                StrictWetNightCloudKey.blackAmber(SIMD3<Float>(env.palette.sun))
        }
    }
}
