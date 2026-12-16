import Foundation
import TailfinCore

/// The actual buffers selected by a single invocation of the scene encoder.
/// This is a local capture diagnostic, not a signature or a provider license.
struct FlightCapture: Sendable {
    let hdr, fallback, cloudy: Bool
    let draws: Int
    let modelDigest: String?
    let paint: LocalAirlinerPaint.Evidence?
    let rig, optics: Bool
    let snapshot: SurfaceStream.Snapshot?
    let blending, cockpit, ocean, classifiedWater: Bool
    let proceduralOceanSegments:Int?
    let cloudPhase:CloudLaunchPhase?
    let outputTransfer:Output?
    let airbusExterior:Exterior?
    let raster:Raster?
    let bloomMipSizes:[[Int]]?
    let airbusSelfShadow:Shadow?
    let terrainAerial:TerrainAerial?
    let wetTerrainSun:WetTerrainSun?
    let terrainPhotoRaster:PairedPhotoRaster.Evidence?
    let eye, forward, up: SIMD3<Float>
    let fov: Double
    var motion:FramedMotion.Proof?=nil

    struct Output:Encodable,Sendable {
        let transform=FlightDisplayTransform.originalBrowser
        let exposure:Double
        let settledCameraDensity:Double
    }

    struct Exterior:Encodable,Sendable {
        let shadedDraws,clearcoatedDraws:Int
        let environmentReady:Bool
    }

    /// Only attached by the same submitted HDR scene whose drawable becomes the PNG.
    struct Raster:Encodable,Sendable {
        let drawableWidth,drawableHeight,sceneWidth,sceneHeight,depthWidth,depthHeight:Int
        let quality,metalDevice:String
    }

    struct WetTerrainSun:Encodable,Sendable {
        let transform="original-browser"
        let scope="finite-paired-wet"
        let taps=8
        let sampleGrid:Int
        let auxiliaryReflectionPath=false
    }

    struct TerrainAerial:Encodable,Sendable {
        let transform="original-browser"
        let stage="resolved-paired-surface"
        let sampleGrid:Int
    }

    struct Shadow:Encodable,Sendable {
        let scope="a350-exterior-self"
        let mapWidth,mapHeight,casterDraws,twoSidedCasterDraws:Int
    }

    struct Surface: Encodable, Sendable {
        let generation: UInt64
        let demZoom, colorZoom, grid: Int
        let spacing, originX, originZ: Double
        let heightSHA256, rgbaSHA256: String

        init(_ s: SurfaceStream.Snapshot) {
            generation = s.generation
            demZoom = s.level.dem
            colorZoom = s.level.color
            grid = s.mesh.count
            spacing = s.mesh.spacing
            originX = s.mesh.origin.x
            originZ = s.mesh.origin.y
            // Both supported architectures store Float32 little-endian.
            heightSHA256 = s.mesh.heights.withUnsafeBytes { LocalDigest.sha256(Data($0)) }
            rgbaSHA256 = LocalDigest.sha256(Data(s.rgba))
        }
    }

    /// Called off the Metal callback queue, after successful command completion.
    func receipt(for photo: FlightAlbum.Photo, png: Data) throws -> Data {
        struct Record: Encodable {
            let version = 1
            let photoID: UUID
            let sha256: String
            let width, height: Int
            let renderer: String
            let gpuCompleted = true
            let cloudField: String
            let fallback: Bool
            let airframe: String
            let loadedAirframe: Bool
            let airframeSHA256: String?
            let airframeDraws: Int
            let paint: LocalAirlinerPaint.Evidence?
            let rig, optics, pairedSurface, blending, cockpit, ocean, classifiedWater: Bool
            let proceduralOceanSegments:Int?
            let cloudPhase:CloudLaunchPhase?
            let outputTransfer:Output?
            let airbusExterior:Exterior?
            let raster:Raster?
            let bloomMipSizes:[[Int]]?
            let airbusSelfShadow:Shadow?
            let terrainAerial:TerrainAerial?
            let wetTerrainSun:WetTerrainSun?
            let terrainPhotoRaster:PairedPhotoRaster.Evidence?
            let surface: Surface?
            let eye, forward, up: SIMD3<Float>
            let fov: Double
            let frame: FlightAlbum.Frame
            let motion:FramedMotion.Proof?
        }
        let model = draws > 0 ? modelDigest : nil
        let record = Record(
            photoID: photo.id, sha256: LocalDigest.sha256(png),
            width: photo.width, height: photo.height,
            renderer: hdr ? "experimental-hdr" : "legacy",
            cloudField: cloudy ? (hdr ? "original" : "legacy") : "none",
            fallback: fallback, airframe: photo.frame.aircraft,
            loadedAirframe: model != nil, airframeSHA256: model, airframeDraws: draws,
            paint: model == nil || cockpit ? nil : paint,
            rig: model != nil && rig, optics: model != nil && optics,
            pairedSurface: snapshot != nil, blending: blending, cockpit: cockpit,
            ocean: ocean, classifiedWater: classifiedWater,proceduralOceanSegments:proceduralOceanSegments,cloudPhase:cloudPhase,outputTransfer:outputTransfer,airbusExterior:airbusExterior,raster:raster,bloomMipSizes:bloomMipSizes,airbusSelfShadow:airbusSelfShadow,terrainAerial:terrainAerial,wetTerrainSun:wetTerrainSun,terrainPhotoRaster:terrainPhotoRaster,surface: snapshot.map(Surface.init),
            eye: eye, forward: forward, up: up, fov: fov, frame: photo.frame,motion:motion)
        return try JSONEncoder().encode(record)
    }
}
