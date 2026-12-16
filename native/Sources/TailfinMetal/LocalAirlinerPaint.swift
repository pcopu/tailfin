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
        let model = try AirframeMesh.read(file: file, finish: finish, optics: true, paintAirliner: true)
        guard model.admitsSwitch(to: .heavy, optics: true), AirlinerBodyPaint.draw(finish) != nil,
              AirlinerFinPaint.draw(finish) != nil else { throw AirframeLiveFinish.Issue.material }
        var counts = [String:Int]()
        for (index, role) in model.airlinerMaps {
            let s = model.surfaces[index]
            let vertices = model.vertices[s.start..<(s.start+s.count)]
            var lo = SIMD2<Float>(repeating: .infinity), hi = -lo
            for v in vertices {
                lo = SIMD2(min(lo.x,v.uv.x), min(lo.y,v.uv.y))
                hi = SIMD2(max(hi.x,v.uv.x), max(hi.y,v.uv.y))
            }
            guard hi.x > lo.x, hi.y > lo.y else { throw AirframeLiveFinish.Issue.material }
            counts[role,default:0] += 1
        }
        let evidence = Evidence(finishSHA256: LocalDigest.sha256(data),
            githubMarkSHA256: github.1, xMarkSHA256: x.1,
            skin: counts["Skin", default:0], wing: counts["Wing", default:0],
            fin: counts["Fin", default:0], accents: model.appliedFinishAccents)
        return (model, Self(finish: finish, art: LocalSponsorArt(github: github.0, x: x.0), evidence: evidence))
    }
}
