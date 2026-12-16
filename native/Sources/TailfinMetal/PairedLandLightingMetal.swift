// Classify only the already admitted local photo. This never edits the source
// imagery, the terrain triangles, or the separate coastal-water classifier.
enum PairedLandLightingMetal {
    struct Evidence:Encodable,Sendable {
        let transform="original-browser"
        let scope:String
        let sampleGrid=257
        let minimumHeightMetres:Int?
        let albedoInput:String
        init(continuous:Bool=false,ridgePhotoUsesAuthoredTint:Bool?=nil) {
            scope=ridgePhotoUsesAuthoredTint != nil ? "finite-refined-photographic-land" :
                (continuous ? "finite-continuous-paired-land":"finite-elevated-paired-land")
            minimumHeightMetres=continuous ? nil:38
            albedoInput=ridgePhotoUsesAuthoredTint.map {
                $0 ? "paired-authored-2048-land-tint-only":"paired-257-control"
            } ?? "paired-257"
        }
        let geometryChanged=false
    }
    static let source="""
    float pairedLandSharpWeight(float metres) {return 1.f-smoothstep(16000.f,48000.f,metres);}
    """
}
