import Foundation
import TailfinCore

@main struct StrictDryPhotoFootprintFixture {
    typealias T=StrictDryPhotoFootprint
    typealias S=SurfaceStream.Snapshot
    struct Summary:Encodable {
        let chains:[[Data]]
        let refusals:Int
        let rendered=false
    }
    static func main()throws {
        let size=StrictOfflineDryMaterial.dimension
        var mask=Data(repeating:0,count:size*size*2)
        for i in stride(from:1,to:mask.count,by:2) {mask[i]=255}
        var refusals=0,chains=[[Data]]()
        let anchor=GeoAnchor(latitude:0,longitude:0)!
        let changedAnchor=GeoAnchor(latitude:1,longitude:3)!
        func mesh(_ n:Int,_ bias:Double=0)->GroundMesh {
            GroundMesh(count:n,spacing:75,origin:SIMD2(-12000,9850),sample:{p in 400+p.x/768+p.y/992+bias})!
        }
        func rgb(_ n:Int)->[UInt8] {
            var out=[UInt8](repeating:0,count:n*n*4)
            for y in 0..<n {for x in 0..<n {
                let i=(y*n+x)*4
                out[i]=x%2 != 0 ? 235:19;out[i+1]=UInt8((x*19+y*53+73)%256)
                out[i+2]=UInt8((x*13+y*37+11)%256);out[i+3]=UInt8((x+3*y)%256)
            }}
            return out
        }
        let level=SurfaceStream.Level(dem:11,color:12)
        for n in [129,257] {
            let first=mesh(n),texture=rgb(n)
            let sc=S(mesh:first,rgba:texture,level:level,generation:3)
            let attested=StrictOfflineDryMaterial.Pair(anchor:anchor,snapshot:sc)!
            let dry=StrictOfflineDryMaterial(pair:attested,mask:mask)
            let levels=T.levels(dry,anchor:anchor,snapshot:sc)!
            precondition(levels.count==T.expectedLevels(side:n));chains.append(levels.map {Data($0.rgba)})
            func reject(_ asserted:StrictOfflineDryMaterial,_ actual:S,_ exactAnchor:GeoAnchor) {
                precondition(T.levels(asserted,anchor:exactAnchor,snapshot:actual)==nil);refusals+=1
            }
            for (i,value) in [(0,1),(mask.count-1,0),(mask.count/2,255)] {
                var changed=mask;changed[i]=UInt8(value)
                reject(.init(pair:attested,mask:changed),sc,anchor)
            }
            reject(.init(pair:attested,mask:Data(mask.dropLast())),sc,anchor)
            var altered=texture;altered[7] ^= 1
            reject(dry,S(mesh:first,rgba:altered,level:level,generation:4),anchor)
            altered=texture;altered[4] ^= 1
            reject(dry,S(mesh:first,rgba:altered,level:level,generation:4),anchor)
            reject(dry,S(mesh:mesh(n,0.5),rgba:texture,level:level,generation:4),anchor)
            reject(dry,S(mesh:first,rgba:texture,level:level,generation:4,mixedLevels:.init(dem:12,color:13)),anchor)
            reject(dry,sc,changedAnchor)
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(Summary(chains:chains,refusals:refusals)))
    }
}
