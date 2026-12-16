import Foundation
import TailfinCore

/// Samples previously authorized Mapzen z11 DEM texels, not upscaled 257-grid heights.
/// This bounded frozen renderer experiment never changes paired imagery/alpha,
/// flight heights, receiver profiles, rolling selection, or coverage.
struct SceneryFineTerrain:Sendable {
    static let coarse=256,subdivision=3,side=769
    static let tileSHA256="7658272b94d9e829ce696c14abd731b860872afa90a19904d7f07f844d6d2624"
    static let cut=38.0,full=90.0,measurable=1.5
    let values:[SIMD4<Float>]
    let indices:[UInt32]
    let evidence:Evidence

    struct Evidence:Encodable,Sendable {
        let scope="interior-elevated-z11-source-geometry"
        let demZoom=11
        let sourceTileSHA256=SceneryFineTerrain.tileSHA256
        let sampleGrid=SceneryFineTerrain.side
        let spacingMetres=85.9375/3
        let minimumHeightMetres=SceneryFineTerrain.cut
        let unchangedCoarseKnots=257*257
        let supportedExtentChanged=false,imageryChanged=false,waterMaskChanged=false
        let baseHeightSHA256:String
        let sourceHeightSHA256:String
        let renderedGeometrySHA256:String
        let refinedCells,stitchedCells,changedSamples,triangles:Int
        let maximumLiftOrCutMetres:Double
    }

