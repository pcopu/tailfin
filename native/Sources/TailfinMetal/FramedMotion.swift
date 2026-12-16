// Bounded, private held-body Lofoten comparison. The stock flight and still paths do not use this.
import Foundation
import TailfinCore

struct FramedMotion {
    static let fps=60, count=180
    static let anchorIndices:Set<Int>=[0,59,119,179]
    static let gridDigest="7332bbb1de8b3d425d2a49bad01b115cdb0845de2149f3fc1d83972d5beb2f69"
    static let planDigest="5377ef7d962592d2a7f9d085cd959d541b643dc3e90ef50036539700483cd5f4"
    static let heightDigest="3c1bc0d3b14ba4e92328cd8d6da620382dbc9a0a9b93d3b1dea2f611de5574f3"
    static let rgbaDigest="411348b978c945674fd68d236e3bbe1f23c3c3250fdae6ca80acbb1817e028ff"
    static let decodedDigest="6239395d877011d11c5b4d6af366d0cce9bf1574ae3e8ac1a113d1c73c7fbbd9"
    static let freeFloor=6*1024*1024*1024
    static let traceReserve=1024*1024
    struct WriteBudget:Sendable {
        let remaining:Int
        static let overhead=128*1024  // Room for album metadata and filesystem blocks.
        func bytes(original:Int,thumbnail:Int)throws -> Int {
            guard (1...24_000_000).contains(original),(1...2*1024*1024).contains(thumbnail),
                  original+thumbnail+Self.overhead<=remaining else {
                throw FramedCapture.Issue("Motion readback would exceed its bounded local output.")
            }
            return original+thumbnail+Self.overhead
        }
        func check(original:Int,thumbnail:Int,at folder:URL)throws {
            let admission=try bytes(original:original,thumbnail:thumbnail)
            let free=try folder.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity ?? 0
            guard free >= FramedMotion.freeFloor+FramedMotion.traceReserve+admission else {
                throw FramedCapture.Issue("Motion readback stopped before crossing the free-space floor.")
            }
        }
    }
    enum Mode:String,Encodable,Sendable {
        case anchors,all
        func saves(_ index:Int)->Bool {self == .all || FramedMotion.anchorIndices.contains(index)}
        var byteBudget:Int {self == .all ? 2_147_483_648:48_000_000}
        var minimumFree:Int {FramedMotion.freeFloor+FramedMotion.traceReserve+byteBudget}
        var deadline:Double {self == .all ? 900:240}
    }
    struct Step:Encodable,Sendable {
        let index:Int
        var time:Double {Double(index+1)/Double(FramedMotion.fps)}
        let orbit:CameraInput.Saved
        enum CodingKeys:String,CodingKey {case index,time,orbit}
        func encode(to encoder:any Encoder)throws {
            var out=encoder.container(keyedBy:CodingKeys.self)
            try out.encode(index,forKey:.index);try out.encode(time,forKey:.time)
            try out.encode(orbit,forKey:.orbit)
        }
    }
    struct Temporal:Encodable,Sendable {
        let sample:Int
        let subpixel:[Float]
        let historyValid:Bool
        let motionFactor:Float
        let windStepMetres:[Float]
        let windOffsetMetres:[Float]
        let localInCloud:Float
        let rawSize:[Int]
        let resolveSize:[Int]
    }
    struct Proof:Encodable,Sendable {
        let takeID:String
        let index:Int
        let time:Double
        let weatherAdvances:Int
        let inputSHA256:String
        let wind,hero:SIMD2<Double>
        // Observed target sizes come from FlightCapture.Raster in the same receipt.
        let hdrScene:[Int]
        let temporal:Temporal
        let displayEncoding="sRGB"
        let fallback=false
    }
    struct Tick:Encodable,Sendable {
        let motion:Proof
        let eye,forward,up:SIMD3<Float>
        let fov:Double
        let aircraftPosition:SIMD3<Double>
        let orbit:[Double]
        let gpuCompleted=true
        var png:String?=nil
        var pngSHA256:String?=nil
        var receipt:String?=nil
        var receiptSHA256:String?=nil
    }
    struct Result:Encodable {
        let version=1
        let renderer="Metal"
        let scope="native held-body capture; projected masks and original-browser pair not included"
        let mode:Mode
        let takeID:String
        let fps=FramedMotion.fps
        let zeroDeltaWarmupSamples:[Int]
        let sourcePlanSHA256=FramedMotion.planDigest
        let completePNGSequence:Bool
        let anchorIndices=FramedMotion.anchorIndices.sorted()
        let rawModelSHA256:String
        let surface:FlightCapture.Surface
        let frames:[Tick]
    }
    let input:FramedCapture
    let mode:Mode
    let steps:[Step]
    let takeID=UUID().uuidString
    let surface:FlightCapture.Surface
    static func prepare(_ args:[String]) async throws -> Self {
        let bad=FramedCapture.Issue("Motion requires the pinned Lofoten plan, anchors or all, and the exact private matched Flyby inputs.")
        guard args.count>=2,let mode=Mode(rawValue:args[1]) else {throw bad}
        let planFile=URL(fileURLWithPath:args[0])
        let planInfo=try planFile.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard planInfo.isRegularFile==true,planInfo.isSymbolicLink != true,(1...4096).contains(planInfo.fileSize ?? 0)
        else {throw bad}
        let handler=try FileHandle(forReadingFrom:planFile)
        defer {try? handler.close()}
        let bytes=try handler.read(upToCount:4097) ?? Data()
        guard LocalDigest.sha256(bytes)==planDigest else {throw bad}
        let plan=try ShowcasePlan(bytes,fps:Double(fps))
        guard plan.total==count,plan.fps==fps else {throw bad}
        var camera=CameraInput(),prior:SIMD2<Double>?
        camera.select(.formation)
        let steps=try (0..<count).map { index in
            for e in try plan.frame(index).pointer {
                let p=SIMD2(e.x,e.y)
                switch e.kind {
                case "down":prior=p
                case "move":
                    guard let from=prior else {throw bad}
                    camera.drag(horizontal:p.x-from.x,vertical:p.y-from.y,subjectFOV:32)
                    prior=p
                case "up":prior=nil
                case "wheel":camera.scroll(p.y,subjectFOV:32)
                default:throw bad
                }
            }
            return Step(index:index,orbit:camera.saved)
        }
        let input=try await FramedCapture.prepare(["--capture-framed-once","enabled"] + Array(args.dropFirst(2)))
        let view=input.view,frame=input.frame,album=input.albumFolder, parent=album.deletingLastPathComponent()
        let surface=FlightCapture.Surface(input.pair)
        guard frame.lat==67.98178,frame.lon==12.90236,frame.altM==6000,frame.headingDeg==180,
              view.position==SIMD3(0,6000,0),view.camera == .formation,view.weather == .goldenCumulus,
              view.sun==SIMD2(14,238),view.coverage==0.51,view.orbit?.yaw==0,view.orbit?.pitch==0,view.orbit?.zoom==1,
              let s=view.subject,abs(s.point.x-7770.6)<1e-6,abs(s.point.y-5479)<1e-6,
              s.elevation.map({abs($0-5.614099382032785)<1e-6})==true,s.fov==32,
              input.ocean,input.classifiedWater,input.horizonSegments==0,input.paint==nil,
              input.drawable != nil,input.cloudPhase != nil,input.outputTransform == .originalBrowser,
              input.airbusExterior,input.sourceBloom,input.airbusSelfShadow,input.sourceTerrainAerial,
              !input.sourceOceanTerrainSun,input.photoRaster==nil,
              input.model.sourceSHA256==Self.decodedDigest,
              surface.grid==257,surface.demZoom==11,surface.colorZoom==11,
              surface.spacing==85.9375,surface.originX == -11000,surface.originZ == -11000,
              surface.heightSHA256==heightDigest,surface.rgbaSHA256==rgbaDigest,
              !FileManager.default.fileExists(atPath:album.path),parent==parent.resolvingSymlinksInPath(),
              try parent.resourceValues(forKeys:[.isDirectoryKey]).isDirectory==true
        else {throw bad}
        return Self(input:input,mode:mode,steps:steps,surface:surface)
    }
    struct Report:Encodable {
        let rendered=false
        let completePNGSequence=false
        let requestedFrames:Int
        let zeroDeltaWarmupDraws=8
        let anchors:[Step]
        let steps:[Step]
        let input:FramedCapture.Report
    }
    var report:Report {
        .init(requestedFrames:mode == .all ? Self.count:Self.anchorIndices.count,
              anchors:steps.filter{Self.anchorIndices.contains($0.index)},steps:steps,input:input.report)
    }
}
