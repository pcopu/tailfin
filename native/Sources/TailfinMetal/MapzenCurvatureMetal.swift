// Camera-local geometric sag from the original Tailfin terrain position node.
// Keep the signed DEM as material evidence and leave the flight sampler alone.
enum MapzenCurvatureMetal {
    static func admits(mapzen:Bool,hasMesh:Bool,hasStream:Bool,otherScene:Bool)->Bool {
        mapzen && hasMesh && hasStream && !otherScene
    }

    static let shader = """
    float mapzenCurvedHeight(float height,float2 world,float2 eye) {
        const float2 offset=world-eye;
        return max(height,0.f)-dot(offset,offset)/(2.f*6371000.f);
    }
    """
}