    static func read(world:URL,anchor:GeoAnchor,pair:SurfaceStream.Snapshot)throws->Self {
        let refused=FramedCapture.Issue("Fine terrain requires the exact frozen z11 classified surface and all sixteen admitted original local DEM files.")
        guard PairedWaterSunMetal.admits(pair),pair.buildings.isEmpty,
              anchor.center==SIMD2<Double>.zero else {throw refused}
        let root=world.standardizedFileURL.resolvingSymlinksInPath()
        var buffer=Data();buffer.reserveCapacity(16*TerrainSourceCascade.rgbBytes)
        var tiles=[EarthElevation.Key:TerrariumTile]()
        for j in 488...491 {for i in 1095...1098 {
            try Task.checkCancellation()
            let file=root.appendingPathComponent("elevation/11/\(i)-\(j).rgb")
            let attrs=try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard file.resolvingSymlinksInPath().path==file.path,attrs.isSymbolicLink != true,
                  attrs.isRegularFile==true,attrs.fileSize==TerrainSourceCascade.rgbBytes else {throw refused}
            let data=try readTile(file)
            guard data.count==TerrainSourceCascade.rgbBytes,
                  let tile=TerrariumTile(rgb:Array(data),stride:3) else {throw refused}
            tiles[.init(x:i,y:j)]=tile
            buffer.append(data)
        }}
        guard LocalDigest.sha256(buffer)==tileSHA256,let terra=EarthElevation(zoom:11,tiles:tiles) else {throw refused}
        let old=pair.mesh,n=old.count
        var raw=[Float](); raw.reserveCapacity(side*side)
        func knots(_ i:Int)->Double {Double(i/subdivision)+Double(i%subdivision)/Double(subdivision)}
        for j in 0..<side {
            try Task.checkCancellation()
            for i in 0..<side {
                let x=knots(i),z=knots(j)
                guard let h=terra.height(world:old.origin+SIMD2(x,z)*old.spacing,anchor:anchor),
                      h.isFinite,(-200...4000).contains(h) else {throw refused}
                let f=Float(h)
                if i.isMultiple(of:subdivision) && j.isMultiple(of:subdivision) {
                    guard f==old.heights[j/subdivision*n+i/subdivision] else {throw refused}
                }
                raw.append(f)
            }
        }
        func triangle(_ h:[Double],_ x:Double,_ y:Double)->Double {
            y<=x ? h[0]+(h[1]-h[0])*x+(h[3]-h[1])*y
                 : h[0]+(h[3]-h[2])*x+(h[2]-h[0])*y
        }
        func corners(_ i:Int,_ j:Int)->[Int] {let a=j*n+i;return [a,a+1,a+n,a+n+1]}
        var refine=[Bool](repeating:false,count:coarse*coarse)
        for j in 1..<coarse-1 {
            try Task.checkCancellation()
            for i in 1..<coarse-1 {
                let ks=corners(i,j)
                guard ks.allSatisfy({Double(old.heights[$0])>=cut && pair.rgba[$0*4+3]==255}) else {continue}
                let h=ks.map {Double(old.heights[$0])}
                refine[j*coarse+i]=(0...subdivision).contains { dy in
                    (0...subdivision).contains { dx in
                        let from=Double(raw[(j*subdivision+dy)*side+i*subdivision+dx])
                        let to=triangle(h,knots(dx),knots(dy))
                        let w=max(0,min(1,(min(from,to)-cut)/(full-cut)))
                        return abs(from-to)*w*w*(3-2*w)>measurable
                    }
                }
            }
        }
        func selected(_ i:Int,_ j:Int)->Bool {
            (0..<coarse).contains(i) && (0..<coarse).contains(j) && refine[j*coarse+i]
        }
        func lifting(_ i:Int,_ j:Int)->Bool {
            let x=i/subdivision,y=j/subdivision
            if i.isMultiple(of:subdivision) && j.isMultiple(of:subdivision) {return false}
            guard selected(x,y) else {return false}
            if i.isMultiple(of:subdivision) {return selected(x-1,y)}
            if j.isMultiple(of:subdivision) {return selected(x,y-1)}
            return true
        }
        var values=[SIMD4<Float>]();values.reserveCapacity(raw.count)
        var changed=0,maxChange=0.0
        for j in 0..<side {
            try Task.checkCancellation()
            let cz=min(j/subdivision,coarse-1),v=knots(j)-Double(cz)
            for i in 0..<side {
                let cx=min(i/subdivision,coarse-1),u=knots(i)-Double(cx)
                let h=corners(cx,cz).map {Double(old.heights[$0])}
                let previous=triangle(h,u,v)
                let candidate=Double(raw[j*side+i])
                let t=lifting(i,j) ? max(0,min(1,(min(candidate,previous)-cut)/(full-cut))) : 0
                let extra=(candidate-previous)*t*t*(3-2*t)
                if Float(previous+extra) != Float(previous) {changed+=1;maxChange=max(maxChange,abs(extra))}
                // Existing world vertices interpolate max(height,0) *before* applying
                // curvature. Hold a coarse-only subdivided site's exact plane,
                // including negative coastline and quadratic curvature, at the weld.
                let correct=(u*(1-u)+v*(1-v))*old.spacing*old.spacing/(2*6_371_000)
                let geometric=extra==0 ? triangle(h.map {max($0,0)},u,v)-correct : previous+extra
                let coast=extra != 0 ? 1 : triangle(h.map {
                    let t=max(0,min(1,($0+1)/2));return t*t*(3-2*t)
                },u,v)
                values.append(SIMD4(Float(previous+extra),Float(geometric),Float(coast),0))
            }
        }

        var index=[UInt32]();index.reserveCapacity(coarse*coarse*6*2)
        func point(_ i:Int,_ j:Int)->UInt32 {UInt32(j*side+i)}
        func quad(_ x:Int,_ z:Int,_ step:Int) {
            let a=point(x,z),b=point(x+step,z),c=point(x,z+step),d=point(x+step,z+step)
            index.append(contentsOf:[a,b,d,a,d,c])
        }
        var refined=0,stitched=0
        for j in 0..<coarse {
            try Task.checkCancellation()
            for i in 0..<coarse {
                let x=i*subdivision,z=j*subdivision,k=subdivision
                if selected(i,j) {
                    for dy in 0..<k {for dx in 0..<k {quad(x+dx,z+dy,1)}}
                    refined+=1
                    continue
                }
                let north=selected(i,j-1),east=selected(i+1,j)
                let south=selected(i,j+1),west=selected(i-1,j)
                guard north || east || south || west else {quad(x,z,k);continue}
                // A split edge cannot leave a T-junction. This fan center
                // lies on the a→d diagonal; each emitted triangle is within
                // one old triangle, preserving the exact coarse surface.
                let middle=point(x+1,z+1)
                var boundary=[point(x,z)]
                if north {for t in 1..<k {boundary.append(point(x+t,z))}}
                boundary.append(point(x+k,z))
                if east {for t in 1..<k {boundary.append(point(x+k,z+t))}}
                boundary.append(point(x+k,z+k))
                if south {for t in 1..<k {boundary.append(point(x+k-t,z+k))}}
                boundary.append(point(x,z+k))
                if west {for t in 1..<k {boundary.append(point(x,z+k-t))}}
                for t in boundary.indices {
                    index.append(contentsOf:[middle,boundary[t],boundary[(t+1)%boundary.count]])
                }
                stitched+=1
            }
        }
        guard refined>0,changed>0,indicesValid(index,vertices:values.count) else {throw refused}
        let sourceHash=raw.withUnsafeBytes {LocalDigest.sha256(Data($0))}
        var encoded=values.withUnsafeBytes {Data($0)}
        index.withUnsafeBytes {encoded.append(contentsOf:$0)}
        let evidence=Evidence(baseHeightSHA256:FramedMotion.heightDigest,sourceHeightSHA256:sourceHash,
            renderedGeometrySHA256:LocalDigest.sha256(encoded),refinedCells:refined,stitchedCells:stitched,
            changedSamples:changed,triangles:index.count/3,maximumLiftOrCutMetres:maxChange)
        return .init(values:values,indices:index,evidence:evidence)
    }

