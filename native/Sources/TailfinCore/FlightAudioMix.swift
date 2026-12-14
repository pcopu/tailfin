// Independent effects gain and radio ducking from Felix Yang's MIT Tailfin.
import Foundation

public struct FlightAudioMix:Sendable {
    public static let defaultEffects=0.68,master=0.66
    public private(set) var effects=Self.defaultEffects
    private var last:Double?
    private var gain=Self.master*Self.defaultEffects
    public init(){}
    public mutating func setEffectsVolume(_ value:Double) {
        if value.isFinite {effects=max(0,min(1,value))}
    }
    public static func target(effects:Double,playingRadio:Bool,radioVolume:Double,paused:Bool,muted:Bool)->Double {
        let duck=playingRadio ? 1-max(0,min(1,radioVolume))*0.93 : 1
        return muted ? 0 : master*max(0,min(effects,1))*duck*(paused ? 0.24 : 1)
    }
    public mutating func update(now:Double,playingRadio:Bool,radioVolume:Double,paused:Bool,muted:Bool)->Double {
        let goal=Self.target(effects:effects,playingRadio:playingRadio,radioVolume:radioVolume,paused:paused,muted:muted)
        guard now.isFinite else {return gain}
        let dt=last.map {max(0,now-$0)} ?? 0
        last=now
        let tau=goal==0 ? 0.032 : 0.128
        gain=goal+(gain-goal)*exp(-dt/tau)
        return gain
    }
}
