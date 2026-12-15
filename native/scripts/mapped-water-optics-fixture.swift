import Foundation

@main enum WaterFixture {
    struct Classification:Encodable {
        let h,coverage,base,tropical,slope,luma,snow,water,trust,bridge,mid:Double
        let raw,reference:[Double]
        let got:MappedWaterOptics.Water
    }
    struct Shore:Encodable {
        let world,view,mid:[Double]
        let scale,weight,sun,ripple:Double
        let sampled:[[Double]],values:[Double]
    }
    static func main() throws {
        var cls=[Classification](),shore=[Shore]()
        for (j,h) in [-35.0,0.2,5.0,12,22,50,80,1500].enumerated() {
            for (k,rgb) in [SIMD3(0.02,0.3,0.4),SIMD3(0.15,0.04,0.03),SIMD3(0.01,0.02,0.22),SIMD3(0.002,0.002,0.003)].enumerated() {
                for i in 0..<16 {
                    func v(_ q:Int)->Double { Double((i*q+j+3)%17)/16 }
                    let rc=SIMD3(v(5)*0.1,v(7)*0.2,v(9)*0.22)
                    let c=v(7),b=v(11),t=v(3),s=[0.55,0.88,0.99999,1][k],l=v(13)*0.35
                    let snow=h>1000 ? v(15):0,w=v(3),trust=v(9),bridge=v(2),mid=v(4)
                    let got=MappedWaterOptics.classify(height:h,coverage:c,raw:rgb,reference:rc,base:b,tropical:t,
                        slope:s,luma:l,snow:snow,water:w,trust:trust,bridge:bridge,mid:mid)
                    cls.append(.init(h:h,coverage:c,base:b,tropical:t,slope:s,luma:l,snow:snow,water:w,trust:trust,
                                     bridge:bridge,mid:mid,raw:[rgb.x,rgb.y,rgb.z],reference:[rc.x,rc.y,rc.z],got:got))
                }
            }
        }
        for (i,y) in [-0.3,0.0,0.075,0.22,0.8,1.0].enumerated() {
            for k in 0..<22 {
                let view=SIMD3(0.28,y,-0.34),world=SIMD2(Double(i)*37,Double(k)*(-19))
                let mid=SIMD2(k%3==0 ? 0.001:0.54,0.42),scale=1/6400.0
                let sun=[-0.16,-0.03,0.011,0.025][(k+i)%4],w=[0.0,0.03,0.4,1][k%4],r=Double(k)/23
                var sampled=[[Double]]()
                let out=MappedWaterOptics.shore(world:world,view:view,midUV:mid,midScale:scale,weight:w,sunY:sun,ripple:r) {p,uv in
                    let index=sampled.count
                    let s=MappedWaterOptics.Sample(red:Double(k%5)*0.04,green:Double(index)*0.062,alpha:Double(index+1)/4,
                        water:Double((k+i)%4)/4,trust:Double(i)/5,lamps:Double((k*index)%9)*0.043)
                    sampled.append([p.x,p.y,uv.x,uv.y,s.red,s.green,s.alpha,s.water,s.trust,s.lamps])
                    guard (0...1).contains(uv.x),(0...1).contains(uv.y) else {return nil}
                    return s
                }
                shore.append(.init(world:[world.x,world.y],view:[view.x,view.y,view.z],mid:[mid.x,mid.y],scale:scale,
                                   weight:w,sun:sun,ripple:r,sampled:sampled,values:[out.x,out.y,out.z]))
            }
        }
        struct Result:Encodable {let classify:[Classification];let shore:[Shore]}
        FileHandle.standardOutput.write(try JSONEncoder().encode(Result(classify:cls,shore:shore)))
    }
}
