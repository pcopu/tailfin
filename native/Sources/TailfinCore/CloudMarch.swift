// Normal-path march and raw frame metadata from Felix Yang's MIT Tailfin.
// The IMC near-field loop, lighting and post-pass shafts remain separate.
import Foundation

public enum CloudMarch {
    public struct Input:Sendable {
        public let start,end,sceneDistance,pixelAngle,sigma:Double
        public let sky:Bool
        public let ranks:SIMD4<Double>
        public init(start:Double,end:Double,sceneDistance:Double,pixelAngle:Double,sigma:Double,sky:Bool,ranks:SIMD4<Double>) {
            (self.start,self.end,self.sceneDistance,self.pixelAngle,self.sigma,self.sky,self.ranks) =
            (start,end,sceneDistance,pixelAngle,sigma,sky,ranks)
        }
    }
    public struct Raw:Sendable {
        public let cloud,metadata:SIMD4<Double>
        public let sampleCount, skipped, refinements: Int
    }

    /// Calls field, moisture and lighting in the same staged order as the
    /// browser march. Distance units are metres except metadata.x, which is km.
    public static func run(_ u:Input,near:CloudNear.Volume = .init(),field:(Double)->SIMD4<Double>,
                           moisture:(Double,Double,SIMD4<Double>)->Double,
                           lighting:(Double,Double,Double,Double,SIMD4<Double>)->SIMD3<Double>) -> Raw {
        let start=min(u.start,u.sceneDistance),end=min(u.end,u.sceneDistance),span=end-start
        let slab=min(115000,max(40000,start+span*0.36))/1000
        var scatter=near.radiance,trans=near.transmittance,hit=near.hitSum,hitWeight=near.hitWeight
        var count=0,skipped=0,refinements=0,empty=0.0,t=start
        if span>4 && u.sceneDistance>2.6 {
            let coarse=clamp(span/14,380,1500)
            let jitter=u.ranks.x, lightJitter=u.ranks.y
            let stride=u.ranks.z*0.088+0.956,skipScale=u.ranks.w*0.19+0.905
            for _ in 0..<132 {
                if t>=end || trans<0.012 { break }
                count+=1
                let footprint=t*u.pixelAngle
                let fine=clamp(max(footprint*2.4,t*0.0054),17,210)*stride
                let step=min(coarse,fine*min(4.1,empty*0.8+1))
                let length=min(step,end-t),sample=t+length*jitter
                let shape=field(sample)
                if shape.x<0.268 {
                    let vacancy=1-smooth(0.051,0.268,shape.x)
                    let skip=min(coarse,max(step,vacancy*564+104))
                    empty=2
                    t+=skip*skipScale
                    skipped+=1
                    continue
                }
                let lod=max(footprint,fine*0.18)
                let distanceFade=1-smooth(76000,114000,sample)
                let feather=15+(154-15)*smooth(250,2450,u.sceneDistance)
                let depthFade=u.sky ? 1 : smooth(0,feather,u.sceneDistance-sample)
                let density=moisture(sample,lod,shape)*distanceFade*depthFade
                if density>0.000047 {
                    if length>fine*2 && density>0.065 {
                        empty=0
                        refinements+=1
                        continue
                    }
                    let path=length+(min(length,fine)-length)*jitter
                    empty=0
                    let color=lighting(sample,lod,lightJitter,density,shape)
                    let transparency=exp(-density*path*u.sigma)
                    let w=trans*(1-transparency)
                    scatter+=color*w
                    hit+=sample*w;hitWeight+=w;trans*=transparency
                } else {
                    empty+=1
                }
                t+=step
            }
        }
        let alpha=1-trans
        let depth=hitWeight>0.002 ? slab+(clamp(hit/hitWeight,6,115000)/1000-slab)*smooth(0.06,0.45,alpha) : slab
        return Raw(cloud:SIMD4(scatter.x,scatter.y,scatter.z,trans),
                   metadata:SIMD4(depth,log2(u.sceneDistance+1),smooth(0.003,0.05,alpha),1),
                   sampleCount:count,skipped:skipped,refinements:refinements)
    }

    private static func clamp(_ x:Double,_ a:Double,_ b:Double)->Double {min(b,max(a,x))}
    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {let t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t)}
}