    private static func indicesValid(_ indices:[UInt32],vertices:Int)->Bool {
        !indices.isEmpty && indices.count.isMultiple(of:3) && indices.allSatisfy {Int($0)<vertices}
    }
    private static func readTile(_ file:URL)throws->Data {
        let handle=try FileHandle(forReadingFrom:file)
        defer {try? handle.close()}
        return try handle.read(upToCount:TerrainSourceCascade.rgbBytes+1) ?? Data()
    }
}

#if os(macOS)
import Metal

struct SceneryFineTerrainMetal {
    let values,indices:MTLBuffer
    let count:Int
    let evidence:SceneryFineTerrain.Evidence

    init(_ mesh:SceneryFineTerrain,gpu:MTLDevice)throws {
        guard let values=mesh.values.withUnsafeBytes({gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)}),
              let indices=mesh.indices.withUnsafeBytes({gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)})
        else {throw CloudRenderGraph.Issue.layout}
        self.values=values;self.indices=indices;count=mesh.indices.count;evidence=mesh.evidence
    }

    func encode(_ encoder:MTLRenderCommandEncoder,pipeline:MTLRenderPipelineState) {
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(values,offset:0,index:1)
        encoder.drawIndexedPrimitives(type:.triangle,indexCount:count,indexType:.uint32,indexBuffer:indices,indexBufferOffset:0)
    }

    // Assemble alongside the exact same scene fragment and base Pose layout.
    // Fragment p.grid remains the old 257-grid photograph/mask transform.
    static let source="""
    vertex Surface sceneryFineTerrainVertex(uint v [[vertex_id]],constant Pose &p [[buffer(0)]],
                                           device const float4* elevation [[buffer(1)]]) {
        const uint2 ij=uint2(v%769u,v/769u);
        const float2 texel=float2(ij/3u)+float2(ij%3u)/3.f;
        const float2 xz=p.grid.xy+texel*p.grid.z;
        const float2 offset=xz-p.eye.xz;
        const float4 h=elevation[v];
        const float3 world=float3(xz.x,h.y-dot(offset,offset)/(2.f*6371000.f),xz.y);
        const float3 d=world-p.eye.xyz;
        return {float4(dot(d,p.right.xyz)*p.lens.x,dot(d,p.up.xyz)*p.lens.y,.08f,dot(d,p.forward.xyz)),
                world,float3(h.x,h.z,0.f)};
    }
    """
}
#endif
