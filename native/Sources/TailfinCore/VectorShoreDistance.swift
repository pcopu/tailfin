import Foundation

/// Upstream surface-worker chamfer distance, on the admitted binary shore mask.
public enum VectorShoreDistance {
    public static let land:UInt8=16
    public static func encode(red:[UInt8],size:Int,meters:Double)throws->[UInt8] {
        guard (1...1024).contains(size),red.count==size*size,meters.isFinite,(1...50_000_000).contains(meters)
        else {throw VectorSurfaceTile.Issue.invalid}
        let pitch=max(1,Int((meters/Double(size)).rounded()))
        let diag=Int((sqrt(2)*meters/Double(size)).rounded())
        var result=[UInt8](repeating:255,count:red.count)
        for y in 0..<size {for x in 0..<size {
            let i=y*size+x
            guard red[i]>=128 else {result[i]=land;continue}
            var d=x>0 ? Int(result[i-1])+pitch:255
            if y>0 {
                d=min(d,Int(result[i-size])+pitch)
                if x>0 {d=min(d,Int(result[i-size-1])+diag)}
                if x+1<size {d=min(d,Int(result[i-size+1])+diag)}
            }
            result[i]=UInt8(min(d,255))
        }}
        for y in (0..<size).reversed() {for x in (0..<size).reversed() {
            let i=y*size+x
            guard result[i] != land else {continue}
            var d=Int(result[i])
            if x+1<size {d=min(d,Int(result[i+1])+pitch)}
            if y+1<size {
                d=min(d,Int(result[i+size])+pitch)
                if x>0 {d=min(d,Int(result[i+size-1])+diag)}
                if x+1<size {d=min(d,Int(result[i+size+1])+diag)}
            }
            result[i]=UInt8(d)
        }}
        return result
    }
}
