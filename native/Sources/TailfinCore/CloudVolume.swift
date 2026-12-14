import Foundation

/// The development shader and flight probe share this half-float volume.
/// This is not the original WebGPU multi-channel cloud density model.
public struct CloudVolume: Sendable {
    public let size: Int
    public let values: [Float16]

    public init(size: Int = 32, period: Int = 6, seed: UInt32 = 42) {
        self.size=size
        self.values=CloudNoise.worley(size:size,period:period,seed:seed).map(Float16.init)
    }

    public func sample(_ coordinate: SIMD3<Double>) -> Double {
        guard coordinate.x.isFinite, coordinate.y.isFinite, coordinate.z.isFinite else { return 0 }
        func axis(_ t: Double) -> (Int,Int,Double) {
            let f=(t-floor(t))*Double(size)-0.5
            let i=Int(floor(f))
            return ((i+size)%size,(i+1+size)%size,f-Double(i))
        }
        let (i,k,x)=axis(coordinate.x), (j,l,y)=axis(coordinate.y), (m,n,z)=axis(coordinate.z)
        func at(_ x:Int,_ y:Int,_ z:Int) -> Double { Double(values[(z*size+y)*size+x]) }
        func mix(_ a:Double,_ b:Double,_ t:Double) -> Double { a+(b-a)*t }
        return mix(mix(mix(at(i,j,m),at(k,j,m),x),mix(at(i,l,m),at(k,l,m),x),y),
                   mix(mix(at(i,j,n),at(k,j,n),x),mix(at(i,l,n),at(k,l,n),x),y),z)
    }

    public func density(at point: SIMD3<Double>, elapsed: Double, weather: Weather) -> Double {
        let style=weather.style
        guard style.densityMultiplier>0, (style.cloudBase...style.cloudTop).contains(point.y),
              elapsed.isFinite else { return 0 }
        let moved=point-SIMD3(style.windX*elapsed,0,style.windZ*elapsed)
        let height=(point.y-style.cloudBase)/(style.cloudTop-style.cloudBase)
        func smooth(_ a:Double,_ b:Double,_ t:Double) -> Double {
            let v=min(1,max(0,(t-a)/(b-a))); return v*v*(3-2*v)
        }
        let edge=smooth(0,0.15,height)*(1-smooth(0.7,1,height))
        let core=sample(moved*0.000077)*0.81+sample(moved*0.00024)*0.19+style.coverageBias*0.22
        return smooth(0.34,0.62,core)*edge
    }
}
