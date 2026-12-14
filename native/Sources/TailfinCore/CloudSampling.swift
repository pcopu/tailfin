// Swift port of Felix Yang's MIT-licensed Tailfin cloud-sampling.ts.
import Foundation

public enum CloudSampling {
    public static let side=64
    private static let count=side*side
    public static let subpixel:[SIMD2<Double>] = [
        SIMD2(1,-3),SIMD2(-1,3),SIMD2(5,1),SIMD2(-3,-5),
        SIMD2(-5,5),SIMD2(-7,-1),SIMD2(3,7),SIMD2(7,-7)
    ].map { $0/16 }

    public static func rankRGBA() -> [UInt8] {
        let radius=5, mask=side-1, initial=count/8
        let kernel=(-radius...radius).map { i in
            let t=Double(i)/1.55
            return exp(-0.5*(t*t))
        }
        var energy=[Float](repeating:0,count:count), maskData=[Int](repeating:0,count:count)
        var ranks=[Int](repeating:0,count:count)
        func toggle(_ index:Int,_ value:Int) {
            maskData[index]=value
            let x=index&mask,y=index>>6
            for dy in -radius...radius {
                let row=((y+dy)&mask)*side
                let f=Double(value*2-1)*kernel[dy+radius]
                for dx in -radius...radius {
                    let p=row+((x+dx)&mask)
                    energy[p]=Float(Double(energy[p])+f*kernel[dx+radius])
                }
            }
        }
        func peak(_ value:Int)->Int {
            var best = -Float.infinity, index=0
            let sign=Float(value*2-1)
            for n in 0..<count where maskData[n]==value {
                let score=energy[n]*sign
                if score>best { best=score; index=n }
            }
            return index
        }
        var seed:UInt32=73, occupied=0
        while occupied<initial {
            seed=seed&*1664525&+1013904223
            let i=Int(seed>>20)
            if maskData[i]==0 { toggle(i,1);occupied+=1 }
        }
        for _ in 0..<initial {
            let a=peak(1);toggle(a,0)
            let b=peak(0);toggle(b,1)
            if a==b { break }
        }
        let start=maskData
        for i in stride(from:initial-1,through:0,by:-1) {
            let p=peak(1); ranks[p]=i; toggle(p,0)
        }
        energy=[Float](repeating:0,count:count)
        for i in 0..<count where start[i]==1 { toggle(i,1) }
        for i in initial..<count {
            let p=peak(0); ranks[p]=i; toggle(p,1)
        }
        func at(_ x:Int,_ y:Int)->UInt8 { UInt8(ranks[(y&mask)*side+(x&mask)]>>4) }
        var out=[UInt8]()
        out.reserveCapacity(count*4)
        for y in 0..<side {
            for x in 0..<side {
                out.append(at(x,y));out.append(at(31-y,x+18))
                out.append(at(x+13,47-y));out.append(at(y+23,8-x))
            }
        }
        return out
    }
}
