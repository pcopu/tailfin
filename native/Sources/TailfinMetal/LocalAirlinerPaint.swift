import Foundation
import TailfinCore

/// Private, caller-supplied marks and finish. Never infer an identity from
/// another asset or swap a prepared/baked livery for the generated one.
struct LocalAirlinerPaint: Sendable {
    struct Evidence: Encodable, Sendable {
        let source = "native-airliner"
        let finishSHA256: String
        let githubMarkSHA256, xMarkSHA256: String?
        let skin, wing, fin, accents: Int
    }
    let finish: AircraftFinish
    let art: LocalSponsorArt
    let evidence: Evidence

    static func readFinish(_ folder: URL) throws -> (AircraftFinish, Data) {
        let data = try HangarFinishes.read(folder.appendingPathComponent("finish.json"), cap: 16_384)
        let draft = try JSONDecoder().decode(AircraftFinish.Draft.self, from: data)
        return (try draft.finish(.heavy), data)
    }

    static func load(_ folder: URL, file: URL) throws -> (AirframeMesh, Self) {
        let root = folder.standardizedFileURL
        let (finish, data) = try readFinish(root)
        func sponsor(_ service: SponsorPaint.Service, enabled: Bool) throws -> ([SponsorPath.Segment]?, String?) {
            guard enabled else { return (nil, nil) }
            let raw = try HangarFinishes.read(root.appendingPathComponent(service.rawValue + "-mark.path"), cap: 1024)
            guard let outline = SponsorPaint.artwork(raw, service: service) else {
                throw AirframeLiveFinish.Issue.material
            }
            return (outline, LocalDigest.sha256(raw))
        }
        let github = try sponsor(.github, enabled: finish.github.visible)
        let x = try sponsor(.x, enabled: finish.x.visible)
        let art=LocalSponsorArt(github:github.0,x:x.0)
        let stock=try HangarFinishes.read(file,cap:32*1024*1024)
        let result=try AirlinerPaintAdmission.prepare(stock,finish:finish,artwork:art.available)
        let slots=result.slots
        let evidence=Evidence(finishSHA256:LocalDigest.sha256(data),githubMarkSHA256:github.1,xMarkSHA256:x.1,
            skin:slots.skin,wing:slots.wing,fin:slots.fin,accents:slots.accents)
        return (result.model,Self(finish:finish,art:art,evidence:evidence))
    }
}
