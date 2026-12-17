// Analytic polar elevation and atlas drift from Felix Yang's MIT Tailfin.
import Foundation

public enum PolarTerrain {
    private static func hash(_ x: Double, _ z: Double) -> Double {
        func fraction(_ t: Double) -> Double { t - floor(t) }
        let a = fraction((x - floor(x / 512) * 512) * 0.1031)
        let b = fraction((z - floor(z / 512) * 512) * 0.1031)
        let d = a * (b + 33.33) + b * (a + 33.33) + a * (a + 33.33)
        let u = a + d, v = b + d
        return fraction((u + v) * u)
    }

    private static func noise(_ x: Double, _ z: Double) -> Double {
        func smooth(_ t: Double) -> Double { t*t*t * (t * (t*6 - 15) + 10) }
        let i = floor(x), j = floor(z), u = smooth(x-i), v = smooth(z-j)
        let a = hash(i,j), b = hash(i,j+1)
        let top = a + (hash(i+1,j)-a) * u
        let bottom = b + (hash(i+1,j+1)-b) * u
        return top + (bottom-top) * v
    }

    private static func field(_ x: Double, _ z: Double, ridged: Bool = false) -> Double {
        var x = x, z = z, sum = 0.0, norm = 0.0
        var weight = ridged ? 0.55 : 0.54
        for _ in 0..<3 {
            let sample = noise(x,z)
            if ridged {
                let n = sample * 2 - 1, ridge = max(0, 1 - sqrt(n*n + 0.02))
                sum += ridge*ridge * weight
                (x,z) = (x*1.62 - z*1.22 + 17.1, x*1.22 + z*1.62 - 12.4)
            } else {
                sum += sample * weight
                (x,z) = (x*1.6 - z*1.2 + 13.7, x*1.2 + z*1.6 - 9.3)
            }
            norm += weight
            weight *= 0.48
        }
        return sum / norm
    }

    public static func height(north:Bool,world:SIMD2<Double>)->Double {
        let x=world.x,z=world.y
        if !north {
            let dome = Self.field(x*0.000045 + 2.1, z*0.000045 - 1.7)
            let ridges = Self.field(x*0.00016 - 4.2, z*0.00016 + 3.5, ridged: true)
            return 2450 + dome*680 + ridges*140
        }
        let floes = Self.field(x*0.00024 + 5.7, z*0.00024 - 3.3)
        let pressure = Self.field(x*0.00065 - 1.4, z*0.00065 + 6.2, ridged: true)
        let t = min(1, max(0, (floes-0.38)/(0.56-0.38)))
        return -22 + ((1.4 + pressure*4.2) + 22) * (t*t * (3-2*t))
    }

    // The source lens has three analytic spans narrower than the default
    // 20 m map-grid spacing floor. Do not relax that floor for other inputs.
    public static func focusedGround(north:Bool,origin:SIMD2<Double>,span:Double)->GroundMesh? {
        guard [920.0,1860.0,3850.0].contains(span) else {return nil}
        return GroundMesh(count:256,spacing:span/255,origin:origin,minimumSpacing:3,sample:{
            Task.isCancelled ? nil:Self.height(north:north,world:$0)
        })
    }

    public static func drift(world:SIMD2<Double>)->Double {
        field(world.x*0.00035 + 1.3,world.y*0.00035 - 2.9)
    }
}
