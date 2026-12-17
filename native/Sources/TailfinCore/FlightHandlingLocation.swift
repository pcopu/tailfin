import Foundation

// Browser Tailfin keeps ordinary settings across launches and still updates the
// current flight when storage is unavailable. Diagnostic launches stay isolated.
public enum FlightHandlingLocation: Equatable, Sendable {
    case isolated
    case explicit(URL)
    case applicationSupport(URL)

    public static func choose(supplied:[String],explicit:URL?,applicationSupport:URL?)->Self {
        if let explicit {return .explicit(explicit)}
        guard supplied.isEmpty,let applicationSupport else {return .isolated}
        return .applicationSupport(applicationSupport.standardizedFileURL)
    }

    public var file:URL? {
        switch self {
        case .isolated:return nil
        case .explicit(let file):return file
        case .applicationSupport(let base):
            return base.appendingPathComponent("Tailfin Metal",isDirectory:true)
                .appendingPathComponent("flight-handling.json",isDirectory:false)
        }
    }

    public func load()throws->FlightHandling {
        switch self {
        case .isolated:return FlightHandling()
        case .explicit(let file):return try FlightHandling.load(file)
        case .applicationSupport:
            guard let file else {return FlightHandling()}
            return (try? FlightHandling.load(file)) ?? FlightHandling()
        }
    }

    public enum Edit:Sendable {
        case control(FlightHandling.ControlEdit)
        case quality(FlightQuality.Preference)
        case language(String?)
        case flashes(Bool?)

        fileprivate func apply(to settings:inout FlightHandling)throws {
            switch self {
            case .control(let edit):try settings.applyControl(edit,savingAt:nil)
            case .quality(let choice):try settings.applyQuality(choice,savingAt:nil)
            case .language(let choice):try settings.applyLanguage(choice,savingAt:nil)
            case .flashes(let choice):try settings.applyReducedFlashes(choice,savingAt:nil)
            }
        }
    }

    public func apply(_ edit:Edit,to settings:inout FlightHandling)throws {
        try edit.apply(to:&settings) // The session change is kept even if persistence fails.
        switch self {
        case .isolated:break
        case .explicit(let file):try settings.save(file)
        case .applicationSupport(let base):
            guard let file else {throw FlightHandling.Issue.invalid}
            let directory=file.deletingLastPathComponent()
            guard base.isFileURL,base.resolvingSymlinksInPath().path==base.path,
                  (try base.resourceValues(forKeys:[.isDirectoryKey])).isDirectory==true,
                  directory.resolvingSymlinksInPath().path==directory.path,
                  (try? directory.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) != true
            else {throw FlightHandling.Issue.invalid}
            if !FileManager.default.fileExists(atPath:directory.path) {
                try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:false,
                    attributes:[.posixPermissions:0o700])
            }
            // Write only this control into the newest valid on-disk settings.
            // Do not discard another window's edit or overwrite an invalid file.
            var latest=try FlightHandling.load(file)
            try edit.apply(to:&latest)
            try latest.save(file)
        }
    }
}
