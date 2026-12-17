import Foundation
import TailfinCore

/// Strict-session diagnostic state only. Missing or stale input never makes
/// a render or flight decision. Holds an O(1) prior proof and at most one
/// in-flight candidate, serialized by the existing HDR command policy.
struct StrictRenderExposureObserver {
    typealias Witness=StrictRenderCameraExposure
    typealias FrameProof=StrictRenderExposureProof

    struct Attempt:Sendable {
        fileprivate let revision:UInt64
        fileprivate let graph:FrameProof.Graph?
        fileprivate let candidate:FrameProof.Candidate?
    }
    private var proof=FrameProof()
    private var revision:UInt64=0
    private var nextOrdinal=0
    private var prelude:Witness.Prelude?
    var available:Bool {
        guard case .some(.none)=prelude else {return false}
        return proof.last != nil
    }

    /// Only an already-installed navigation/reset may arm independent
    /// observation again. A rejected or unobserved render cannot reseed it.
    mutating func geographic() {
        // A consecutive known reset should keep the preceding weather key,
        // even though its previous camera cannot be used for the arrival.
        revision &+= 1
        prelude = .geographic
    }

    mutating func weather(_ expected:Witness.Settings) {
        guard case .some(.none)=prelude,proof.last != nil else {invalidate();return}
        revision &+= 1
        prelude = .weather(expected)
    }

    mutating func invalidate() {
        revision &+= 1
        proof=FrameProof()
        nextOrdinal=0
        prelude=nil
    }

    func stage(graph:FrameProof.Graph?,command:ObjectIdentifier,drawable:ObjectIdentifier,
               camera:Witness.Camera?,before:Witness.Phase?,after:Witness.Phase?,
               elapsed:Double,seconds:Double,density:Witness.Density?)->Attempt {
        guard let graph,let camera,let before,let after,let prelude,let density else {
            return .init(revision:revision,graph:nil,candidate:nil)
        }
        let frame=Witness.Frame(ordinal:nextOrdinal,elapsed:elapsed,seconds:seconds,camera:camera,before:before,
                                after:after,settings:graph.settings,prelude:prelude)
        let candidate=proof.stage(strict:true,graph:graph,command:command,drawable:drawable,textures:graph.textures,
                                  frame:frame,previous:proof.last,density:density)
        return .init(revision:revision,graph:graph,candidate:candidate)
    }

    @discardableResult mutating func finish(_ attempt:Attempt,command:ObjectIdentifier,drawable:ObjectIdentifier,
                                          phase:Witness.Phase?,gpuCompleted:Bool)->Bool {
        // Late work cannot install an old witness or clear a new event.
        guard attempt.revision==revision else {return false}
        guard let graph=attempt.graph,let candidate=attempt.candidate,nextOrdinal<Int.max,
              proof.complete(candidate,command:command,drawable:drawable,textures:graph.textures,
                             phase:phase,observed:graph,gpuCompleted:gpuCompleted) else {invalidate();return false}
        nextOrdinal+=1
        // A duplicate completion of the same Attempt must be stale by
        // this point, not invalidate the good current proof.
        revision &+= 1
        prelude = .some(.none)
        return true
    }
}
