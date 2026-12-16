import Foundation
import TailfinCore

struct LocalHangar:Sendable {
    static let source="522c6550e0181cd64bef41434d4a724f6037a105"
    struct Choice:Encodable,Sendable {
        let id:String,aircraft:FlightAirframe,finish:AircraftFinish
        let bound,unbound:[String]
        fileprivate let bytes:Int?,path:URL
        fileprivate var stockPaint:URL?=nil
        var paintsStock:Bool {stockPaint != nil}
        enum CodingKeys:String,CodingKey {case id,aircraft,finish,bound,unbound}
        var label:String {
            if paintsStock {return "Native paint · "+(AircraftFinish.Scheme(rawValue:finish.livery)?.name ?? finish.livery)}
            if id=="stock" {return "Factory · local stock GLB"}
            let title=AircraftFinish.Scheme(rawValue:finish.livery)?.name ?? finish.livery
            return title+" · "+(finish.airline.visible ? finish.airline.text : "No airline mark")+" · "+String(id.prefix(8))
        }
    }
    struct Aircraft:Encodable {
        let id,name,tag:String
        let profile:FlightAirframe
        let wingspan,cruise:Double
        let choices:[Choice]
        let selected:String?
        let savedFinish:AircraftFinish
        var localBadges=LocalSponsorArt()
        var cirrusBase:URL?=nil
        enum CodingKeys:String,CodingKey {case id,name,tag,profile,wingspan,cruise,choices,selected,savedFinish}
    }
    struct Board:Sendable {
        let aircraft:AirframeMesh,choice:Choice
        var paint:LocalAirlinerPaint?=nil
        var appearance:FlightAlbum.Appearance {Self.appearance(aircraft,paint:paint?.evidence)}
        static func appearance(_ aircraft:AirframeMesh,paint:LocalAirlinerPaint.Evidence?,draft:UUID?=nil)->FlightAlbum.Appearance {
            .init(modelSHA256:aircraft.sourceSHA256,paintSHA256:paint?.finishSHA256,githubMarkSHA256:paint?.githubMarkSHA256,
                  xMarkSHA256:paint?.xMarkSHA256,sessionDraft:draft)
        }
    }
    enum Issue:LocalizedError {
        case directory,unavailable,integrity,switchIncompatible
        var errorDescription:String? {
            switch self {
            case .directory:"Choose a regular local Hangar directory without symlinks."
            case .unavailable:"No matching local Hangar model. Prepare the paint variant or select the stock GLB explicitly."
            case .switchIncompatible:"The local aircraft is missing original geometry, camera, controls or required optical surfaces. Current aircraft retained."
            case .integrity:"The local aircraft or paint-package manifest failed its integrity check."
            }
        }
    }

