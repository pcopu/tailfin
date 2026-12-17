import Foundation

/// The optional capture archive chooses the render path. An explicit HDR
/// request is an assertion, never permission to silently record a legacy take.
public struct ShowcaseRendering {
    public enum Issue:LocalizedError {
        case options,archive,airframe
        public var errorDescription:String? {
            switch self {
            case .options: "After the dimensions, use [ARCHIVE] [--renderer experimental-hdr] [--airframe-rig enabled] [--airframe-optics experimental] [--video-raster original-ultra]. Optics require the rig."
            case .archive: "Director and experimental HDR recordings require a covered capture archive."
            case .airframe: "The local model does not have the complete rig and material bindings requested for this aircraft."
            }
        }
    }
    public let archive:URL?
    public let rig,optics:Bool
    public let raster:ShowcaseExportPolicy.Raster
    public var hdr:Bool {archive != nil}

    public init(options:ArraySlice<String>,director:Bool)throws {
        var remaining=options
        if let first=remaining.first,!first.hasPrefix("--"),!first.isEmpty {
            archive=URL(fileURLWithPath:remaining.removeFirst(),isDirectory:true)
        } else {archive=nil}
        var requireHDR=false,rig=false,optics=false
        var raster=ShowcaseExportPolicy.Raster.nativeDefault
        while !remaining.isEmpty {
            guard remaining.count>=2 else {throw Issue.options}
            switch (remaining.removeFirst(),remaining.removeFirst()) {
            case ("--renderer","experimental-hdr") where !requireHDR: requireHDR=true
            case ("--airframe-rig","enabled") where !rig: rig=true
            case ("--airframe-optics","experimental") where !optics: optics=true
            case ("--video-raster","original-ultra") where raster == .nativeDefault: raster = .originalUltra
            default: throw Issue.options
            }
        }
        guard !optics || rig else {throw Issue.options}
        guard archive != nil || !(director || requireHDR || raster == .originalUltra) else {throw Issue.archive}
        self.rig=rig;self.optics=optics;self.raster=raster
    }

    public func validateBindings(model:AirframeMesh,profile:FlightAirframe)throws {
        if rig && !model.admitsSwitch(to:profile,optics:optics) {throw Issue.airframe}
    }

    /// Written only after the stream has passed AVFoundation verification.
    public func summary(_ policy:ShowcaseExportPolicy)->String {
        let path=hdr ? "archive/experimental-hdr" : "paired/legacy"
        let fullRaster=policy.raster == .originalUltra ? " \(policy.width)×\(policy.height) full HDR scene/depth=Ultra":""
        return "Showcase: \(policy.frames) frames at \(policy.fps) fps; renderer=\(path) rig=\(rig) optics=\(optics) output=H.264/Rec.709 SDR, silent"+fullRaster
    }
}
