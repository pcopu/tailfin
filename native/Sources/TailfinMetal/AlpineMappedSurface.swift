// Exact local Canvas surface-map inputs for the bounded Alpine source chart.
import Foundation
import TailfinCore

struct AlpineMappedSurface: Sendable {
    enum Issue:LocalizedError {
        case invalid
        var errorDescription:String? {"The Alpine surface map needs a complete hash-pinned local RGBA neighborhood from the admitted scene revision."}
    }
    static let upstream="522c6550e0181cd64bef41434d4a724f6037a105"
    static let bytes=1024*1024*4
    static let maxTiles=25
    struct Slot:Sendable,Encodable,Equatable {let layer:Int;let key:String}
    struct Projection:Sendable {
        let origin:SIMD2<Double>,scale:Double,zoom:Int
        init(_ anchor:GeoAnchor)throws {
            guard SourceAlpineEntry.admits(anchor),let place=anchor.coordinates(at:.zero) else {throw Issue.invalid}
            let norm=1/(40_075_016.685_578_49*cos(place.x*(.pi/180)))
            let zoom=min(12,Int(floor(log2(1/(5500*norm)))))
            guard let origin=anchor.tileFraction(world:.zero,zoom:zoom) else {throw Issue.invalid}
            self.origin=origin;self.scale=norm*Double(1<<zoom);self.zoom=zoom
        }
        func cell(_ focus:SIMD2<Double>,retaining old:SIMD2<Int>?=nil)->SIMD2<Int>? {
            let tile=origin+focus*scale
            guard abs(tile.x)<1e8,tile.y>=0,tile.y<Double(1<<zoom) else {return nil}
            if let old,abs(tile.x-Double(old.x)-0.5)<0.55,abs(tile.y-Double(old.y)-0.5)<0.55 {return old}
            return SIMD2(Int(floor(tile.x)),Int(floor(tile.y)))
        }
        func keys(_ center:SIMD2<Int>)->[Slot] {
            let side=1<<zoom
            func wrap(_ x:Int,_ period:Int)->Int {(x%period+period)%period}
            return [0,-1,1].flatMap { dz in [0,-1,1].compactMap { dx -> Slot? in
                let x=center.x+dx,z=center.y+dz
                guard (0..<side).contains(z) else {return nil}
                return Slot(layer:wrap(x,3)+wrap(z,3)*3,key:"\(zoom)/\(wrap(x,side))-\(z).rgba")
            }}
        }
        func key(_ label:String)->Bool {
            let p=label.split(whereSeparator:{"/-.".contains($0)})
            guard p.count==4,p[3]=="rgba",p[0]==String(zoom),let x=Int(p[1]),let z=Int(p[2]),
                  (0..<(1<<zoom)).contains(x),(0..<(1<<zoom)).contains(z)
            else {return false}
            return label=="\(zoom)/\(x)-\(z).rgba"
        }
        func placement(_ center:SIMD2<Int>,basis:TerrainRenderBasis)->SIMD4<Float> {
            // As in surface-map.ts, subtract the center in Double before
            // storing uniforms. Absolute tile Float32 would quantize shore taps.
            let local=(origin-SIMD2<Double>(center))+basis.origin*scale
            return SIMD4(Float(local.x),Float(local.y),Float(scale/basis.scale),1)
        }
    }
    static func focus(point:SIMD2<Double>,altitude:Double,forward:SIMD2<Double>,lens:SIMD2<Double>?)->SIMD2<Double> {
        let look=forward/max(0.68,hypot(forward.x,forward.y))
        return lens ?? (point+look*min(altitude*0.96,8_000))
    }
    static func openingFocus()->SIMD2<Double> {
        focus(point:SourceAlpineEntry.start,altitude:SourceAlpineEntry.altitude,
              forward:SIMD2(-sin(SourceAlpineEntry.yaw),-cos(SourceAlpineEntry.yaw)),lens:nil)
    }
    struct Pin:Decodable,Encodable,Sendable {let tile,sha256:String}
    private struct Index:Decodable {
        let version:Int
        let upstream,revision:String
        let inputs:[Pin]
        let retainKnownOverlap:Bool?
    }
    struct Plan:Encodable {
        let zoom:Int;let origin,focus:[Double];let center:[Int];let scale:Double;let slots:[Slot]
        let optionalOverlapKeys:[String]?
    }
    let projection:Projection,files:[Pin]
    let retainKnownOverlap:Bool
    private let root:URL,revisionFile:URL,indexFile:URL,seal:Data,revisionBytes:Data
    private static func digest(_ value:String)->Bool {value.utf8.count==64 && value.utf8.allSatisfy {(48...57).contains($0)||(97...102).contains($0)}}
    static func plan(wide:Bool=false)throws->Plan {
        let p=try Projection(.originalAlpineAtlas),f=openingFocus()
        guard let c=p.cell(f) else {throw Issue.invalid}
        let slots=p.keys(c)
        var overlap:[String]?
        if wide {
            let nearby=(-1...1).flatMap { dz in (-1...1).flatMap { dx in p.keys(SIMD2(c.x+dx,c.y+dz)).map(\.key) }}
            let all=Set(nearby)
            let initial=Set(slots.map(\.key))
            guard all.count==maxTiles,initial.count==9 else {throw Issue.invalid}
            overlap=all.subtracting(initial).sorted()
        }
        return Plan(zoom:p.zoom,origin:[p.origin.x,p.origin.y],focus:[f.x,f.y],center:[c.x,c.y],scale:p.scale,
            slots:slots,optionalOverlapKeys:overlap)
    }
    init(_ root:URL,revision:String)throws {
        let revisionFile=root.appendingPathComponent("source-revision"),indexFile=root.appendingPathComponent("alpine-surface.json")
        let marker=try HangarFinishes.read(revisionFile,cap:512),seal=try HangarFinishes.read(indexFile,cap:16_384)
        let info=try JSONDecoder().decode(Index.self,from:seal),projection=try Projection(.originalAlpineAtlas)
        guard String(data:marker,encoding:.utf8)?.trimmingCharacters(in:.whitespacesAndNewlines)==revision,
              info.version==1,info.upstream==Self.upstream,info.revision==revision,
              (9...Self.maxTiles).contains(info.inputs.count),
              info.inputs.map(\.tile)==Array(Set(info.inputs.map(\.tile))).sorted(),
              info.inputs.allSatisfy({projection.key($0.tile) && Self.digest($0.sha256)}),
              let c=projection.cell(Self.openingFocus()) else {throw Issue.invalid}
        let expected=Set(projection.keys(c).map(\.key))
        guard expected.count==9,expected.isSubset(of:Set(info.inputs.map(\.tile))) else {throw Issue.invalid}
        self.root=root;self.revisionFile=revisionFile;self.indexFile=indexFile
        self.seal=seal;self.revisionBytes=marker;self.files=info.inputs;self.projection=projection
        retainKnownOverlap=info.retainKnownOverlap==true
    }
    func validate()throws {
        guard try HangarFinishes.read(revisionFile,cap:512)==revisionBytes,
              try HangarFinishes.read(indexFile,cap:16_384)==seal else {throw Issue.invalid}
    }
    func read(_ pin:Pin)throws->Data {
        try Task.checkCancellation()
        let bytes=try HangarFinishes.read(root.appendingPathComponent(pin.tile),cap:Self.bytes)
        guard bytes.count==Self.bytes,LocalDigest.sha256(bytes)==pin.sha256,
              bytes.withUnsafeBytes({(raw:UnsafeRawBufferPointer) in stride(from:3,to:Self.bytes,by:4).allSatisfy{raw[$0]>=16}})
        else {throw Issue.invalid}
        return bytes
    }
    static func admits(land:Bool,localOcean:Bool,reflection:Bool,harbor:Bool)->Bool {
        land && !localOcean && !reflection && !harbor
    }
    struct Proof:Encodable {
        let rendered=false,provider=false
        let bytes,tiles,wetTiles,admittedOptions:Int
        let covered,edgeRefused,rebase,heldSmallCrossing:Bool
    }
    func check()throws->Proof {
        var wet=0
        for pin in files {if SurfaceMaskRaster.originalHarborWetTile(try read(pin))==true {wet+=1}}
        try validate()
        let point=Self.openingFocus()
        var basis=TerrainRenderBasis()
        guard let admitted=active(point,old:nil,basis:basis),
              let shift=GeoAnchor.originalAlpineAtlas.rebase(at:SIMD2(42_000,-20_000))
        else {throw Issue.invalid}
        let center=admitted.center
        let edge=(SIMD2<Double>(center)+SIMD2(1.02,0.5)-projection.origin)/projection.scale
        let held=active(edge,old:center,basis:basis)
        basis.shift(shift)
        let rebased=active(point,old:center,basis:basis)
        let oldUV=SIMD2<Float>(point)*admitted.placement.z+SIMD2(admitted.placement.x,admitted.placement.y)
        let newUV=rebased.map {SIMD2<Float>(basis.view(point))*$0.placement.z+SIMD2($0.placement.x,$0.placement.y)}
        let matches=rebased?.layers==admitted.layers && newUV.map {hypot($0.x-oldUV.x,$0.y-oldUV.y)<2e-6}==true
        let clear=active(point+SIMD2(82_000,21_000),old:center,basis:basis)==nil
        let accepted=(0..<16).filter{Self.admits(land:$0&1 != 0,localOcean:$0&2 != 0,
            reflection:$0&4 != 0,harbor:$0&8 != 0)}
        guard matches,clear,held?.center==center,held?.layers==admitted.layers,accepted==[1] else {throw Issue.invalid}
        return Proof(bytes:files.count*Self.bytes,tiles:files.count,wetTiles:wet,admittedOptions:accepted.count,
            covered:true,edgeRefused:clear,rebase:matches,heldSmallCrossing:true)
    }
    struct Overlap:Encodable {
        struct Row:Encodable {
            let focus:[Double],center:[Int],keys:[String?]
        }
        let rendered=false,provider=false
        let rebased:Bool,retainsKnownOverlap:Bool
        let rows:[Row]
    }
    func retainedCenter(_ focus:SIMD2<Double>,previous:SIMD2<Int>?,admitted:Active?)->SIMD2<Int>? {
        retainKnownOverlap ? projection.cell(focus,retaining:previous):admitted?.center
    }
    func checkOverlap()throws->Overlap {
        for file in files {_ = try read(file)}
        try validate()
        let nominal=Self.openingFocus()
        guard let origin=projection.cell(nominal),
              let shift=GeoAnchor.originalAlpineAtlas.rebase(at:SIMD2(42_000,-20_000))
        else {throw Issue.invalid}
        let offsets:[SIMD2<Double>]=[.init(0.5,0.5),.init(1.04,0.5),.init(1.06,0.5),.init(1.5,1.5),
            .init(2.5,1.5),.init(3.5,1.5),.init(4.04,1.5),.init(2.98,1.5),.init(2.94,1.5),.init(0.5,0.5)]
        var basis=TerrainRenderBasis();basis.shift(shift)
        var old:SIMD2<Int>?,rows=[Overlap.Row]()
        for offset in offsets {
            let focus=(SIMD2<Double>(origin)+offset-projection.origin)/projection.scale
            let before=active(focus,old:old,basis:TerrainRenderBasis())
            let rebased=active(basis.source(basis.view(focus)),old:old,basis:basis)
            guard before?.center==rebased?.center,before?.layers==rebased?.layers,
                  let center=projection.cell(focus,retaining:old)
            else {throw Issue.invalid}
            if let before,let rebased {
                let a=SIMD2<Float>(focus)*before.placement.z+SIMD2(before.placement.x,before.placement.y)
                let b=SIMD2<Float>(basis.view(focus))*rebased.placement.z+SIMD2(rebased.placement.x,rebased.placement.y)
                guard hypot(a.x-b.x,a.y-b.y)<2e-6 else {throw Issue.invalid}
            }
            let keys:[String?]=(before?.layers ?? [Int32](repeating:-1,count:9)).map {
                $0>=0 ? files[Int($0)].tile:nil
            }
            rows.append(.init(focus:[focus.x,focus.y],center:[center.x,center.y],keys:keys))
            old=retainedCenter(focus,previous:old,admitted:before)
        }
        return Overlap(rebased:true,retainsKnownOverlap:retainKnownOverlap,rows:rows)
    }

