#if os(macOS)
import Metal
import TailfinCore

/// Each refresh uploads to an immutable generation, so queued GPU work never reads overwritten bytes.
@MainActor struct CirrusPFDMetal {
    private var schedule=CirrusAvionics(),radar=CirrusRadar(),vision=CirrusTerrainVision()
    private var pfd:MTLTexture?,mfd:MTLTexture?
    private var previousTerrain:String?, hadSatellite=false
    private var absorbingRadar=false, radarWeather:Weather?,radarLocation:String?,lastElapsed=0.0
    mutating func update(gpu:MTLDevice,dt:Double,cockpit:Bool,instruments:FlightInstruments,
                         position:SIMD2<Double>,station:CabinRadio.Station,radioPhase:CabinRadio.Phase,overlay:CirrusNavigation.Display,route:ScenicRoute?,coordinates:SIMD2<Double>?,altitude:Double,terrainRevision:String?,elapsed:Double,weather:Weather,location:String?,
                         primary:Bool,multi:Bool,density:((SIMD3<Double>)->Double)?,satellite:CirrusMFD.Satellite?,
                         elevation:(SIMD2<Double>)->Double?)->(pfd:MTLTexture?,mfd:MTLTexture?) {
        guard primary || multi else {return (nil,nil)}
        let wanted=cockpit && density != nil && weather.style.rainIntensity>0
        if wanted != absorbingRadar || radarWeather != weather || radarLocation != location || elapsed<lastElapsed || terrainRevision != previousTerrain || (satellite != nil) != hadSatellite {
            schedule.invalidateMap()
            absorbingRadar=wanted;radarWeather=weather;radarLocation=location;previousTerrain=terrainRevision;hadSatellite=(satellite != nil)
        }
        lastElapsed=elapsed
        let refresh=schedule.update(dt:dt,cockpit:cockpit,roll:instruments.rollDegrees,
            pitch:instruments.pitchDegrees,station:station.rawValue,radio:radioPhase.rawValue)
        if primary && (refresh.pfd || pfd==nil) {
            let chart=vision.update(position:position,altitude:altitude,aglFeet:instruments.heightFeet,
                heading:instruments.headingDegrees,elapsed:elapsed,revision:cockpit ? terrainRevision : nil,elevation:elevation)
            if let pixels=CirrusPFD.render(.init(instruments,ocean:false),vision:chart,display:overlay,com:CirrusComPosition.com(station:station,phase:radioPhase,elapsed:elapsed),coordinates:coordinates) {
                pfd=Self.upload(pixels,gpu:gpu) ?? pfd
            }
        }
        if multi && (refresh.mfd || mfd==nil) {
            let navigation=overlay.nav
            let radarImage=radar.step(position:position,elapsed:elapsed,weather:weather,location:location,density:wanted ? density : nil)
            if let pixels=CirrusMFD.render(instruments,map:.init(position:position,heading:instruments.headingDegrees),satellite:satellite,radar:radarImage,navigation:navigation,route:route,coordinates:coordinates,elevation:elevation) {
                mfd=Self.upload(pixels,gpu:gpu) ?? mfd
            }
        }
        return (pfd,mfd)
    }
    private static func upload(_ pixels:[UInt8],gpu:MTLDevice)->MTLTexture? {
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,
            width:CirrusPFD.width,height:CirrusPFD.height,mipmapped:false)
        d.usage = .shaderRead
        d.storageMode = .shared
        guard let updated=gpu.makeTexture(descriptor:d) else {return nil}
        pixels.withUnsafeBytes { bytes in
            updated.replace(region:MTLRegionMake2D(0,0,d.width,d.height),mipmapLevel:0,
                withBytes:bytes.baseAddress!,bytesPerRow:4*d.width)
        }
        return updated
    }
}
#endif