    private struct Metadata:Decodable {
        let schema,bytes:Int
        let source,aircraft,digest:String
        let bound,unbound:[String]
    }
    private let root:URL
    private let useFleetPaint:Bool
    init(root:URL,useFleetPaint:Bool=false)throws {
        self.useFleetPaint=useFleetPaint
        let u=root.standardizedFileURL
        guard u.isFileURL,u.resolvingSymlinksInPath().path==u.path,
              (try u.resourceValues(forKeys:[.isDirectoryKey])).isDirectory==true else {throw Issue.directory}
        self.root=u
    }
    private func choices(_ profile:FlightAirframe)throws -> [Choice] {
        let plane=HangarFinishes.id(profile),path=root.appendingPathComponent(plane,isDirectory:true)
        guard FileManager.default.fileExists(atPath:path.path) else {return []}
        guard path.resolvingSymlinksInPath().path==path.path,
              (try path.resourceValues(forKeys:[.isDirectoryKey])).isDirectory==true else {throw Issue.directory}
        let names=try FileManager.default.contentsOfDirectory(atPath:path.path)
        guard names.count<=128 else {throw Issue.directory}
        var choices=[Choice]()
        let stock=path.appendingPathComponent("stock.glb")
        if let props=try? stock.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]),
           props.isRegularFile==true,props.isSymbolicLink != true,stock.resolvingSymlinksInPath().path==stock.path {
            let folder=path.appendingPathComponent("stock-paint",isDirectory:true)
            var choice=Choice(id:"stock",aircraft:profile,finish:.factory(profile),bound:[],unbound:[],
                              bytes:nil,path:stock)
            if useFleetPaint && profile == .heavy {
                if (try? FileManager.default.destinationOfSymbolicLink(atPath:folder.path)) != nil {throw Issue.directory}
                if FileManager.default.fileExists(atPath:folder.path) {
                    guard folder.resolvingSymlinksInPath().path==folder.path,
                          try folder.resourceValues(forKeys:[.isDirectoryKey]).isDirectory==true else {throw Issue.directory}
                    let (finish,_)=try LocalAirlinerPaint.readFinish(folder)
                    choice=Choice(id:"stock",aircraft:profile,finish:finish,bound:[],unbound:[],
                                  bytes:nil,path:stock,stockPaint:folder)
                }
            }
            choices.append(choice)
        }
        let maps:Set<String>=profile == .light ? ["Mat_FuselagePaint","GitHub_livery","X_livery"] : ["Skin","Wing","Fin"]
        let required:Set<String>=profile == .light ? ["Mat_FuselagePaint"] : maps
        for name in names.sorted() {
            guard name.range(of:#"\A[a-f0-9]{64}\.json\z"#,options:.regularExpression) != nil else {continue}
            let id=String(name.dropLast(5))
            let model=path.appendingPathComponent(id+".glb")
            let record=path.appendingPathComponent(name)
            guard let bytes=try? HangarFinishes.read(record,cap:16384),
                  let m=try? JSONDecoder().decode(Metadata.self,from:bytes),
                  let fields=try? JSONSerialization.jsonObject(with:bytes) as? [String:Any],
                  let draft=fields["finish"] as? [String:Any],let raw=try? JSONSerialization.data(withJSONObject:draft),
                  let type=draft["livery"] as? String,AircraftFinish.schemes(profile).contains(where:{$0.rawValue==type}),
                  m.schema==1,m.source==Self.source,m.aircraft==plane,m.digest==id,
                  required.isSubset(of:Set(m.bound)),Set(m.bound).union(m.unbound)==maps,
                  Set(m.bound).isDisjoint(with:m.unbound),m.bound.count+m.unbound.count==maps.count,
                  model.resolvingSymlinksInPath().path==model.path,
                  let props=try? model.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey,.isSymbolicLinkKey]),
                  props.isRegularFile==true,props.isSymbolicLink != true,props.fileSize==m.bytes,
                  (28...32*1024*1024).contains(m.bytes) else {continue}
            let finish=AircraftFinish(aircraft:profile,data:raw)
            choices.append(Choice(id:id,aircraft:profile,finish:finish,bound:m.bound,unbound:m.unbound,bytes:m.bytes,path:model))
        }
        return choices
    }
    func inventory(_ state:HangarFinishes)throws -> [Aircraft] {
        try HangarFinishes.aircraft.map { profile in
            let light=profile == .light,id=HangarFinishes.id(profile)
            let list=try choices(profile),desired=state.finish(profile)
            let matching=list.first(where:{$0.finish.matching(desired)})?.id
            let stock=desired.matching(.factory(profile)) ? list.first(where:{$0.paintsStock})?.id:nil
            return Aircraft(id:id,name:light ? "Cirrus SR22T G7" : "Airbus A350-1000",tag:light ? "N227SR" : "N350FX",
                profile:profile,wingspan:light ? 11.67 : 64.75,cruise:profile.tuning.propulsion.clean.cruise,
                choices:list,selected:matching ?? stock,savedFinish:desired,
                localBadges:LocalSponsorArt(root.appendingPathComponent(id,isDirectory:true)),
                cirrusBase:light ? root.appendingPathComponent(id,isDirectory:true).appendingPathComponent("cirrus-base.png"):nil)
        }
    }
    func inspectAirlinerDraft(_ finish:AircraftFinish,art:LocalSponsorArt)throws->(model:AirframeMesh,slots:AirlinerPaintAdmission.Slots) {
        // Only the checked factory path is used, never a baked variant, a
        // pending picker choice, or the active flight's mutable GPU textures.
        guard let stock=try choices(.heavy).first(where:{$0.id=="stock"}) else {throw Issue.unavailable}
        let bytes=try HangarFinishes.read(stock.path,cap:32*1024*1024)
        return try AirlinerPaintAdmission.prepare(bytes,finish:finish,artwork:art.available)
    }

    func inspectCirrusDraft(_ finish:AircraftFinish,art:LocalSponsorArt)throws->(model:AirframeMesh,base:LocalCirrusBase.InspectionAtlas) {
        guard let stock=try choices(.light).first(where:{$0.id=="stock"}) else {throw Issue.unavailable}
        let base=try LocalCirrusBase.inspectionAtlas(in:stock.path.deletingLastPathComponent())
        let bytes=try HangarFinishes.read(stock.path,cap:32*1024*1024)
        return (try CirrusInspectionPaint.prepare(bytes,finish:finish,artwork:art.available),base)
    }

    func archivedBoard(_ profile:FlightAirframe,appearance:FlightAlbum.Appearance,optics:Bool)throws -> Board {
        // Ephemeral paint is verifiable only on the still-active aircraft.
        guard appearance.sessionDraft==nil else {throw Issue.unavailable}
        let list=try choices(profile)
        guard let choice=list.first(where:{$0.id==appearance.modelSHA256}) ?? list.first(where:{$0.id=="stock"})
        else {throw Issue.unavailable}
        let loaded=try switching(to:profile,id:choice.id,optics:optics)
        guard loaded.appearance==appearance else {throw Issue.integrity}
        return loaded
    }

    func switching(to profile:FlightAirframe,id:String,optics:Bool)throws->Board {
        let candidate=try board(profile:profile,id:id,optics:optics)
        guard candidate.aircraft.admitsSwitch(to:profile,optics:optics) else {throw Issue.switchIncompatible}
        return candidate
    }

    func board(profile:FlightAirframe,id:String,optics:Bool=false)throws -> Board {
        guard let choice=try choices(profile).first(where:{$0.id==id}) else {throw Issue.unavailable}
        if let folder=choice.stockPaint {
            guard optics,profile == .heavy,choice.id=="stock" else {throw Issue.switchIncompatible}
            let (model,paint)=try LocalAirlinerPaint.load(folder,file:choice.path)
            guard paint.finish.matching(choice.finish) else {throw Issue.integrity}
            return Board(aircraft:model,choice:choice,paint:paint)
        }
        let image=try HangarFinishes.read(choice.path,cap:32*1024*1024)
        if let bytes=choice.bytes {
            guard image.count==bytes,LocalDigest.sha256(image)==choice.id else {throw Issue.integrity}
        }
        let parsed=try AirframeMesh(data:image,optics:optics)
        if choice.bytes != nil {
            guard let stamp=parsed.sealedPaint,stamp.source==Self.source,stamp.aircraft==HangarFinishes.id(profile),
                  stamp.bound==choice.bound,stamp.unbound==choice.unbound,
                  try stamp.forAircraft(profile).matching(choice.finish) else {throw Issue.integrity}
        }
        return Board(aircraft:parsed,choice:choice)
    }
}
