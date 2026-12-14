// Felix Yang's MIT Tailfin synthetic DEM skirt, not world elevation data.
import Foundation

public enum TerrainOuterSkirt {
    public static let side=1024, bytes=1024*1024*4
    public static func load(_ file:URL)throws->[Float] {
        let raw=try HangarFinishes.read(file.standardizedFileURL,cap:bytes)
        guard raw.count==bytes else {throw TerrainBaseAtlas.Issue.layout}
        return try raw.withUnsafeBytes { data in
            try (0..<(side*side)).map {
                let value=Float(bitPattern:UInt32(littleEndian:data.loadUnaligned(fromByteOffset:$0*4,as:UInt32.self)))
                guard value.isFinite,(-12000...12000).contains(value) else {throw TerrainBaseAtlas.Issue.layout}
                return value
            }
        }
    }

    public static func height(uv:SIMD2<Double>,world:SIMD2<Double>,baseHeight:Double,
                              quadrants:SIMD4<Double>,admitted:Bool)->Double {
        let weight=admitted ? TerrainBaseAtlas.baseWeight(uv:uv):0
        let center=(uv-SIMD2(repeating:0.5))*2
        let x=abs(center.x),y=abs(center.y),box=max(x,y)
        let edge=box+(hypot(x,y)-box)*0.65
        let inland=smooth(-12,4,min(quadrants.x,quadrants.y,quadrants.z,quadrants.w))
        let decay=1-smooth(0.94,1.65,edge)
        let outerNoise=TerrainBiome.fractal(world*0.000042+SIMD2(1.9,-2.7))
        let shelf=14+(18+outerNoise*135-14)*decay
        let outer=admitted ? -46+(shelf+46)*inland:-46
        return outer+(baseHeight-outer)*weight
    }

    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {
        let t=min(1,max(0,(x-a)/(b-a)));return t*t*(3-2*t)
    }
}
