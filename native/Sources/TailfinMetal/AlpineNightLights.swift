// Sealed source VIIRS mosaic admission only: no live endpoint or substituted lamp data.
import Foundation
import TailfinCore

struct AlpineNightLights:Sendable {
    struct Slot:Encodable,Sendable {
        let file:String
        let x,y:Int
    }
    struct Plan:Encodable,Sendable {
        let zoom,left,top:Int
        let origin:[Double],scale:Double
        let slots:[Slot]
    }
    struct Pin:Decodable {
        let file,sha256:String
    }
    private struct Index:Decodable {
        let version:Int
        let revision,upstream:String
        let inputs:[Pin]
    }
    enum Issue:LocalizedError {
        case local
        var errorDescription:String? {"The Alpine night emitter needs nine complete pinned local VIIRS alpha tiles of the same scene revision."}
    }
    static func plan()throws->Plan {
        let ref=SourceAlpineEntry.reference
        guard let p=NightLightMosaic(latitude:ref.x,longitude:ref.y,capture:true)
        else {throw Issue.local}
        let count=1<<p.zoom
        let slots=[1,0,2].flatMap { y in [1,0,2].compactMap { x -> Slot? in
            guard (0..<count).contains(p.top+y) else {return nil}
            let column=((p.left+x)%count+count)%count
            return Slot(file:"\(p.zoom)/\(column)-\(p.top+y).alpha",x:x,y:y)
        }}
        guard slots.count==9 else {throw Issue.local}
        return Plan(zoom:p.zoom,left:p.left,top:p.top,origin:[p.uv.x,p.uv.y],scale:p.scale,slots:slots)
    }
    let plan:Plan
    let bytes:Data
    let hashes:[String]
    init(_ root:URL,revision:String)throws {
        let marker=root.appendingPathComponent("source-revision"),index=root.appendingPathComponent("alpine-night.json")
        let sealed=try HangarFinishes.read(marker,cap:512),json=try HangarFinishes.read(index,cap:16384)
        let manifest=try JSONDecoder().decode(Index.self,from:json)
        let plan=try Self.plan()
        guard String(data:sealed,encoding:.utf8)?.trimmingCharacters(in:.whitespacesAndNewlines)==revision,
              manifest.version==1,manifest.revision==revision,manifest.upstream==AlpineMappedSurface.upstream,
              manifest.inputs.map(\.file)==plan.slots.map(\.file).sorted(),
              manifest.inputs.allSatisfy({$0.sha256.utf8.count==64 && $0.sha256.utf8.allSatisfy{(48...57).contains($0)||(97...102).contains($0)}})
        else {throw Issue.local}
        let pins=Dictionary(uniqueKeysWithValues:manifest.inputs.map {($0.file,$0.sha256)})
        var assembled=Data(repeating:0,count:768*768)
        for tile in plan.slots {
            try Task.checkCancellation()
            let raw=try HangarFinishes.read(root.appendingPathComponent(tile.file),cap:65536)
            guard raw.count==65536,LocalDigest.sha256(raw)==pins[tile.file] else {throw Issue.local}
            for row in 0..<256 {
                let to=(tile.y*256+row)*768+tile.x*256
                assembled.replaceSubrange(to..<(to+256),with:raw[(row*256)..<((row+1)*256)])
            }
        }
        guard try HangarFinishes.read(marker,cap:512)==sealed,
              try HangarFinishes.read(index,cap:16384)==json else {throw Issue.local}
        self.plan=plan;self.bytes=assembled;self.hashes=manifest.inputs.map(\.sha256)
    }

    struct Proof:Encodable {
        let rendered=false,provider=false
        let bytes,tiles:Int
        let centers:[UInt8],lit:[Double]
        let alignedAfterRebase:Bool
    }
    func check()throws->Proof {
        var centers=[UInt8]()
        centers.reserveCapacity(plan.slots.count)
        for slot in plan.slots {
            let row:Int=slot.y*256+128
            let column:Int=slot.x*256+128
            let offset:Int=row*768+column
            let center:UInt8=bytes[offset]
            centers.append(center)
        }
        let point=AlpineMappedSurface.openingFocus()
        var basis=TerrainRenderBasis()
        let before=transform(basis)
        guard let shift=GeoAnchor.originalAlpineAtlas.rebase(at:SIMD2(43_000,-21_000)) else {throw Issue.local}
        basis.shift(shift)
        let after=transform(basis),world=SIMD2<Float>(basis.view(point))
        let uv0=SIMD2<Float>(point)*before.z+SIMD2(before.x,before.y)
        let uv1=world*after.z+SIMD2(after.x,after.y)
        let aligned=hypot(uv0.x-uv1.x,uv0.y-uv1.y)<1e-6
        let values=[-1.001,-1,-0.125,-0.05,0,0.0249,0.025,0.0251,1,Double.nan]
        let lit=values.filter{Self.active($0,landVisible:true,mapValid:true)}
        guard aligned,lit==[-1,-0.125,-0.05,0,0.0249],
              values.allSatisfy({!Self.active($0,landVisible:false,mapValid:true) && !Self.active($0,landVisible:true,mapValid:false)})
        else {throw Issue.local}
        return Proof(bytes:bytes.count,tiles:hashes.count,centers:centers,lit:lit,alignedAfterRebase:aligned)
    }
    func transform(_ basis:TerrainRenderBasis)->SIMD4<Float> {
        let relative=SIMD2(plan.origin[0],plan.origin[1])+basis.origin*plan.scale
        return SIMD4(Float(relative.x),Float(relative.y),Float(plan.scale/basis.scale),1)
    }
    static func active(_ solarY:Double,landVisible:Bool,mapValid:Bool)->Bool {
        solarY.isFinite && (-1..<0.025).contains(solarY) && landVisible && mapValid
    }
}
#if os(macOS)
import Metal

struct AlpineNightTexture {
    let scene:AlpineNightLights,alpha:MTLTexture
    init(_ scene:AlpineNightLights,device:MTLDevice)throws {
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r8Unorm,width:768,height:768,mipmapped:false)
        d.storageMode = .shared; d.usage = .shaderRead
        guard let texture=device.makeTexture(descriptor:d) else {throw AlpineNightLights.Issue.local}
        scene.bytes.withUnsafeBytes {
            texture.replace(region:MTLRegionMake2D(0,0,768,768),mipmapLevel:0,
                withBytes:$0.baseAddress!,bytesPerRow:768)
        }
        self.scene=scene;alpha=texture
    }
}
#endif
