import Foundation
import TailfinCore

/// An isolated source exposure witness, not a display selection. Its caller
/// must supply the same exact phase and camera that the draw used. It owns
/// no aircraft cloud, icing, rain, moisture history or flight clock state.
struct StrictRenderCameraExposure {
    struct Camera: Equatable, Sendable {
        let value:NativeCloudCamera
        init?(_ v:NativeCloudCamera) {
            func dot(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Double {a.x*b.x+a.y*b.y+a.z*b.z}
            func finite(_ a:SIMD3<Double>)->Bool {a.x.isFinite && a.y.isFinite && a.z.isFinite}
            let r=v.right,u=v.up
            let cross=SIMD3(r.y*u.z-r.z*u.y,r.z*u.x-r.x*u.z,r.x*u.y-r.y*u.x)
            let vectors=[v.right,v.up,v.forward]
            guard finite(v.eye),vectors.allSatisfy({finite($0) && abs(dot($0,$0)-1)<1e-5}),
                  abs(dot(v.right,v.up))<1e-5,abs(dot(v.up,v.forward))<1e-5,
                  abs(dot(v.forward,v.right))<1e-5,abs(dot(cross,v.forward)+1)<1e-5,
                  v.lens.x.isFinite,v.lens.x>0,v.lens.y.isFinite,v.lens.y>0,v.near.isFinite,v.near>0 else {return nil}
            self.value=v
        }
        static func == (lhs:Self,rhs:Self)->Bool {
            let a=lhs.value,b=rhs.value
            return a.eye==b.eye && a.right==b.right && a.up==b.up && a.forward==b.forward && a.lens==b.lens && a.near==b.near
        }
    }
    struct Settings: Equatable, Sendable {
        let weather:Weather
        let visible,cockpit:Bool
        let coverage,sun:Double

        var admitted:Bool {
            // No original column claim for Golden's dynamic high-cover
            // turrets without the separately bound original style timeline.
            (0...1).contains(coverage) && (-90...90).contains(sun) &&
                !(weather == .goldenCumulus && coverage>0.72)
        }
        func admitsGoldenColumn(_ top:Double)->Bool {
            weather == .goldenCumulus && (0.05...0.95).contains(coverage) &&
                (-90...90).contains(sun) && (weather.style.cloudTop...weather.style.cloudTop+3000).contains(top)
        }
        var columnCue:StrictRenderCloudColumn.Cue {.init(weather:weather,coverage:coverage)}
        var wind:SIMD2<Double> {SIMD2(weather.style.windX,weather.style.windZ)}
        var enabled:Bool {visible && weather != .skyClear && coverage>0.005}
    }
    typealias Phase=StrictRenderCloudPhase.CameraPhase
    typealias Density=(NativeCloudCamera,StrictRenderCloudPhase.Sample,Settings)->Double?
    enum Prelude: Sendable {
        case none
        case geographic
        // Same still-installed chart, exactly one event between draws. A
        // caller unable to prove this ordering must not supply this cue.
        case weather(Settings)
    }
    struct Frame: Sendable {
        let ordinal:Int
        let elapsed,seconds:Double
        let camera:Camera
        let before,after:Phase
        let settings:Settings
        let prelude:Prelude
        var columnTop:Double?=nil
    }
    struct Candidate: Sendable {
        let amount,exposure:Double
        let settleSamples:Int
        fileprivate let frame:Frame
        fileprivate let previousOrdinal:Int
        fileprivate let lastWeather:Weather
    }
    private var last:Candidate?

