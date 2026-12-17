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
