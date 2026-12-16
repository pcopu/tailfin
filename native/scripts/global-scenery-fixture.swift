import Foundation
import TailfinCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Runs the app's real launch planner and loader with in-memory responses. No networking.
@main struct GlobalSceneryFixture {
    enum Offline:Error {case missing}
    actor RouteSource {
        struct Call:Sendable {let primary:Bool;let address:String}
        let west:Data,east:Data
        var calls=[Call](),online=true
        init(west:Data,east:Data) {self.west=west;self.east=east}
        func setOnline(_ value:Bool) {online=value}
        func pull(_ url:URL,budget:Double)throws->Data {
            let primary=url.host=="s3.amazonaws.com"
            let tail=url.pathComponents.suffix(3).joined(separator:"/")
            let parts=tail.split(separator:"/")
            precondition(parts.count==3 && parts[0]=="10" && budget>=200 && budget<=15_000)
            precondition(primary || url.host=="elevation-tiles-prod.s3.amazonaws.com")
            calls.append(Call(primary:primary,address:tail))
            guard online,!primary else {throw Offline.missing}
            return Int(parts[1])!>=512 ? west:east
        }
    }

    static func main() async throws {
        if CommandLine.arguments.count==6 {
            let a=CommandLine.arguments
            if a[4]=="rebase" {try await rebasingFlight(host:a[5])}
            else {try await cacheFlight(directory:URL(fileURLWithPath:a[3],isDirectory:true),
                                         offline:a[4]=="reopen",host:a[5])}
            return
        }
        let west=try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))
        let east=try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[2]))
        let src=RouteSource(west:west,east:east)
        let transport:MapzenTerrain.Transport={url,budget in try await src.pull(url,budget:budget)}
        let point=SIMD2(84.7,-180.0)
        let live=try TerrainStreamInput.mapzen(center:point,transport:transport)
        // This in-range high-latitude start previously failed entirely at 32.
        let old=try TerrainStream(anchor:live.anchor,zoom:10,capacity:32,provider:{_ in preconditionFailure("plan contacted a source")})
        do {_=try await old.plan(around:.zero);preconditionFailure("32 unexpectedly fits")}
        catch TerrainStream.Issue.configuration {}
        let firstPlan=try await live.stream.plan(around:.zero)
        precondition(firstPlan.count==36 && Set(firstPlan.map(\.x))==Set([1021,1022,1023,0,1,2]))
        precondition(live.anchor.world(latitude:point.x,longitude:180) == .zero)
        let first=try await live.stream.update(around:.zero)
        precondition(first.mesh.height(at:.zero)==1500)
        precondition(first.mesh.height(at:SIMD2(-500,0))==1000 && first.mesh.height(at:SIMD2(500,0))==2000)
        let requests=await src.calls
        precondition(requests.count==72 && Set(requests.map(\.address)).count==36)
        for i in stride(from:0,to:requests.count,by:2) {
            precondition(requests[i].primary && !requests[i+1].primary && requests[i].address==requests[i+1].address)
        }

        var last=first
        for lon in [179.5,179.9,-179.9,-179.5] {
            let next=live.anchor.world(latitude:point.x,longitude:lon)!
            precondition(abs(next.x)<6_000 && abs(next.y)<1e-9)
            let mapped=live.anchor.coordinates(at:next)!
            precondition(abs(mapped.x-point.x)<1e-10 && abs(sin((mapped.y-lon)*Double.pi/360))<1e-10)
            last=try await live.stream.update(around:next)
            precondition(last.mesh.height(at:next)==(lon>0 ? 1000:2000))
        }

        await src.setOnline(false)
        let elsewhere=SIMD2(120_000.0,0)
        do {_=try await live.stream.update(around:elsewhere);preconditionFailure("invented terrain offline")}
        catch TerrainStream.Issue.missing {}
        let retained=await live.stream.current
        precondition(retained?.generation==last.generation && retained?.mesh.height(at:elsewhere)==nil)
        await src.setOnline(true)
        let recovered=try await live.stream.update(around:elsewhere)
        precondition(recovered.generation>last.generation && recovered.mesh.height(at:elsewhere) != nil)

        let beforePoles=await src.calls.count
        for latitude in [-90.0,90] {
            do {_=try TerrainStreamInput.mapzen(center:SIMD2(latitude,0),transport:transport)
                preconditionFailure("accepted a coordinate outside Earth raster")}
            catch TerrainStream.Issue.configuration {}
        }
        for latitude in [-85.04,85.04] {
            let edge=try TerrainStreamInput.mapzen(center:SIMD2(latitude,0),transport:transport)
            do {_=try await edge.stream.update(around:.zero);preconditionFailure("wrapped latitude")}
            catch TerrainStream.Issue.coverage {}
        }
        let afterPoles=await src.calls.count
        precondition(beforePoles==afterPoles)

        // Missing detail color may decline to a real paired base, but no color
        // at all may turn into a false satellite image or replace last good data.
        let sample=GeoAnchor(latitude:10,longitude:180)!
        let base=SurfaceStream.Level(dem:8,color:8),detail=SurfaceStream.Level(dem:9,color:9)
        let surface=try SurfaceStream(anchor:sample,spacing:800,count:17,source:{key in
            if key.layer == .elevation {return Data(repeating:128,count:TerrainSourceCascade.rgbBytes)}
            guard key.address.zoom==8,[0,255].contains(key.address.x) else {return nil}
            return Data(repeating:key.address.x==255 ? 32:224,count:TerrainSourceCascade.rgbBytes)
        })
        let initial=try await surface.request(at:.zero,base:base,detail:detail)
        precondition(initial.status == .base)
        let mid=(8*17+8)*4,seam=initial.surface.rgba[mid]
        precondition(initial.surface.rgba[mid-4]==32 && (164...166).contains(seam) && initial.surface.rgba[mid+4]==224)
        let far=SIMD2(320_000.0,0)
        do {_=try await surface.request(at:far,base:base,detail:detail)
            preconditionFailure("admitted a base without imagery")}
        catch SurfaceStream.Issue.uncovered {}
        let newest=await surface.current
        precondition(newest?.generation==initial.surface.generation && newest?.mesh.height(at:far)==nil)

        print("Mapzen: 36 native z10 tiles vs the old budget of 32, 36 exact two-host fallback pairs, and four antimeridian route waypoints. Bilinear seam is 1,500 m.")
        print("Original raster bounds: both poles and two edge-crossing windows issue zero downloads. Offline failure preserves the old window and recovers when tiles return.")
        print("Paired imagery: linear-light seam 32 → \(seam) → 224, missing detail retains real base, missing base color fails instead of inventing coverage.")
    }

    private static func cacheFlight(directory:URL,offline:Bool,host:String)async throws {
        let route=try TerrainStreamInput.mapzen(center:SIMD2(84.7,-180),cache:directory,cacheOnly:offline,
            transport:{ url,budget in
                precondition(!offline,"a cache-only check tried to contact AWS")
                return try await fetch(url,budget:budget,host:host)
            })
        var windows=[String]()
        var last=try await route.stream.update(around:.zero)
        precondition(last.addresses.count==36 && last.mesh.height(at:.zero)==1500)
        for longitude in [179.5,179.9,-179.9,-179.5] {
            let point=route.anchor.world(latitude:84.7,longitude:longitude)!
            last=try await route.stream.update(around:point)
            precondition(last.mesh.height(at:point)==(longitude>0 ? 1000:2000))
            windows.append(last.mesh.heights.withUnsafeBytes {LocalDigest.sha256(Data($0))})
        }
        let active=last.generation
        // Missing or malformed new tiles must never destroy the admitted flight window.
        do {_=try await route.stream.update(around:SIMD2(120_000,0));preconditionFailure("filled missing coverage")}
        catch TerrainStream.Issue.missing {}
        if !offline {
            do {_=try await route.stream.update(around:SIMD2(-120_000,0));preconditionFailure("accepted malformed PNG")}
            catch TerrainSourceCascade.Issue.malformed {}
        }
        let still=await route.stream.current
        precondition(still?.generation==active && still?.mesh.heights==last.mesh.heights)
        FileHandle.standardOutput.write(try JSONEncoder().encode(windows))
    }


    private static func fetch(_ url:URL,budget:Double,host:String)async throws->Data {
        let rail=url.host=="s3.amazonaws.com" ? "primary":"alternate"
        let tile=url.pathComponents.suffix(3).joined(separator:"/")
        let fixture=URL(string:host+"/"+rail+"/terrarium/"+tile)!
        var request=URLRequest(url:fixture,timeoutInterval:budget/1000)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (bytes,response)=try await URLSession.shared.data(for:request)
        guard (response as? HTTPURLResponse)?.statusCode==200 else {throw Offline.missing}
        return bytes
    }

    private static func rebasingFlight(host:String)async throws {
        try MapzenRollingFlight.validate(enabled:false,mapzen:false,sceneryOnly:false)
        try MapzenRollingFlight.validate(enabled:true,mapzen:true,sceneryOnly:true)
        for valid in [(false,true),(true,false)] {
            do {try MapzenRollingFlight.validate(enabled:true,mapzen:valid.0,sceneryOnly:valid.1)
                preconditionFailure("accepted an unsupported launch")}
            catch MapzenRollingFlight.Issue.configuration {}
        }
        let input=try TerrainStreamInput.mapzen(center:SIMD2(84.7,179.9),transport:{url,budget in
            try await fetch(url,budget:budget,host:host)
        })
        let first=try await input.stream.update(around:.zero)
        var state=MapzenRollingFlight(anchor:input.anchor,mesh:first.mesh)
        var shifts=0,seams=0,completed=0,projected=SIMD2<Double>.zero,active=first
        let trace=Array(stride(from:0,through:36_000,by:4_000))+Array(stride(from:32_000,through:-8_000,by:-4_000))
        var previousLongitude=179.9
        for metres in trace {
            let source=SIMD2(Double(metres),Double(metres)*0.04), here=state.basis.view(source)
            let original=input.anchor.coordinates(at:source)!
            let request=state.begin(at:here)
            precondition(hypot(request.point.x-source.x,request.point.y-source.y)<1e-7)
            let candidate=try await input.stream.update(around:request.point)
            state=try state.admit(candidate,for:request,at:here)
            projected=here;active=candidate;completed+=1
            var aircraft=FixedWing(tuning:FlightAirframe.light.tuning,position:SIMD3(here.x,6200,here.y),
                                   yaw:1,altitude:6200)
            aircraft.setAutopilot(true)
            let shift=try state.rebase(aircraft)
            precondition((shift != nil)==(hypot(here.x,here.y)>30_000))
            if let shift {
                precondition(shift.rolling.mesh.heights==state.mesh.heights && shift.shift.scale != 1)
                precondition(shift.flight.position==SIMD3(0,aircraft.position.y,0))
                precondition(shift.flight.velocity==aircraft.velocity && shift.flight.autopilot==aircraft.autopilot)
                let sample=here+SIMD2(312.5,-164.75),after=shift.shift.point(sample)
                precondition(abs(state.mesh.height(at:sample)!-shift.rolling.mesh.height(at:after)!)<1e-7)
                do {_=try shift.rolling.admit(candidate,for:request,at:.zero)
                    preconditionFailure("published a result from the previous basis")}
                catch MapzenRollingFlight.Issue.stale {}
                state=shift.rolling;projected = .zero;shifts+=1
            }
            let current=state.anchor.coordinates(at:projected)!
            precondition(abs(original.x-current.x)<1e-10 &&
                         abs(sin((original.y-current.y)*Double.pi/360))<1e-10)
            if abs(current.y-previousLongitude)>180 {seams+=1}
            previousLongitude=current.y
        }
        precondition(shifts==2 && seams==2)
        let retained=state.mesh
        let missing=state.begin(at:state.basis.view(SIMD2(120_000,0)))
        do {_=try await input.stream.update(around:missing.point);preconditionFailure("filled missing coverage")}
        catch TerrainStream.Issue.missing {}
        precondition(state.mesh.heights==retained.heights && state.mesh.origin==retained.origin)
        do {_=try state.admit(active,for:missing,at:projected)
            preconditionFailure("wrong window was admitted")}
        catch MapzenRollingFlight.Issue.overlap {}

        let pending=state.begin(at:projected),snapshot=state,window=active,point=projected
        let cancelled=Task {
            do {try await Task.sleep(for:.seconds(2))} catch {}
            return try snapshot.admit(window,for:pending,at:point)
        }
        cancelled.cancel()
        do {_=try await cancelled.value;preconditionFailure("published a cancelled window")}
        catch is CancellationError {}

        state.reset(anchor:input.anchor,mesh:first.mesh)
        do {_=try state.admit(active,for:pending,at:.zero);preconditionFailure("published after reset")}
        catch MapzenRollingFlight.Issue.stale {}
        precondition(state.basis.origin == .zero && state.basis.scale == 1 &&
                     state.mesh.heights==first.mesh.heights)
        print("Mapzen rebase: \(completed) loopback windows, \(shifts) atomic origin shifts and \(seams) longitude-seam crossings. Exact height bytes and kinematics preserved; missing, wrong, stale, cancelled and pre-reset candidates refused.")
    }

}
