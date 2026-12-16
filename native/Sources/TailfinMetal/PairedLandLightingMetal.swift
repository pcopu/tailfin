// Classify only the already admitted local photo. This never edits the source
// imagery, the terrain triangles, or the separate coastal-water classifier.
enum PairedLandLightingMetal {
    struct Evidence:Encodable,Sendable {
        let transform="original-browser"
        let scope:String
        let sampleGrid=257
        let minimumHeightMetres:Int?
        init(continuous:Bool=false) {
            scope=continuous ? "finite-continuous-paired-land":"finite-elevated-paired-land"
            minimumHeightMetres=continuous ? nil:38
        }
        let albedoInput="paired-257"
        let geometryChanged=false
    }
    static let source="""
    float pairedLandSharpWeight(float metres) {return 1.f-smoothstep(16000.f,48000.f,metres);}
    """
}
