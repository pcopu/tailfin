import Foundation
import TailfinCore

/// Strict offline cloud scatter only. No bolt pass, audio, terrain light,
/// shutter or other receiver is owned by this state.
struct StrictCloudStormGlow {
    typealias Phase=StrictRenderCloudPhase.CameraPhase
    typealias Camera=StrictRenderCameraExposure.Camera

    struct Scene:Equatable,Sendable {
        let weather:Weather
        let coverage:Double
        let clouds,effects,reduced:Bool

        var presetCloud:Bool {clouds && weather != .skyClear && coverage>0.005}
        var imc:Bool {presetCloud && weather == .imcStorm}
        var electrical:Bool {effects && (weather == .thunderstorm || imc)}
        // Thunderstorm retains its original logical clock when hidden, but
        // this narrow arm cannot bridge an unobserved/hidden run.
        var requiresGlow:Bool {presetCloud && electrical}
        var known:Bool {(0.05...0.95).contains(coverage)}
    }

    struct Body:Sendable {
        let position,velocity:SIMD3<Double>
        var valid:Bool {
            [position,velocity].allSatisfy {Float($0.x).isFinite && Float($0.y).isFinite && Float($0.z).isFinite}
        }
        var forward:SIMD2<Double> {
            let speed=hypot(velocity.x,velocity.z)
            return speed>1 ? SIMD2(velocity.x/speed,velocity.z/speed):SIMD2(-0.25,-0.968)
        }
    }

    struct Light:Equatable,Sendable {
        let position,axis:SIMD3<Double>
        let intensity:Double
    }

    struct Binding:Equatable,Sendable {
        let command,drawable:ObjectIdentifier
        let camera:Camera
        let scene:Scene
        let elapsed:Double
        let phase:Phase
        let light:Light

        func matches(command:ObjectIdentifier,drawable:ObjectIdentifier,camera:Camera?,scene:Scene,
                     elapsed:Double,wind:SIMD2<Double>,hero:SIMD2<Double>,
                     presetStyle:Bool,base:Double,top:Double)->Bool {
            presetStyle && self.command==command && self.drawable==drawable &&
                self.camera==camera && self.scene==scene && self.elapsed==elapsed &&
                phase.sample.wind==wind && phase.sample.hero==hero &&
                scene.requiresGlow && base==scene.weather.style.cloudBase &&
                top==scene.weather.style.cloudTop && phase.knownTop(for:scene.weather)==top
        }
    }

    fileprivate struct Timeline:Sendable {
        var clock=FlightThunder.Clock()
        var lightCell:(id:Int,center:SIMD3<Double>,axis:SIMD3<Double>)?

        mutating func advance(_ scene:Scene,elapsed:Double,body:Body)->Light? {
            let style=scene.weather.style
            _=clock.step(elapsed:elapsed,active:true,inside:scene.imc,position:body.position,
                         velocity:body.velocity,forward:body.forward,base:style.cloudBase,top:style.cloudTop)
            guard let center=clock.point else {return nil}
            if lightCell?.center != center || (clock.state.age>=(-0.42) && lightCell?.id != clock.state.id) {
                let axis=LightningChannel.build(id:clock.state.id,aircraft:body.position,forward:body.forward,
                                                imc:scene.imc,base:style.cloudBase,top:style.cloudTop).axis
                lightCell=(clock.state.id,center,axis)
            }
            guard let cell=lightCell,Float(cell.axis.x).isFinite,Float(cell.axis.y).isFinite,Float(cell.axis.z).isFinite,
                  Float(center.x).isFinite,Float(center.y).isFinite,Float(center.z).isFinite else {return nil}
            let length2=cell.axis.x*cell.axis.x+cell.axis.y*cell.axis.y+cell.axis.z*cell.axis.z
            guard abs(length2-1)<1e-10 else {return nil}
            let strength=LightningChannel.visual(clock.state,enabled:true,reduced:scene.reduced).intensity
            guard (0...1).contains(strength) else {return nil}
            return .init(position:center,axis:cell.axis,intensity:strength)
        }
    }

