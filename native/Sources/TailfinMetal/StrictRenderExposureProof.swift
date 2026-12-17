import Foundation
import TailfinCore

/// Internal proof attachment for an existing strict HDR draw. Object
/// identities are ephemeral; no receipt files or user data are published.
struct StrictRenderExposureProof {
    typealias Witness=StrictRenderCameraExposure
    struct Textures:Equatable,Sendable {
        let base,weather,detail,rank:ObjectIdentifier
        var distinct:Bool {Set([base,weather,detail,rank]).count==4}
    }
    struct Graph:Equatable,Sendable {
        let encoder,command,drawable:ObjectIdentifier
        let serial:UInt64
        let textures:Textures
        let camera:Witness.Camera
        let settings:Witness.Settings
        let solarAzimuth:Double
        let effects:Bool
        let wind,hero:SIMD2<Double>
        let elapsed:Double
        var columnTop:Double?=nil

        var admitted:Bool {
            serial>0 && textures.distinct && (columnTop.map {settings.admitsGoldenColumn($0)} ?? settings.admitted) &&
                solarAzimuth.isFinite &&
                elapsed.isFinite && elapsed>=0 && wind.x.isFinite && wind.y.isFinite &&
                hero.x.isFinite && hero.y.isFinite
        }
    }
    struct Candidate:Sendable {
        fileprivate let graph:Graph
        fileprivate let witness:Witness.Candidate
        var cameraAmount:Double {witness.amount}
    }

    private var witness=Witness()
    private(set) var last:Graph?

    func stage(strict:Bool,graph:Graph,command:ObjectIdentifier,drawable:ObjectIdentifier,textures:Textures,
               frame:Witness.Frame,previous:Graph?,density:Witness.Density)->Candidate? {
        guard strict,graph.admitted,graph.command==command,graph.drawable==drawable,graph.textures==textures,
              graph != last,graph.camera==frame.camera,
              graph.settings==frame.settings,graph.elapsed==frame.elapsed,graph.columnTop==frame.columnTop,
              graph.wind==frame.after.sample.wind,graph.hero==frame.after.sample.hero,
              previous==last else {return nil}
        if let last {
            guard last.serial<UInt64.max,graph.serial==last.serial+1,graph.encoder==last.encoder,
                  graph.textures==last.textures else {return nil}
        }
        if case .weather(let settings) = frame.prelude {
            // This is the renderer's preceding completed command/camera;
            // a planned pose or an admitted next pose does not stand in.
            guard previous != nil, settings==graph.settings else {return nil}
        }
        guard let next=witness.stage(frame,density:density) else {return nil}
        return .init(graph:graph,witness:next)
    }

    @discardableResult mutating func complete(_ candidate:Candidate,command:ObjectIdentifier,
        drawable:ObjectIdentifier,textures:Textures,phase:Witness.Phase?,observed:Graph?,gpuCompleted:Bool)->Bool {
        let graph=candidate.graph
        guard observed==graph,graph.command==command,graph.drawable==drawable,graph.textures==textures,
              witness.complete(candidate.witness,phase:phase,camera:graph.camera,gpuCompleted:gpuCompleted)
        else {return false}
        last=graph
        return true
    }
}
