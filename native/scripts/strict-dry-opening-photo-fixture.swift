import Foundation
import TailfinCore

private actor SyntheticRGB {
    private var keys:[SurfaceStream.Key]=[]
    private let missing:Bool
    private let dem=Data(repeating:128,count:256*256*3)
    init(missing:Bool=false) {self.missing=missing}
    func read(_ key:SurfaceStream.Key)->Data? {
        keys.append(key)
        if key.layer == .elevation {return dem}
        guard !missing else {return nil}
        var data=[UInt8](repeating:0,count:256*256*3)
        for y in 0..<256 {for x in 0..<256 {
            let i=(y*256+x)*3
            data[i]=UInt8((x*5+y*11+key.address.x)&255)
            data[i+1]=UInt8((x*7+y*13+key.address.y)&255)
            data[i+2]=UInt8((x*17+y*19)&255)
        }}
        return Data(data)
    }
    func reads()->[SurfaceStream.Key] {keys}
}

@main private struct Proof {
    static func main() async throws {
        let anchor=GeoAnchor(latitude:68.00008,longitude:-122.49998)!
        let level=SurfaceStream.Level(dem:11,color:11)
        let node=257,step=22_000.0/256
        let provider=SyntheticRGB()
        let stream=try SurfaceStream(anchor:anchor,spacing:step,count:node,source:{await provider.read($0)})
        let opening=try await stream.request(at:.zero,base:level,retainOpeningRGB:true)
        let snapshot=opening.surface,rgb=opening.openingRGB!
        let reads=await provider.reads()
        precondition(reads.count==32 && Set(reads).count==32)
        let controlProvider=SyntheticRGB()
        let control=try SurfaceStream(anchor:anchor,spacing:step,count:node,source:{await controlProvider.read($0)})
        let regular=try await control.request(at:.zero,base:level)
        precondition(regular.openingRGB==nil && regular.surface.rgba==snapshot.rgba &&
                     regular.surface.mesh.heights==snapshot.mesh.heights)
        let controlReads=await controlProvider.reads()
        precondition(controlReads==reads)
        let pair=StrictOfflineDryMaterial.Pair(anchor:anchor,snapshot:snapshot)!
        var mask=Data(repeating:0,count:1024*1024*2)
        for i in stride(from:1,to:mask.count,by:2) {mask[i]=255}
        let dry=StrictOfflineDryMaterial(pair:pair,mask:mask)
        let photo=StrictDryOpeningPhoto(rgb,dry,stream:stream,anchor:anchor,snapshot:snapshot)!
        let mips=photo.levels()!
        precondition(mips.map(\.side)==[320,160,80,40,20,10,5,2,1] &&
                     mips.reduce(0,{$0+$1.rgba.count})==546_120)
        precondition(mips.allSatisfy { mip in stride(from:3,to:mip.rgba.count,by:4).allSatisfy { mip.rgba[$0]==255 } })
        let rgbOnlyReads=await provider.reads()
        precondition(rgbOnlyReads==reads)
        for i in [0,1,2046,2047,1024*1024,mask.count-2,mask.count-1] {
            var invalid=mask;invalid[i]=i%2==0 ? 1:0
            precondition(StrictDryOpeningPhoto(rgb,.init(pair:pair,mask:invalid),stream:stream,anchor:anchor,snapshot:snapshot)==nil)
        }
        var identityRefusals=0
        func refuses(_ accepted:Bool) {precondition(!accepted);identityRefusals+=1}
        refuses(StrictDryOpeningPhoto(rgb,dry,stream:control,anchor:anchor,snapshot:regular.surface) != nil)
        let changedAnchor=GeoAnchor(latitude:68.00008,longitude:-122.49997)!
        refuses(StrictDryOpeningPhoto(rgb,dry,stream:stream,anchor:changedAnchor,snapshot:snapshot) != nil)
        let revision=SurfaceStream.Snapshot(mesh:snapshot.mesh,rgba:snapshot.rgba,level:level,generation:snapshot.generation+1)
        refuses(rgb.matches(stream:stream,anchor:anchor,snapshot:revision))
        let mixed=SurfaceStream.Snapshot(mesh:snapshot.mesh,rgba:snapshot.rgba,level:level,
            generation:snapshot.generation,mixedLevels:level)
        refuses(rgb.matches(stream:stream,anchor:anchor,snapshot:mixed))
        var changedRGB=snapshot.rgba;changedRGB[0] ^= 1
        let tampered=SurfaceStream.Snapshot(mesh:snapshot.mesh,rgba:changedRGB,level:level,generation:snapshot.generation)
        refuses(rgb.matches(stream:stream,anchor:anchor,snapshot:tampered))
        let changedDEM=GroundMesh(count:node,spacing:step,origin:snapshot.mesh.origin,sample:{_ in 129})!
        let otherDEM=SurfaceStream.Snapshot(mesh:changedDEM,rgba:snapshot.rgba,level:level,generation:snapshot.generation)
        refuses(rgb.matches(stream:stream,anchor:anchor,snapshot:otherDEM))
        let words=StrictDryOpeningPhoto.packed(snapshot.mesh)
        var shifted=words;shifted.x=shifted.x.nextUp
        refuses(StrictDryOpeningPhoto.PackedGrid(grid:shifted,pair:pair) != nil)
        let farMesh=GroundMesh(count:129,spacing:20,origin:SIMD2(16_777_216.9,0),sample:{_ in 128})!
        let far=SurfaceStream.Snapshot(mesh:farMesh,rgba:[UInt8](repeating:255,count:129*129*4),level:level,generation:1)
        let farPair=StrictOfflineDryMaterial.Pair(anchor:anchor,snapshot:far)!
        refuses(StrictDryOpeningPhoto.PackedGrid(grid:StrictDryOpeningPhoto.packed(farMesh),pair:farPair) != nil)
        let id=photo.identity
        precondition(id.admits(id,rebased:false,transitioning:false))
        refuses(id.admits(id,rebased:true,transitioning:false))
        refuses(id.admits(id,rebased:false,transitioning:true))
        let reset=StrictDryOpeningPhoto.Identity(stream:id.stream,anchor:id.anchor,generation:id.generation,reset:1,grid:id.grid)
        refuses(id.admits(reset,rebased:false,transitioning:false))
        let same=try await stream.request(at:.zero,base:level,retainOpeningRGB:true)
        precondition(same.openingRGB==nil && same.surface.generation==snapshot.generation)
        let overlay=try SurfaceStream(anchor:anchor,spacing:step,count:node,overlay:{_,_,bytes in (bytes,[])},
                                     source:{await provider.read($0)})
        let overlaid=try await overlay.request(at:.zero,base:level,retainOpeningRGB:true)
        precondition(overlaid.openingRGB==nil && overlaid.surface.rgba==snapshot.rgba)
        let incomplete=SyntheticRGB(missing:true)
        let closed=try SurfaceStream(anchor:anchor,spacing:step,count:node,source:{await incomplete.read($0)})
        do {
            _ = try await closed.request(at:.zero,base:level,retainOpeningRGB:true)
            preconditionFailure("Incomplete RGB was admitted")
        } catch is SurfaceStream.Issue {}
        let edgeAnchor=GeoAnchor(latitude:68,longitude:-122.5)!
        let edge=try SurfaceStream(anchor:edgeAnchor,spacing:step,count:node,source:{await provider.read($0)})
        let edgeResult=try await edge.request(at:.zero,base:level,retainOpeningRGB:true)
        precondition(edgeResult.openingRGB?.areaRGBA(stream:edge,anchor:edgeAnchor,snapshot:edgeResult.surface)==nil)
        let groups=mips.map { LocalDigest.sha256(Data($0.rgba)) }
        let report:[String:Any]=["reads":reads.count,"extraReads":rgbOnlyReads.count-reads.count,"mipBytes":546_120,
            "mipSHA256":groups,"maskRefusals":7,"identityRefusals":identityRefusals,"rendered":false]
        print(String(decoding:try JSONSerialization.data(withJSONObject:report,options:.sortedKeys),as:UTF8.self))
    }
}