    func stage(_ frame:Frame,density:Density)->Candidate? {
        let previous=last?.frame.ordinal ?? -1
        let settings=frame.settings,weather=settings.weather
        guard previous<Int.max,frame.ordinal==previous+1,
              frame.columnTop.map({settings.admitsGoldenColumn($0)}) ?? settings.admitted,
              frame.elapsed.isFinite,frame.seconds.isFinite,frame.seconds>=0,
              let after=frame.before.next(seconds:frame.seconds,wind:settings.wind),
              after==frame.after else {return nil}
        if let top=frame.columnTop {
            guard frame.after.knownTop(for:weather)==top,
                  frame.before.replayTops(settings.columnCue,seconds:frame.seconds,wind:settings.wind,count:1)==[top]
            else {return nil}
        } else if weather == .goldenCumulus,let top=frame.after.knownTop(for:weather),top != weather.style.cloudTop {
            return nil // The current base-style graph cannot impersonate a moving column.
        }
        var amount=last?.amount
        // Browser constructs the atmosphere with the initial selected preset.
        var latest=last?.lastWeather ?? frame.settings.weather
        let period=0.1 // original atmosphere.update clamps each requested 0.45 s settle
        func measure(_ at:Camera?,phase:StrictRenderCloudPhase.Sample,settings:Settings,seconds:Double) {
            let enabled=settings.enabled
            if latest != settings.weather {latest=settings.weather;amount=enabled && latest == .imcStorm ? 0.96:0}
            if !enabled {amount=0;return}
            let dt=min(seconds,period)
            guard dt>0 else {return}
            let raw=latest == .imcStorm ? 0.96:at.flatMap {density($0.value,phase,settings)}
            guard let old=amount,let raw,(0...1).contains(raw) else {amount=nil;return}
            amount=old+(raw-old)*(1-exp(-dt*5.8))
        }
        var count=0
        switch frame.prelude {
        case .none:
            guard let last,last.frame.after==frame.before,
                  last.frame.settings.weather==frame.settings.weather,
                  last.frame.elapsed+frame.seconds==frame.elapsed else {return nil}
            if frame.columnTop != nil {
                guard let prior=last.frame.after.knownTop(for:weather),frame.before.knownTop(for:weather)==prior
                else {return nil}
            }
        case .geographic:
            guard frame.columnTop==nil else {return nil}
            // A new local chart can reproduce phase, but does not establish
            // the previous browser camera expressed in its new chart.
            if let last {
                guard last.frame.after.revision<UInt64.max,
                      frame.before.revision==last.frame.after.revision+1,
                      frame.elapsed==frame.seconds || last.frame.elapsed+frame.seconds==frame.elapsed else {return nil}
            } else if frame.elapsed != frame.seconds {return nil}
            guard let samples=frame.before.geographicArrival(wind:frame.settings.wind) else {return nil}
            amount=0;count=samples.count
            for sample in samples {measure(nil,phase:sample,settings:frame.settings,seconds:period)}
        case .weather(let settled):
            guard let last,(frame.columnTop.map {settled.admitsGoldenColumn($0)} ?? settled.admitted),
                  settled.weather==frame.settings.weather,
                  last.frame.after.chart==frame.before.chart,last.frame.after.origin==frame.before.origin,
                  last.frame.elapsed+frame.seconds==frame.elapsed else {return nil}
            let source=last.frame.after
            guard let settle=source.weatherSettle(wind:settled.wind),settle.after==frame.before else {return nil}
            count=settle.samples.count
            if frame.columnTop != nil {
                guard let tops=source.replayTops(settled.columnCue,seconds:period,wind:settled.wind,count:count),
                      let lastTop=tops.last,frame.before.knownTop(for:weather)==lastTop else {return nil}
                for (position,top) in zip(settle.samples,tops) {
                    var sample=position
                    sample.certifiedTop=top
                    measure(last.frame.camera,phase:sample,settings:settled,seconds:period)
                }
            } else {
                for sample in settle.samples {measure(last.frame.camera,phase:sample,settings:settled,seconds:period)}
            }
        }
        var finalSample=frame.after.sample
        finalSample.certifiedTop=frame.columnTop
        measure(frame.camera,phase:finalSample,settings:frame.settings,seconds:frame.seconds)
        let env=FlightAtmosphere(weather:frame.settings.weather,cloudsVisible:frame.settings.visible,
            weatherEffects:false,cockpit:frame.settings.cockpit,rawCoverage:frame.settings.coverage,
            altitude:frame.camera.value.eye.y,sunElevation:frame.settings.sun,
            styleOverride:frame.columnTop.map {weather.style.withCloudTop($0)})
        guard let amount,let exposure=FlightDisplayTransform.originalBrowser.exposure(sunElevation:frame.settings.sun,
              cameraInCloud:amount,skyCover:env.skyCover,cockpit:frame.settings.cockpit) else {return nil}
        return .init(amount:amount,exposure:exposure,settleSamples:count,frame:frame,
                     previousOrdinal:previous,lastWeather:latest)
    }

    // Commit only alongside a completed same-drawable proof. This portable
    // type does not submit a GPU command, activate ACES or publish receipts.
    @discardableResult mutating func complete(_ candidate:Candidate,phase:Phase?,camera:Camera?,gpuCompleted:Bool)->Bool {
        guard gpuCompleted,candidate.previousOrdinal==(last?.frame.ordinal ?? -1),
              candidate.frame.after==phase,candidate.frame.camera==camera else {return false}
        if let top=candidate.frame.columnTop,phase?.knownTop(for:candidate.frame.settings.weather) != top {return false}
        last=candidate
        return true
    }
}