    struct Active {
        let placement:SIMD4<Float>,center:SIMD2<Int>,layers:[Int32]
    }
    func active(_ focus:SIMD2<Double>,old:SIMD2<Int>?,basis:TerrainRenderBasis)->Active? {
        guard let center=projection.cell(focus,retaining:old) else {return nil}
        let slots=projection.keys(center)
        guard slots.count==9 else {return nil}
        var ids=[Int32](repeating:-1,count:9)
        for slot in slots {
            guard let found=files.firstIndex(where:{$0.tile==slot.key}) else {
                if !retainKnownOverlap {return nil}
                continue
            }
            ids[slot.layer]=Int32(found)
        }
        guard ids.contains(where:{$0>=0}) else {return nil}
        return Active(placement:projection.placement(center,basis:basis),center:center,layers:ids)
    }
}
#if os(macOS)
import Metal

struct AlpineMappedSurfaceTexture {
    let shelf:AlpineMappedSurface,texture:MTLTexture
    init(_ shelf:AlpineMappedSurface,device:MTLDevice)throws {
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:1024,height:1024,mipmapped:true)
        d.textureType = .type2DArray;d.arrayLength=shelf.files.count;d.storageMode = .shared;d.usage = .shaderRead
        guard let texture=device.makeTexture(descriptor:d),let queue=device.makeCommandQueue(),
              let command=queue.makeCommandBuffer(),let blit=command.makeBlitCommandEncoder()
        else {throw AlpineMappedSurface.Issue.invalid}
        try shelf.validate()
        for (layer,pin) in shelf.files.enumerated() {
            let raw=try shelf.read(pin)
            raw.withUnsafeBytes {
                texture.replace(region:MTLRegionMake2D(0,0,1024,1024),mipmapLevel:0,slice:layer,
                                withBytes:$0.baseAddress!,bytesPerRow:4096,bytesPerImage:raw.count)
            }
        }
        try shelf.validate()
        blit.generateMipmaps(for:texture);blit.endEncoding();command.commit();command.waitUntilCompleted()
        guard command.status == .completed else {throw AlpineMappedSurface.Issue.invalid}
        self.shelf=shelf;self.texture=texture
    }
    struct Uniform {
        var transform:SIMD4<Float>,ring:SIMD4<Int32>,first:SIMD4<Int32>,second:SIMD4<Int32>,third:SIMD4<Int32>
        init(_ active:AlpineMappedSurface.Active?) {
            guard let active else {transform = .zero;ring = .zero;first = .zero;second = .zero;third = .zero;return}
            let a=active.layers
            transform=active.placement
            ring=SIMD4(Int32(active.center.x%3)+6,Int32(active.center.y%3)+6,0,0)
            first=SIMD4(a[0],a[1],a[2],a[3]);second=SIMD4(a[4],a[5],a[6],a[7]);third=SIMD4(a[8],0,0,0)
        }
    }
}
#endif
