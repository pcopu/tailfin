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
        var continuation=false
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
        struct Place:Encodable {let origin,world,geo:[Double]}
        var rows=[Reply](),requestCount=0,places=[Place](),tileFree=0
        for (id,lat) in [Double(a[3])!,Double(a[4])!].enumerated() {
            let source=Source(png)
            let transport:MapzenTerrain.Transport={url,time in try await source.response(url,time)}
            let p=SIMD2(lat,180.0)
            do {_=try TerrainStreamInput.mapzen(center:SIMD2(85.0501,180),polarBoundary:.originalBrowser,transport:transport)
                preconditionFailure("Mixed edge admitted an original pure-polar launch")}
            catch TerrainStream.Issue.configuration {}
            let old=try TerrainStreamInput.mapzen(center:p,transport:transport)
            do {_=try await old.stream.update(around:.zero);preconditionFailure("Strict default crossed outside Mercator")}
            catch TerrainStream.Issue.coverage {}
            let callsBefore=await source.requested.count
            precondition(callsBefore==0)
            let cache=root.appendingPathComponent("\(id)",isDirectory:true)
            let input=try TerrainStreamInput.mapzen(center:p,cache:cache,polarBoundary:.originalBrowser,transport:transport)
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
            let continuingSource=Source(png)
            let open:MapzenTerrain.Transport={url,time in try await continuingSource.response(url,time)}
            let leg=try TerrainStreamInput.mapzen(center:p,polarBoundary:.originalBrowserContinuation,transport:open)
            func add(_ window:TerrainStream.Window) {
                var row=Reply(window,p);row.continuation=true;rows.append(row)
            }
            let near=try await leg.stream.update(around:.zero)
            let touch=try await leg.stream.update(around:SIMD2(4000,8000*direction))
            precondition(near.mesh.heights==first.mesh.heights && near.addresses==first.addresses)
            precondition(touch.proceduralPolarSamples>near.proceduralPolarSamples && !touch.addresses.isEmpty)
            add(near);add(touch)
            let previousCount=await continuingSource.requested.count
            await continuingSource.set(false)
            for next in [SIMD2(4000,12000*direction),SIMD2(-4000,16000*direction),SIMD2(0,40000*direction)] {
                let predicted=try await leg.stream.plan(around:next)
                let nextWindow=try await leg.stream.update(around:next)
                precondition(predicted.isEmpty && nextWindow.addresses.isEmpty)
                precondition(nextWindow.proceduralPolarSamples==129*129)
                add(nextWindow);tileFree+=1
            }
            let emptyCache=root.appendingPathComponent("empty-\(id)",isDirectory:true)
            let start=SIMD2((id==0 ? 86.0 : -86.0),-179.9)
            let centerOnly=try TerrainStreamInput.mapzen(center:p,start:start,cache:emptyCache,
                polarBoundary:.originalBrowserContinuation,transport:open)
            let pure=try await centerOnly.stream.update(around:centerOnly.start)
            precondition(pure.addresses.isEmpty && pure.proceduralPolarSamples==129*129)
            guard let usage=await centerOnly.diskCache?.usage() else {preconditionFailure("Missing disk scope")}
            precondition(usage.count==0 && usage.bytes==0)
            add(pure);tileFree+=1
            let howMany=await continuingSource.requested.count
            precondition(howMany==previousCount)
            let surface=await leg.stream.current
            // No fake storage/read at a true pole or missing real cells, and
            // a pre-cancelled purely analytic window must not become current.
            let pole=leg.anchor.originalPolarContinuation(latitude:lat>0 ? 90:-90,longitude:180)!
            do {_=try await leg.stream.update(around:pole);preconditionFailure("Continued past the true pole")}
            catch TerrainStream.Issue.coverage {}
            let cancelled=Task {
                withUnsafeCurrentTask {$0?.cancel()}
                return try await leg.stream.update(around:SIMD2(8000,48000*direction))
            }
            do {_=try await cancelled.value;preconditionFailure("Cancelled analytic window installed")}
            catch is CancellationError {}
            do {_=try await leg.stream.update(around:SIMD2(140000,0));preconditionFailure("Missing real cells became analytic")}
            catch TerrainStream.Issue.missing {}
            let unchanged=await leg.stream.current
            precondition(unchanged?.generation==surface?.generation && unchanged?.mesh.heights==surface?.mesh.heights)
            let allNew=await continuingSource.requested.count
            requestCount+=allNew
            for x in [-42000.0,-1.0,0.0,1.0,42000.0] {
                for z in [16000.0,0.0,-1252,1252,-9000,9000,40000,-40000] {
                    let q=SIMD2(x,z)
                    let g=leg.anchor.originalPolarContinuation(at:q)!
                    guard let back=leg.anchor.originalPolarContinuation(latitude:g.x,longitude:g.y)
                    else {preconditionFailure("Projection did not roundtrip")}
                    precondition(hypot(back.x-x,back.y-z)<1e-6)
                    places.append(Place(origin:[p.x,p.y],world:[x,z],geo:[g.x,g.y]))
                }
            }
        }
        struct Results:Encodable {let samples:[Reply];let mockedRequests:Int,tilesFree:Int;let places:[Place]}
        FileHandle.standardOutput.write(try JSONEncoder().encode(Results(samples:rows,mockedRequests:requestCount,
                                                                         tilesFree:tileFree,places:places)))
    }
}