    fileprivate struct Completed:Sendable {
        let phase:Phase
        let elapsed:Double
        let scene:Scene
    }
    private struct Armed {
        let phase:Phase
        let elapsed:Double
        let scene:Scene
        let timeline:Timeline
    }
    struct Attempt:Sendable {
        let binding:Binding?
        fileprivate let serial:UInt64
        fileprivate let command,drawable:ObjectIdentifier
        fileprivate let completion:Completed
        fileprivate let next:Timeline?
    }

    private var serial:UInt64=0
    private var last:Completed?
    private var armed:Armed?

    mutating func invalidate() {
        serial &+= 1; last=nil; armed=nil
    }

    /// Start only on the exact, observed inactive-to-active manual event.
    /// It samples the event's elapsed/body once: the original six settle
    /// updates repeat that elapsed/body, not the later drawable's pose.
    mutating func manualStorm(from before:Phase?,to after:Phase?,elapsed:Double,scene:Scene,body:Body) {
        let prior=last
        invalidate()
        let style=scene.weather.style,wind=SIMD2(style.windX,style.windZ)
        guard let prior,prior.phase==before,prior.elapsed==elapsed,!prior.scene.electrical,
              let before,let after,scene.known,scene.requiresGlow,body.valid,
              elapsed.isFinite,elapsed>=0,
              let settled=before.weatherSettle(wind:wind),settled.after==after,
              after.knownTop(for:scene.weather)==style.cloudTop else {return}
        var timeline=Timeline()
        _=timeline.advance(scene,elapsed:elapsed,body:body)
        armed = .init(phase:after,elapsed:elapsed,scene:scene,timeline:timeline)
    }

    /// No owner/state mutation until a completed same-command frame. An
    /// unarmed frame may establish the next manual-event reference.
    func stage(command:ObjectIdentifier,drawable:ObjectIdentifier,camera:Camera?,before:Phase?,after:Phase?,
               elapsed:Double,seconds:Double,scene:Scene,body:Body)->Attempt? {
        guard let camera,let before,let after,scene.known,elapsed.isFinite,elapsed>=0,
              seconds.isFinite,seconds>=0 else {return nil}
        let completion=Completed(phase:after,elapsed:elapsed,scene:scene)
        var binding:Binding?,next:Timeline?
        if let armed,armed.phase==before,armed.elapsed+seconds==elapsed,
           armed.scene==scene,scene.requiresGlow,body.valid {
            let style=scene.weather.style,wind=SIMD2(style.windX,style.windZ)
            if before.next(seconds:seconds,wind:wind)==after,
               after.knownTop(for:scene.weather)==style.cloudTop {
                var timeline=armed.timeline
                let sample=timeline.advance(scene,elapsed:elapsed,body:body)
                // Silent steps need the same actual graph binding. They
                // change no optical input and cannot pre-seed an unavailable pass.
                let light=sample ?? (timeline.clock.point==nil ? Light(position:.zero,axis:.zero,intensity:0):nil)
                if let light {
                    binding = .init(command:command,drawable:drawable,camera:camera,scene:scene,
                                    elapsed:elapsed,phase:after,light:light)
                    next=timeline
                }
            }
        }
        return .init(binding:binding,serial:serial,command:command,drawable:drawable,
                     completion:completion,next:next)
    }

    @discardableResult mutating func finish(_ attempt:Attempt,command:ObjectIdentifier,
                  drawable:ObjectIdentifier,phase:Phase?,bound:Binding?,ok:Bool)->Bool {
        guard serial==attempt.serial else {return false}
        guard ok,attempt.command==command,attempt.drawable==drawable,attempt.completion.phase==phase,
              attempt.binding==bound else {invalidate();return false}
        if attempt.next != nil,
           phase?.knownTop(for:attempt.completion.scene.weather) != attempt.completion.scene.weather.style.cloudTop {
            invalidate();return false
        }
        serial &+= 1
        last=attempt.completion
        if let next=attempt.next {
            let state=attempt.completion
            armed = .init(phase:state.phase,elapsed:state.elapsed,scene:state.scene,timeline:next)
        } else {armed=nil}
        return true
    }
}
