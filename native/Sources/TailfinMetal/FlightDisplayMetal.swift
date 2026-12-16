// Three.js r187's ACES Filmic fit and display transfer (see THREE-NOTICE.txt).
// Kept separate so the exact production expression can be exercised by portable Clang.
enum FlightDisplayMetal {
    static let source = """
inline float3 tailfinOriginalDisplay(float3 rgb, float exposure) {
    const float3 c = rgb * (exposure / 0.6f);
    // Scalar TSL mat3 constructors initialize Matrix3 from rows. Multiply
    // explicitly by columns, as in the emitted browser matrix.
    const float3 a = c.x * float3(0.59719f, 0.07600f, 0.02840f)
                   + c.y * float3(0.35458f, 0.90834f, 0.13383f)
                   + c.z * float3(0.04823f, 0.01566f, 0.83777f);
    const float3 b = (a * (a + 0.0245786f) - 0.000090537f)
                   / (a * (a * 0.983729f + 0.4329510f) + 0.238081f);
    const float3 linear = clamp(b.x * float3(1.60475f, -0.10208f, -0.00327f)
                              + b.y * float3(-0.53108f, 1.10813f, -0.07276f)
                              + b.z * float3(-0.07367f, -0.00605f, 1.07602f), 0.0f, 1.0f);
    return select(1.055f*pow(linear,float3(0.41666f))-0.055f,12.92f*linear,linear<=0.0031308f);
}
"""
}
