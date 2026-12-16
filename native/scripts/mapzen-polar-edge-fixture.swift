import Foundation
import TailfinCore

/// Use the application's exact TerrainStreamInput and a synthetic PNG, with
/// no URLSession or physical provider ever called.
@main struct MapzenPolarEdgeFixture {
    enum Failure:Error {case unavailable}
    actor Source {
        let png:Data
        var requested=[String]()
        var available=true
        init(_ png:Data) {self.png=png}
        func set(_ value:Bool) {available=value}
        func response(_ url:URL,_ milliseconds:Double)throws->Data {
            let path=Array(url.pathComponents.suffix(3))
            precondition(path.count==3 && path[0]=="10" && milliseconds>0)
            let x=Int(path[1])!,y=Int(path[2].dropLast(4))!
            precondition((0..<1024).contains(x) && (0..<1024).contains(y))
            requested.append("\(x),\(y)")
            guard available else {throw Failure.unavailable}
            return png
        }
    }
    struct Reply:Encodable {
        let latitude,longitude:Double
        let origin:[Double],spacing:Double
        let count,tiles,analytic:Int
        let heights:[Float]
        init(_ w:TerrainStream.Window,_ p:SIMD2<Double>) {
            latitude=p.x;longitude=p.y
            origin=[w.mesh.origin.x,w.mesh.origin.y];spacing=w.mesh.spacing
            count=w.mesh.count;tiles=w.addresses.count;analytic=w.proceduralPolarSamples
            heights=w.mesh.heights
        }
    }
    static func main() async throws {
        let a=CommandLine.arguments
        precondition(a.count==5)
        let root=URL(fileURLWithPath:a[1],isDirectory:true)
        let png=try Data(contentsOf:URL(fileURLWithPath:a[2]))
        var rows=[Reply](),requestCount=0
        for (id,lat) in [Double(a[3])!,Double(a[4])!].enumerated() {
            let source=Source(png)
            let transport:MapzenTerrain.Transport={url,time in try await source.response(url,time)}
            let p=SIMD2(lat,180.0)
            do {_=try TerrainStreamInput.mapzen(center:SIMD2(85.0501,180),polarEdge:true,transport:transport)
                preconditionFailure("Mixed edge admitted an original pure-polar launch")}
            catch TerrainStream.Issue.configuration {}
            let old=try TerrainStreamInput.mapzen(center:p,transport:transport)
            do {_=try await old.stream.update(around:.zero);preconditionFailure("Strict default crossed outside Mercator")}
            catch TerrainStream.Issue.coverage {}
            let callsBefore=await source.requested.count
            precondition(callsBefore==0)
            let cache=root.appendingPathComponent("\(id)",isDirectory:true)
            let input=try TerrainStreamInput.mapzen(center:p,cache:cache,polarEdge:true,transport:transport)
            let direction=lat>0 ? -1.0 : 1.0
            let first=try await input.stream.update(around:.zero)
            precondition(first.proceduralPolarSamples>0 && first.proceduralPolarSamples<129*129)
            let second=try await input.stream.update(around:SIMD2(4000,4000*direction))
            let third=try await input.stream.update(around:SIMD2(-4000,4000*direction))
            precondition(second.proceduralPolarSamples>first.proceduralPolarSamples &&
                         second.proceduralPolarSamples==third.proceduralPolarSamples)
            let calls=await source.requested.count
            do {_=try await input.stream.update(around:SIMD2(0,40000*direction));preconditionFailure("All-polar window admitted")}
            catch TerrainStream.Issue.coverage {}
            let after=await source.requested.count
            precondition(after==calls)
            await source.set(false)
            do {_=try await input.stream.update(around:SIMD2(140000,0));preconditionFailure("Missing real tiles replaced")}
            catch TerrainStream.Issue.missing {}
            let held=await input.stream.current
            precondition(held?.mesh.heights==third.mesh.heights && held?.generation==third.generation)
            let all=await source.requested
            precondition(all.contains(where:{$0.hasPrefix("1023,")}) && all.contains(where:{$0.hasPrefix("0,")}))
            for w in [first,second,third] { rows.append(Reply(w,p)) }
            requestCount+=all.count
        }
        struct Results:Encodable {let samples:[Reply];let mockedRequests:Int}
        FileHandle.standardOutput.write(try JSONEncoder().encode(Results(samples:rows,mockedRequests:requestCount)))
    }
}
