import Foundation
import TailfinCore

@main struct StrictOfflineQualityFixture {
    typealias Q=FlightQuality.Preference
    struct Raster:Encodable {
        let scene,raw,resolved:[Int]
    }
    struct Report:Encodable {
        let fresh:Raster,legacy:Raster
        let choiceCases,defaultCases,refused:Int
        let readsOnly=true,rendered=false
    }
    static func main()throws {
        func exactly(_ b:@autoclosure ()throws->Bool)throws {guard try b() else {throw FlightHandling.Issue.invalid}}
        let fm=FileManager.default,folder=fm.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("tailfin-strict-quality-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:folder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? fm.removeItem(at:folder)}
        let world=folder.appendingPathComponent("world"),state=folder.appendingPathComponent("state")
        try fm.createDirectory(at:world,withIntermediateDirectories:false)
        try Data("{}".utf8).write(to:world.appendingPathComponent("surface.json"))
        let userArea=folder.appendingPathComponent("sentinel-app-support")
        try fm.createDirectory(at:userArea,withIntermediateDirectories:false)
        let unrelated=userArea.appendingPathComponent("sentinel.txt"),unchanged=Data("unrelated".utf8)
        try unchanged.write(to:unrelated)
        let preferences=state.appendingPathComponent("handling.json")
        let strict=["--offline-library",folder.path,"--offline-renderer","strict-hdr"]
        let legacy=["--offline-library",folder.path]
        func open(_ args:[String])throws->(FlightQuality.Controller,FlightHandlingLocation,FlightHandling) {
            let launch=try OfflineFlightLibrary.Launch(Array(args.dropFirst()))
            let option=launch.arguments.firstIndex(of:"--flight-handling").map {URL(fileURLWithPath:launch.arguments[$0+1])}
            let location=FlightHandlingLocation.choose(supplied:args,explicit:option,applicationSupport:userArea)
            let store=try location.load()
            let controller=launch.renderer == .strictHDR ? Q.controllerForStrictInteractiveOffline(store.quality) :
                Q.controllerForLaunch(store.quality,supplied:args,explicitHandling:option != nil)
            return (controller,location,store)
        }
        var defaults=0,choices=0,refused=0
        func defaultCase(_ expected:FlightHandlingLocation)throws {
            let (c,l,s)=try open(strict)
            let (old,oldLocation,oldSettings)=try open(legacy)
            precondition(l==expected && oldLocation==l && s==oldSettings && s.quality==nil)
            precondition(c.level == .high && c.manual==nil)
            precondition(old.level == .balanced && old.manual == .balanced)
            defaults+=1
        }
        try defaultCase(.isolated)
        precondition(!fm.fileExists(atPath:state.path))
        try fm.createDirectory(at:state,withIntermediateDirectories:false)
        try defaultCase(.explicit(preferences))
        precondition(!fm.fileExists(atPath:preferences.path))
        let onlyHandling=Data("{\"turnResponse\":\"quick\",\"version\":1}".utf8)
        try onlyHandling.write(to:preferences)
        try defaultCase(.explicit(preferences))
        try exactly(Data(contentsOf:preferences)==onlyHandling)
        let cleared=Data("{\"quality\":null,\"version\":1}".utf8)
        try cleared.write(to:preferences)
        try defaultCase(.explicit(preferences))
        try exactly(Data(contentsOf:preferences)==cleared)

        for q in Q.allCases {
            let bytes=Data("{\"autoLevel\":false,\"quality\":\"\(q.rawValue)\",\"version\":1}".utf8)
            try bytes.write(to:preferences)
            let (c,l,handling)=try open(strict)
            let (legacyQuality,oldLocation,oldHandling)=try open(legacy)
            let expected=Q.controller(q)
            precondition(l == .explicit(preferences) && l==oldLocation)
            precondition(handling.quality==q && !handling.autoLevel && handling==oldHandling)
            precondition(c.level==expected.level && c.manual==expected.manual)
            precondition(c.level==legacyQuality.level && c.manual==legacyQuality.manual)
            try exactly(Data(contentsOf:preferences)==bytes)
            choices+=1
        }
        func reject(_ invoke:()throws->Void)throws {
            do {try invoke()} catch {refused+=1;return}
            throw FlightHandling.Issue.invalid
        }
        for invalid in [Data("{".utf8),Data("{\"version\":2}".utf8),Data("{\"extra\":true}".utf8)] {
            try invalid.write(to:preferences)
            try reject { _=try open(strict) }
            try reject { _=try open(legacy) }
            try exactly(Data(contentsOf:preferences)==invalid)
        }
        try fm.removeItem(at:preferences)
        try fm.createSymbolicLink(at:preferences,withDestinationURL:unrelated)
        try reject { _=try open(strict) }
        try reject { _=try open(legacy) }
        try exactly(try preferences.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink==true)
        for extra in [["--flight-handling",preferences.path],["--renderer","legacy"],["--capture-framed-once","enabled"]] {
            try reject { _=try open(strict+extra) }
        }
        try exactly(Data(contentsOf:unrelated)==unchanged)
        try exactly(fm.contentsOfDirectory(atPath:userArea.path)==["sentinel.txt"])
        func raster(_ c:FlightQuality.Controller)->Raster {
            let size=c.level.sceneSize(drawableWidth:2000,drawableHeight:1300)!
            let q=c.level.sizes(pixelWidth:size.x,pixelHeight:size.y)
            return .init(scene:[size.x,size.y],raw:[Int(q.raw.x),Int(q.raw.y)],resolved:[Int(q.resolve.x),Int(q.resolve.y)])
        }
        let result=Report(fresh:raster(Q.controllerForStrictInteractiveOffline(nil)),
            legacy:raster(Q.controllerForLaunch(nil,supplied:legacy,explicitHandling:false)),
            choiceCases:choices,defaultCases:defaults,refused:refused)
        FileHandle.standardOutput.write(try JSONEncoder().encode(result))
    }
}
