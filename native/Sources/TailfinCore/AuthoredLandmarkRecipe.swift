import Foundation

/// Native architecture expansion of immutable terrain landmark recipes produced
/// by executing the pinned MIT upstream geometry source. No JS runtime is used.
enum AuthoredLandmarkRecipe {
    private typealias Point=SIMD3<Double>

    static func mesh(_ name:String)->[VectorBuildingMesh.Vertex] {
        guard let file=Bundle.module.url(forResource:name,withExtension:"json",subdirectory:"AuthoredRecipes"),
              let length=(try? file.resourceValues(forKeys:[.fileSizeKey]))?.fileSize,length<=2_000_000,
              let data=try? Data(contentsOf:file),data.count==length,
              let shape=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],
              let angle=number(shape["angle"]),let datum=number(shape["datum"]),
              let x=number(shape["x"]),let z=number(shape["z"]),
              let ops=shape["ops"] as? [[Any]],ops.count<=16_000 else {return []}
        var a=BridgeArchitecture(angle:angle,datum:datum,base:SIMD2(x,z))
        for op in ops {
            func index(_ i:Int)->Any? {i<op.count ? op[i]:nil}
            func value(_ i:Int)->Double? {number(index(i))}
            func level(_ i:Int)->Double? {value(i)}
            func int(_ i:Int)->Int? {value(i).flatMap {Int(exactly:$0)}}
            switch index(0) as? String {
            case "box":
                guard let x=value(1),let z=value(2),let y0=value(3),let y1=value(4),let w=value(5),let d=value(6),
                      let color=int(7) else {return []}
                a.box(x,z,y0,y1,w,d,color,level:level(8))
            case "beam":
                guard let from=point(index(1)),let to=point(index(2)),let width=value(3),let color=int(4) else {return []}
                a.beam(from,to,width,color,value(5),level:level(6))
            case "face":
                guard let p=point(index(1)),let q=point(index(2)),let r=point(index(3)),let color=int(5) else {return []}
                let s=point(index(4))
                a.face(p,q,r,s,color,level(6))
            case "between":
                guard let lo=ring(index(1)),let hi=ring(index(2)),lo.count==hi.count,let color=int(3) else {return []}
                a.between(lo,hi,color,level:level(4),caps:(index(5) as? Bool) ?? true)
            case "spire":
                guard let x=value(1),let z=value(2),let p=index(3) as? [[Any]],(2...256).contains(p.count) else {return []}
                let sides=int(4) ?? 12
                guard (3...128).contains(sides) else {return []}
                for i in 1..<p.count {
                    let lo=p[i-1],hi=p[i]
                    guard lo.count>=2,hi.count>=3,let h0=number(lo[0]),let r0=number(lo[1]),
                          let h1=number(hi[0]),let r1=number(hi[1]),let p=number(hi[2]).flatMap({Int(exactly:$0)})
                    else {return []}
                    let lower=a.ring(x,z,h0,r0,sides),upper=a.ring(x,z,h1,r1,sides)
                    a.between(lower,upper,p,level:hi.count>3 ? number(hi[3]):nil,caps:i==pCount(op)-1)
                }
            default:return []
            }
            guard a.vertices.count<=180_000 else {return []}
        }
        return a.vertices
    }
    private static func pCount(_ op:[Any])->Int {(op[3] as? [[Any]])?.count ?? 0}
    private static func number(_ input:Any?)->Double? {
        guard let n=input as? Double,n.isFinite,abs(n)<100_000_000 else {return nil}
        return n
    }
    private static func point(_ input:Any?)->Point? {
        guard let a=input as? [Any],a.count==3,let x=number(a[0]),let y=number(a[1]),let z=number(a[2]) else {return nil}
        return Point(x,y,z)
    }
    private static func ring(_ input:Any?)->[Point]? {
        guard let a=input as? [Any],(3...128).contains(a.count) else {return nil}
        let p=a.compactMap(point)
        return p.count==a.count ? p:nil
    }
}
