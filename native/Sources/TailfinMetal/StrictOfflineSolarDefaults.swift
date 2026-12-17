/// The pinned original opening/reset sun, not a clock, location choice or
/// preference. An already prepared frame or selected sun owns its value.
enum StrictOfflineSolarDefaults {
    static func missingSun(strict:Bool,prepared:Bool,current:SIMD2<Double>?)->SIMD2<Double>? {
        guard strict,!prepared,current==nil else {return nil}
        return SIMD2(12,318)
    }
}
