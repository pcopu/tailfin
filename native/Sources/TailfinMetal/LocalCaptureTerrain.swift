import Foundation
import TailfinCore

/// Explicit immutable archive for one take. No requests, fallback tiles, or
/// writes: actual coverage is checked before any renderer/export starts.
enum LocalCaptureTerrain {
    struct Config:Decodable {let far,mid:[Double];let focus,cityFocus:[Double]?}
    struct Stamp:Equatable {
        let url:URL,size:UInt64,inode:UInt64,date:Date
        init(_ url:URL)throws {
            let info=try FileManager.default.attributesOfItem(atPath:url.path)
            guard url.resolvingSymlinksInPath().path==url.path,info[.type] as? FileAttributeType == .typeRegular,
                  let size=(info[.size] as? NSNumber)?.uint64Value,
                  let inode=(info[.systemFileNumber] as? NSNumber)?.uint64Value,
                  let date=info[.modificationDate] as? Date else {throw ShowcasePlan.Issue.detail}
            self.url=url;self.size=size;self.inode=inode;self.date=date
        }
    }
    struct Result {
        let rings:TerrainCascade,source:RollingAtlasSource,plan:CaptureTerrainPlan,anchor:GeoAnchor
        let epoch:CaptureTerrainEpoch,token:UInt64,stamps:[Stamp]
        let cityFocus:SIMD2<Double>?,cityShadowFocus:SIMD3<Double>?
        func ensure()async throws {
            try await epoch.ensure(token)
            for stamp in stamps where try Stamp(stamp.url) != stamp {throw RollingAtlasSource.Issue.stale}
        }
    }
    static func captureFocus(_ directory:URL)throws->SIMD2<Double> {
        let config=try JSONDecoder().decode(Config.self,from:HangarFinishes.read(
            directory.standardizedFileURL.appendingPathComponent("capture.json"),cap:4096))
        guard let focus=config.focus,focus.count==2,focus.allSatisfy(\.isFinite) else {throw ShowcasePlan.Issue.detail}
        return SIMD2(focus[0],focus[1])
    }
    static func prepare(_ directory:URL,anchor:GeoAnchor,span:Double,subject:SIMD2<Double>,
                        epoch:CaptureTerrainEpoch,token:UInt64,sourceCityShadowFocus:Bool=false)async throws->Result {
        let root=directory.standardizedFileURL
        let metadata=root.appendingPathComponent("capture.json")
        let metadataStamp=try sourceCityShadowFocus ? Stamp(metadata):nil
        let config=try JSONDecoder().decode(Config.self,from:HangarFinishes.read(metadata,cap:4096))
        guard config.far.count==2,config.mid.count==2 else {throw ShowcasePlan.Issue.detail}
        let plan=try CaptureTerrainPlan(anchor:anchor,span:span,
           far:SIMD2(config.far[0],config.far[1]),mid:SIMD2(config.mid[0],config.mid[1]),target:subject)
        try await checkTiles(root,plan:plan,epoch:epoch,token:token)
        let atlas=try RollingAtlasSource(root.appendingPathComponent("atlases",isDirectory:true))
        let cityFocus:SIMD2<Double>?
        if let focus=config.cityFocus {
            guard focus.count==2,focus.allSatisfy(\.isFinite) else {throw ShowcasePlan.Issue.detail}
            cityFocus=SIMD2(focus[0],focus[1])
        } else {cityFocus=nil}
        let shadowLayout:(tier:Int,uv:SIMD2<Double>)? = sourceCityShadowFocus ? cityFocus.flatMap { point in
            plan.windows.indices.reversed().compactMap { tier in
                TerrainPackedDEM.cityFocusUV(point,window:plan.windows[tier],tier:tier).map {(tier,$0)}
            }.first
        }:nil
        var shadowFocus:SIMD3<Double>?
        var rings=[TerrainCascade.Ring](),stamps=metadataStamp.map {[$0]} ?? []
        for i in 0..<3 {
            try await epoch.ensure(token)
            let window=plan.windows[i],key=try RollingAtlasSource.Key(captureTier:i,window:window,level:plan.levels[i])
            let file=atlas.root.appendingPathComponent(key.demFilename),size=TerrainPackedDEM.sizes[i]
            let pair=try [file,atlas.root.appendingPathComponent(key.filename)].map(Stamp.init)
            let dem=try HangarFinishes.read(file,cap:size*size*4)
            guard dem.count==size*size*4 else {throw ShowcasePlan.Issue.detail}
            if let shadowLayout,shadowLayout.tier==i,let cityFocus {
                let h=try TerrainPackedDEM.cityFocusHeight(dem,tier:i,span:window.span,uv:shadowLayout.uv)
                shadowFocus=SIMD3(cityFocus.x,h,cityFocus.y)
            }
            let rgba=try atlas.read(key)
            let count=i==0 ? 221:i==1 ? 129:(window.span<=12000 ? 33:65)
            let step=window.span/Double(count-1)
            let mesh=dem.withUnsafeBytes { raw in
                GroundMesh(count:count,spacing:step,origin:window.origin) {p in
                    let uv=(p-window.origin)/window.span
                    let u=Int(min(Double(size-1),max(0,(uv.x*Double(size-1)).rounded())))
                    let v=Int(min(Double(size-1),max(0,(uv.y*Double(size-1)).rounded())))
                    let h=Float(bitPattern:UInt32(littleEndian:raw.loadUnaligned(fromByteOffset:(v*size+u)*4,as:UInt32.self)))
                    return (-12000...12000).contains(h) ? Double(h):nil
                }
            }
            guard let mesh else {throw ShowcasePlan.Issue.detail}
            // Validate all elevation cells (not only the coarse pose grid).
            try dem.withUnsafeBytes {raw in
                for j in 0..<(size*size) {
                    if j%32768==0 {try Task.checkCancellation()}
                    let h=Float(bitPattern:UInt32(littleEndian:raw.loadUnaligned(fromByteOffset:j*4,as:UInt32.self)))
                    guard (-12000...12000).contains(h) else {throw ShowcasePlan.Issue.detail}
                }
            }
            let colorSide=i==0 ? TerrainBaseAtlas.side:TerrainFineAtlas.side
            var preview=[UInt8](repeating:255,count:count*count*4)
            for z in 0..<count {for x in 0..<count {
                let pixel=(z*(colorSide-1)/(count-1)*colorSide+x*(colorSide-1)/(count-1))*4
                for c in 0..<3 {preview[(z*count+x)*4+c]=rgba[pixel+c]}
            }}
            guard let ring=TerrainCascade.Ring(.init(mesh:mesh,rgba:preview,level:key.level,generation:1))
            else {throw ShowcasePlan.Issue.detail}
            for stamp in pair where try Stamp(stamp.url) != stamp {throw RollingAtlasSource.Issue.stale}
            stamps.append(contentsOf:pair)
            rings.append(ring)
        }
        let complete=try TerrainCascade(far:rings[0],mid:rings[1],detail:rings[2])
        let keyed=try RollingAtlasSource.keys(complete,captureSpan:span)
        for (index,key) in keyed.enumerated() {
            guard key.filename == (try RollingAtlasSource.Key(captureTier:index,window:plan.windows[index],level:plan.levels[index])).filename
            else {throw ShowcasePlan.Issue.detail}
        }
        let result=Result(rings:complete,source:atlas,plan:plan,anchor:anchor,epoch:epoch,token:token,stamps:stamps,cityFocus:cityFocus,cityShadowFocus:shadowFocus)
        try await result.ensure()
        return result
    }
    static func checkTiles(_ root:URL,plan:CaptureTerrainPlan,epoch:CaptureTerrainEpoch,token:UInt64)async throws {
        for (layer,tiles) in [("elevation",plan.dem),("imagery",plan.imagery)] {
            for a in tiles {
                try await epoch.ensure(token)
                let path=root.appendingPathComponent("tiles").appendingPathComponent(layer)
                    .appendingPathComponent(String(a.zoom)).appendingPathComponent("\(a.x)-\(a.y).rgb")
                let n=TerrainSourceCascade.rgbBytes
                guard try HangarFinishes.read(path,cap:n).count==n else {throw ShowcasePlan.Issue.detail}
            }
        }
        try await epoch.ensure(token)
    }
}
