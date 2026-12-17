import Foundation

/// The separate RGB-only mip data for an admitted regular photographic pair.
/// No wet/dry evidence is emitted from any of these levels.
enum PairedPhotographyFootprint {
    struct Level {let side:Int,rgba:[UInt8]}
    private static func decode(_ x:Double)->Double {
        x<=0.04045 ? x/12.92:pow((x+0.055)/1.055,2.4)
    }
    private static let linear=(0...255).map {decode(Double($0)/255)}
    private static let halfCodes=(0..<255).map {decode((Double($0)+0.5)/255)}
    static func levels(side:Int,rgba:[UInt8],allowSynthetic:Bool=false)->[Level]? {
        guard (allowSynthetic ? (2...257).contains(side) : side==129 || side==257),
              rgba.count==side*side*4 else {return nil}
        var first=rgba
        for k in stride(from:3,to:first.count,by:4) {first[k]=255}
        return chain(side:side,rgba:first)
    }

    static func opaqueOpeningChain(_ rgba:[UInt8])->[Level]? {
        let side=320
        guard rgba.count==side*side*4,stride(from:3,to:rgba.count,by:4).allSatisfy({rgba[$0]==255})
        else {return nil}
        // The top level is already opaque. Do not copy or re-encode it.
        let result=chain(side:side,rgba:rgba)
        return result.count==9 && result.reduce(0,{$0+$1.rgba.count})==546_120 ? result:nil
    }

    private static func chain(side:Int,rgba:[UInt8])->[Level] {
        var result=[Level(side:side,rgba:rgba)]
        while let last=result.last,last.side>1 {
            let n=last.side,m=max(n/2,1),samples=last.rgba
            // Three r187 samples the preceding level's normalized texel
            // centers linearly. For an odd extent this is not a 2x2 box.
            let taps=(0..<m).map { j -> (first:Int, second:Int, fraction:Double) in
                let q=(Double(j)+0.5)*Double(n)/Double(m)-0.5
                let i=Int(q.rounded(.down))
                return (max(i,0),min(i+1,n-1),q-Double(i))
            }
            var next=[UInt8](repeating:255,count:m*m*4)
            for y in taps.indices {
                let v=taps[y]
                for x in taps.indices {
                    let u=taps[x]
                    let i=(v.first*n+u.first)*4,j=(v.first*n+u.second)*4
                    let k=(v.second*n+u.first)*4,l=(v.second*n+u.second)*4,o=(y*m+x)*4
                    for c in 0..<3 {
                        let low=linear[Int(samples[i+c])]*(1-u.fraction)+linear[Int(samples[j+c])]*u.fraction
                        let high=linear[Int(samples[k+c])]*(1-u.fraction)+linear[Int(samples[l+c])]*u.fraction
                        let t=low*(1-v.fraction)+high*v.fraction
                        // Decode half-code boundaries once; preserve ordinary
                        // nearest sRGB rounding without a pow per output channel.
                        var a=0,b=255
                        while a<b {
                            let mid=(a+b)/2
                            if t<halfCodes[mid] {b=mid}else{a=mid+1}
                        }
                        next[o+c]=UInt8(a)
                    }
                }
            }
            result.append(Level(side:m,rgba:next))
        }
        return result
    }
}
