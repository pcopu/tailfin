// Original Tailfin camera-local cloud filter. A staged state is a value:
// the renderer may install it only after its corresponding GPU draw completes.
import Foundation

public struct ShowcaseCameraCloud: Sendable {
    public enum Issue: LocalizedError {
        case chronology, missingEvidence
        public var errorDescription:String? {
            switch self {
            case .chronology: "The directed camera weather timeline is not consecutive."
            case .missingEvidence: "Original camera response needs an admitted previous camera for in-cloud startup settling."
            }
        }
    }
    public typealias Sample = ShowcaseCloudPhase.Sample
    public typealias Conditions = ShowcaseCloudPhase.Landmark.Conditions
    public typealias Cue = ShowcaseCloudPhase.CameraCue
    public typealias Density = (SIMD3<Double>, Sample, Conditions)->Double?

    public private(set) var completedOrdinal = -1
    public private(set) var lastEye: SIMD3<Double>?
    public private(set) var amount: Double?
    private var lastWeather = Weather.goldenCumulus

    /// The original nonmanual pre-roll isn't known without an actual
    /// startup receipt; a true geographic reset supplies known density zero.
    public init() {}

    /// Startup has no admitted previous camera eye. A clear/IMC settle
    /// is position-independent, or a later reset can erase an unknown settle.
    /// This checks evidence availability without inventing a density value.
    public static func admitsStartup(cues:[Cue],conditions:Conditions)->Bool {
        var known=false,weather=Weather.goldenCumulus
        for cue in cues {
            switch cue.kind {
            case .geographicReset: known=true
            case .settle:
                guard let settings=cue.conditions,let seconds=cue.seconds else {return false}
                if weather != settings.weather {weather=settings.weather;known=true}
                if weather == .skyClear || settings.coverage<=0.005 {known=true}
                else if weather != .imcStorm && seconds>0 {known=false}
            }
        }
        return known || weather != conditions.weather || conditions.weather == .skyClear || conditions.coverage<=0.005
    }

    public func stage(ordinal: Int, cues: [Cue], eye: SIMD3<Double>, sample: Sample,
                      conditions: Conditions, seconds: Double, cloudsVisible: Bool,
                      density: Density) throws -> Self {
        guard (0...10000).contains(ordinal), ordinal == completedOrdinal + 1, seconds.isFinite,seconds>=0,
              eye.x.isFinite,eye.y.isFinite,eye.z.isFinite else {throw Issue.chronology}
        var next=self
        for cue in cues {
            switch cue.kind {
            case .geographicReset:
                // This clears only density. The old physical camera is still
                // the source for the weather settles before its next view update.
                next.amount=0
            case .settle:
                guard let oldConditions=cue.conditions,let tick=cue.seconds else {throw Issue.chronology}
                next.step(at:next.lastEye,sample:cue.sample,conditions:oldConditions,seconds:tick,
                          cloudsVisible:cloudsVisible,density:density)
            }
        }
        next.step(at:eye,sample:sample,conditions:conditions,seconds:seconds,
                  cloudsVisible:cloudsVisible,density:density)
        guard next.amount != nil else {throw Issue.missingEvidence}
        next.lastEye=eye;next.completedOrdinal=ordinal
        return next
    }

    private mutating func step(at eye: SIMD3<Double>?, sample: Sample?, conditions: Conditions,
                               seconds: Double, cloudsVisible: Bool, density: Density) {
        let weather=conditions.weather,active=cloudsVisible && weather != .skyClear && conditions.coverage>0.005
        if lastWeather != weather {
            lastWeather=weather;amount=active && weather == .imcStorm ? 0.96:0
        }
        guard active else {amount=0;return}
        let dt=min(0.1,max(0,seconds))
        guard dt>0 else {return}
        let measurement:Double?
        if weather == .imcStorm {measurement=0.96}
        else if let eye,let sample {measurement=density(eye,sample,conditions)}
        else {measurement=nil}
        guard let old=amount,let raw=measurement,(0...1).contains(raw) else {amount=nil;return}
        amount=old+(raw-old)*(1-exp(-dt*5.8))
    }
}
