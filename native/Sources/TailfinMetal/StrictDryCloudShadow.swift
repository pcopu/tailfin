import Foundation
import TailfinCore

/// Scope and cache receipts for one strict observed-dry daylight receiver.
/// The cache scheduler is authoritative; this type never schedules a bake.
enum StrictDryCloudShadow {
    struct Basis:Equatable,Sendable {
        let eye:SIMD3<Double>
        let wind:SIMD2<Double>
        let sun:SIMD3<Double>
        let base,top,elapsed:Double
        init?(eye:SIMD3<Double>,wind:SIMD2<Double>,sun:SIMD3<Double>,base:Double,top:Double,elapsed:Double) {
            let values=[eye.x,eye.y,eye.z,wind.x,wind.y,sun.x,sun.y,sun.z,base,top,elapsed]
            guard values.allSatisfy({Float($0).isFinite}),sun.y>0,base<top,elapsed>=0 else {return nil}
            (self.eye,self.wind,self.sun,self.base,self.top,self.elapsed)=(eye,wind,sun,base,top,elapsed)
        }
    }

    struct Field:Equatable,Sendable {
        let output,noise,weather:ObjectIdentifier
        let layers,style,coverage,placement:SIMD4<Float>
        let dimensions:SIMD3<Float> // sigma is light-only
    }
    struct Input:Equatable,Sendable {
        let field:Field
        let lightOutput:ObjectIdentifier
        let ray:SIMD4<Float>
        let sigma:Float
    }
    struct Cascade:Sendable {
        private var field:Field?
        private var light:Input?
        mutating func record(_ input:Input,fieldWrote:Bool,lightWrote:Bool) {
            if fieldWrote {field=input.field;light=nil}
            // A light-only update reads the actual prior field image. It
            // cannot certify a requested field tuple that was never baked.
            if lightWrote {light=field==input.field ? input:nil}
        }
        func matches(_ input:Input)->Bool {field==input.field && light==input}
    }
    struct History:Sendable {
        var near=Cascade(),far=Cascade()
        func admits(near inputNear:Input,far inputFar:Input)->Bool {
            near.matches(inputNear) && far.matches(inputFar)
        }

        /// Match the exact completed byte owners/recipes. Only the bake's
        /// vertical span differs; projection of receiver UVs still uses
        /// the current encoded basis, as in the original volume lookup.
        func admitsCompletedTop(_ plan:CloudCacheSchedule.ReceiverTop,near inputNear:Input,far inputFar:Input,basis:Basis)->Bool {
            let top=plan.baked
            let floor=basis.base-400,currentHeight=basis.top-floor+280,oldHeight=top-floor+280
            guard plan.current==basis.top,top>basis.base,top != basis.top,
                  inputNear.field.output != inputFar.field.output,inputNear.lightOutput != inputFar.lightOutput,
                  [top,floor,currentHeight,oldHeight].allSatisfy({Float($0).isFinite}),
                  currentHeight>0,oldHeight>0
            else {return false}
            func older(_ input:Input)->Input? {
                let f=input.field
                guard f.layers.x==Float(basis.base),f.layers.y==Float(basis.top),
                      f.placement.w==Float(floor),f.dimensions.z==Float(currentHeight),
                      input.ray==SIMD4(SIMD3<Float>(basis.sun),0)
                else {return nil}
                var layers=f.layers,dimensions=f.dimensions
                layers.y=Float(top);dimensions.z=Float(oldHeight)
                return Input(field:.init(output:f.output,noise:f.noise,weather:f.weather,
                    layers:layers,style:f.style,coverage:f.coverage,placement:f.placement,dimensions:dimensions),
                    lightOutput:input.lightOutput,ray:input.ray,sigma:input.sigma)
            }
            guard let actualNear=older(inputNear),let actualFar=older(inputFar) else {return false}
            return admits(near:actualNear,far:actualFar)
        }
    }
    struct Receipt:Equatable,Sendable {
        let command,near,far:ObjectIdentifier
        let basis:Basis
        func matches(command:ObjectIdentifier,near:ObjectIdentifier,far:ObjectIdentifier,basis:Basis)->Bool {
            self.command==command && self.near==near && self.far==far && self.basis==basis && near != far
        }
    }
    static func request(strict:Bool,hdr:Bool,cloudy:Bool,controlled:Bool,shared:Bool,
                        dry:Bool,chart:GeoAnchor?,origin:SIMD2<Double>,
                        phase:StrictRenderCloudPhase.CameraPhase?,hero:SIMD2<Double>,basis:Basis?)->Bool {
        guard strict,hdr,cloudy,!controlled,!shared,dry,let chart,let phase,let basis,
              phase.chart==chart,phase.origin==origin else {return false}
        return phase.sample.wind==basis.wind && phase.sample.hero==hero
    }

    static let enabled="""
    #define TAILFIN_STRICT_DRY_CLOUD 1
    """
}
