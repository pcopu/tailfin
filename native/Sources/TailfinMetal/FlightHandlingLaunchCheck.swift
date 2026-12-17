import Foundation
import TailfinCore

/// Portable operator proof. Never reads the real application-support directory.
enum FlightHandlingLaunchCheck {
    static func run()throws->Data {
        let fm=FileManager.default
        let support=fm.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("tailfin-handling-check-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:support,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer {try? fm.removeItem(at:support)}
        let ordinary=FlightHandlingLocation.choose(supplied:[],explicit:nil,applicationSupport:support)
        var settings=try ordinary.load()
        guard let file=ordinary.file,settings==FlightHandling(),!fm.fileExists(atPath:file.deletingLastPathComponent().path)
        else {throw FlightHandling.Issue.invalid}
        let edits:[FlightHandlingLocation.Edit]=[.control(.response(.quick)),.control(.autoLevel(false)),
            .flashes(true),.language("es"),.quality(.high)]
        for edit in edits {try ordinary.apply(edit,to:&settings)}
        let reopened=try FlightHandlingLocation.choose(supplied:[],explicit:nil,applicationSupport:support).load()
        guard reopened==FlightHandling(turnResponse:.quick,autoLevel:false,reduceFlashes:true,language:"es",quality:.high),
              reopened==settings else {throw FlightHandling.Issue.invalid}
        var oldWindow=FlightHandling()
        try ordinary.apply(.language("fr"),to:&oldWindow)
        let newest=FlightHandling(turnResponse:.quick,autoLevel:false,reduceFlashes:true,language:"fr",quality:.high)
        let updated=try ordinary.load()
        guard oldWindow.language=="fr",updated==newest else {throw FlightHandling.Issue.invalid}
        let before=try Data(contentsOf:file)
        let isolatedArguments=[["--capture-scenery-once"],["--capture-framed-once"],["--capture-framed-motion"],
            ["--record-showcase-experimental"],["--offline-fleet"],["--offline-library","example"],["--world-surface","example"],
            ["--renderer","experimental-hdr"]]
        for supplied in isolatedArguments {
            let isolated=FlightHandlingLocation.choose(supplied:supplied,explicit:nil,applicationSupport:support)
            var ephemeral=try isolated.load()
            guard isolated.file==nil,ephemeral==FlightHandling() else {throw FlightHandling.Issue.invalid}
            try isolated.apply(.quality(.ultra),to:&ephemeral)
            guard ephemeral.quality == .ultra else {throw FlightHandling.Issue.invalid}
        }
        let explicitFile=support.appendingPathComponent("operator.json")
        let explicit=FlightHandlingLocation.choose(supplied:[],explicit:explicitFile,applicationSupport:support)
        var explicitState=try explicit.load()
        try explicit.apply(.control(.response(.gentle)),to:&explicitState)
        let explicitBytes=try Data(contentsOf:explicitFile)
        guard explicit.file==explicitFile,try explicit.load()==explicitState,
              try Data(contentsOf:file)==before else {throw FlightHandling.Issue.invalid}
        func refuse(_ action:()throws->Void)throws {
            do {try action()} catch {return}
            throw FlightHandling.Issue.invalid
        }
        let broken=Data("{".utf8)
        try broken.write(to:file,options:.atomic)
        var corrupted=try ordinary.load()
        guard corrupted==FlightHandling() else {throw FlightHandling.Issue.invalid}
        try refuse {try ordinary.apply(.quality(.ultra),to:&corrupted)}
        guard corrupted.quality == .ultra,try Data(contentsOf:file)==broken else {throw FlightHandling.Issue.invalid}
        try fm.removeItem(at:file)
        try fm.createSymbolicLink(at:file,withDestinationURL:explicitFile)
        var linked=try ordinary.load()
        guard linked==FlightHandling() else {throw FlightHandling.Issue.invalid}
        try refuse {try ordinary.apply(.flashes(false),to:&linked)}
        guard linked.reduceFlashes==false,try Data(contentsOf:explicitFile)==explicitBytes
        else {throw FlightHandling.Issue.invalid}
        let absent=support.appendingPathComponent("unavailable",isDirectory:true)
        let unavailable=FlightHandlingLocation.choose(supplied:[],explicit:nil,applicationSupport:absent)
        var session=try unavailable.load()
        guard session==FlightHandling() else {throw FlightHandling.Issue.invalid}
        try refuse {try unavailable.apply(.control(.autoLevel(false)),to:&session)}
        guard !session.autoLevel,!fm.fileExists(atPath:absent.path),
              FlightHandlingLocation.choose(supplied:[],explicit:nil,applicationSupport:nil).file==nil
        else {throw FlightHandling.Issue.invalid}
        struct Report:Encodable {
            let saved=5,isolated=8,sessionFallbacks=3
            let noStartupWrite=true,explicitWins=true,preservesOtherEdits=true,invalidFilesUntouched=true
        }
        return try JSONEncoder().encode(Report())
    }
}
