import Foundation
import TailfinCore

@main struct DryFixture {
    static func main()throws {
        let dir=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let manifest=dir.appendingPathComponent("dry-land.json"),maskFile=dir.appendingPathComponent("dry-land.rg8")
        let anchor=GeoAnchor(latitude:2,longitude:179.999)!
        let otherAnchor=GeoAnchor(latitude:2,longitude:179.998)!
        let n=129,spacing=25.0,origin=SIMD2<Double>(-1600,-1600)
        let mesh=GroundMesh(count:n,spacing:spacing,origin:origin) {44+$0.x/12+$0.y/29}!
        let moved=GroundMesh(count:n,spacing:spacing,origin:origin+SIMD2(25,0)) {44+$0.x/12+$0.y/29}!
        let changed=GroundMesh(count:n,spacing:spacing,origin:origin) {45+$0.x/12+$0.y/29}!
        let photo=(0..<(n*n)).flatMap { i->[UInt8] in [UInt8(i%255),150,40,255] }
        var altered=photo;altered[7]=0
        let tier=SurfaceStream.Level(dem:7,color:8),higher=SurfaceStream.Level(dem:8,color:8)
        func shot(_ m:GroundMesh,_ rgba:[UInt8],_ level:SurfaceStream.Level?=nil,_ mixed:SurfaceStream.Level?=nil)->SurfaceStream.Snapshot {
            .init(mesh:m,rgba:rgba,level:level ?? tier,generation:1,mixedLevels:mixed)
        }
        let current=shot(mesh,photo)
        let pair=StrictOfflineDryMaterial.Pair(anchor:anchor,snapshot:current)!
        let side=StrictOfflineDryMaterial.dimension
        var valid=Data(repeating:0,count:2*side*side)
        for j in 5...8 {for i in 8...12 {valid[(j*side+i)*2+1]=255}}
        valid[(9*side+11)*2]=255;valid[(9*side+11)*2+1]=255
        let d: [String:Any]=[
            "version":1,"width":side,"height":side,"scope":StrictOfflineDryMaterial.scope,
            "columns":pair.columns,"spacing":pair.spacing,"origin":pair.origin,"chart":pair.chart,
            "demZoom":pair.demZoom,"imageryZoom":pair.imageryZoom,
            "heightSHA256":pair.heightSHA256,"rgbaSHA256":pair.rgbaSHA256,
            "maskSHA256":LocalDigest.sha256(valid)
        ]
        func write(_ properties:[String:Any]=[:],_ alternatives:Data?=nil,repin:Bool=false)throws {
            let bytes=alternatives ?? valid
            var next=d
            if repin {next["maskSHA256"]=LocalDigest.sha256(bytes)}
            for (k,v) in properties {next[k]=v}
            try JSONSerialization.data(withJSONObject:next,options:[.sortedKeys]).write(to:manifest)
            try bytes.write(to:maskFile)
        }
        func load(_ a:GeoAnchor?=nil,_ s:SurfaceStream.Snapshot?=nil,_ at:URL?=nil)->StrictOfflineDryMaterial? {
            StrictOfflineDryMaterial.load(at ?? dir,anchor:a ?? anchor,snapshot:s ?? current)
        }
        var refused=0
        func no(_ candidate:StrictOfflineDryMaterial?) { precondition(candidate==nil);refused+=1 }
        no(load()) // No supplement at all.
        try write()
        let before=try Data(contentsOf:manifest),maskBefore=try Data(contentsOf:maskFile)
        let positive=load()!
        precondition(positive.mask==valid && positive.pair.matchesGrid(anchor:anchor,mesh:mesh))
        precondition(!positive.pair.matchesGrid(anchor:otherAnchor,mesh:mesh))
        precondition(!positive.pair.matchesGrid(anchor:anchor,mesh:moved))
        let after=try Data(contentsOf:manifest),maskAfter=try Data(contentsOf:maskFile)
        precondition(before==after && maskBefore==maskAfter)
        no(load(otherAnchor))
        no(load(anchor,shot(moved,photo)))
        no(load(anchor,shot(changed,photo)))
        no(load(anchor,shot(mesh,altered)))
        no(load(anchor,shot(mesh,photo,higher)))
        no(load(anchor,shot(mesh,photo,tier,higher)))
        let bad:[[String:Any]]=[["scope":"fake-classifier"],["width":1023],["height":1025],["columns":257],
            ["origin":[0,0]],["spacing":12.5],["chart":[0,0,0,0]],["extra":"unexpected"],["version":2],
            ["rgbaSHA256":"bad"],["heightSHA256":"bad"],["maskSHA256":"bad"]]
        for field in bad {try write(field);no(load())}
        var invalid=valid;invalid[2]=24 // Unknown cannot carry a nonzero water vote.
        try write([:],invalid,repin:true);no(load())
        invalid=valid;invalid[3]=127 // Only full class validity is represented.
        try write([:],invalid,repin:true);no(load())
        try write([:],Data(valid.dropLast()),repin:true);no(load())
        var allWet=Data(repeating:0,count:valid.count);allWet[0]=255;allWet[1]=255
        try write([:],allWet,repin:true);no(load())
        try write([:],Data(repeating:0,count:valid.count),repin:true);no(load())
        try write()
        try FileManager.default.removeItem(at:maskFile)
        no(load())
        let target=dir.appendingPathComponent("outside.rg8")
        try valid.write(to:target)
        try FileManager.default.createSymbolicLink(at:maskFile,withDestinationURL:target)
        no(load())
        try FileManager.default.removeItem(at:maskFile)
        try write()
        let savedManifest=dir.appendingPathComponent("saved.json")
        try FileManager.default.moveItem(at:manifest,to:savedManifest)
        try FileManager.default.createSymbolicLink(at:manifest,withDestinationURL:savedManifest)
        no(load())
        try FileManager.default.removeItem(at:manifest)
        try write()
        let alias=dir.appendingPathComponent("alias")
        try FileManager.default.createSymbolicLink(at:alias,withDestinationURL:dir)
        no(load(nil,nil,alias))
        var admits=0
        for q in 0..<64 {
            let on=(0..<6).map {q&(1<<$0) != 0}
            let accepted=StrictOfflineDryMaterial.admitsDraw(strictHDR:on[0],actualHDR:on[1],visible:on[2],
                blend:on[3],sameResources:on[4],sameGrid:on[5])
            precondition(accepted==(q==55))
            if accepted {admits+=1}
        }
        let eye=SIMD3<Double>(340,1600,-150)
        let sky=AircraftEnvironment.Radiance(weather:.skyClear,enabled:false,effects:true,cockpit:false,coverage:0,
            camera:eye,elevation:24,azimuth:254,elapsed:0,wind:.zero).sky
        func aired(_ e:SIMD3<Double>,_ strength:Double?=nil,_ dip:Double?=nil,_ colors:SIMD3<Double>?=nil)->SkyRadiance.Input {
            .init(camera:e,sun:sky.sun,sunColor:sky.sunColor,zenith:sky.zenith,mid:colors ?? sky.mid,
                horizon:sky.horizon,warm:sky.warm,cloudTop:sky.cloudTop,cloudBase:sky.cloudBase,
                elapsed:sky.elapsed,dip:dip ?? sky.dip,cover:sky.cover,storm:sky.storm,visibility:sky.visibility,
                cirrus:sky.cirrus,aerial:strength ?? sky.aerial,wind:sky.wind)
        }
        var hazeArms=0
        for q in 0..<16 {
            let flags=(0..<4).map {q&(1<<$0) != 0}
            let ok=StrictOfflineDryMaterial.admitsAerial(dry:flags[0],hdr:flags[1],globalAerial:flags[2],
                eye:eye,sky:flags[3] ? sky:nil)
            precondition(ok==(q==11))
            if ok {hazeArms+=1}
        }
        let badAerial=[aired(eye + SIMD3<Double>(1,0,0)),aired(eye,-1),aired(eye,.infinity),
            aired(eye,nil,.nan),aired(eye,nil,nil,SIMD3(Double.greatestFiniteMagnitude,0,0))]
        for bad in badAerial {
            precondition(!StrictOfflineDryMaterial.admitsAerial(dry:true,hdr:true,globalAerial:false,eye:eye,sky:bad))
        }
        print("{\"exactSyntheticPair\":true,\"preservesInputFiles\":true,\"unsafeOrIncompatibleRefused\":\(refused),\"drawArms\":64,\"admitted\":\(admits),\"aerialArms\":16,\"aerialAdmitted\":\(hazeArms),\"aerialInputRefusals\":\(badAerial.count),\"rendered\":false}")
    }
}
