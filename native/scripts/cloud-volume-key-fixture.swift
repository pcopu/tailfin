import Foundation
import TailfinCore

@main struct SourceCloudVolumeKeyFixture {
    struct Row: Encodable {
        let elevation:Double
        let sun:[Double]
        let direction:[Double]?
        let color:[Double]?
        let moonlight:Double?
    }
    static func vec(_ v:SIMD3<Double>)->[Double] {[v.x,v.y,v.z]}

    static func main() throws {
        let elevations=[-90.0,-45,-20,(-11.0).nextDown,-11,(-11.0).nextUp,(-4.0).nextDown,-4,(-4.0).nextUp,0,5,90]
            + (0...6400).map {-30 + Double($0)/128}
        let rows=elevations.map {el in
            let sun=Daylight.direction(for:SIMD2(el,238))
            let key=CloudVolumeKey.originalNight(elevation:el)
            return Row(elevation:el,sun:vec(sun),direction:key.map {vec($0.direction)},
                        color:key.map {vec($0.color)},moonlight:key?.moonlight)
        }
        for invalid in [-91.0,91,.infinity,-.infinity,.nan] {
            precondition(CloudVolumeKey.originalNight(elevation:invalid)==nil)
        }
        for mask in 0..<16 {
            let x=(mask&1)>0,y=(mask&2)>0,z=(mask&4)>0,w=(mask&8)>0
            precondition(CloudVolumeKey.admits(hdr:x,originalClouds:y,frozen:z,sharedPreviewCache:w)==(mask==3))
        }
        let shape=CloudCacheSchedule.Shape(base:2200,top:7100,coverage:0.51,overcast:0,storm:0,clearance:0.1,imc:0,hero:.zero)
        var timeline=CloudCacheSchedule()
        let solar=Daylight.direction(for:SIMD2(-3.99,238))
        let first=timeline.begin(focus:.zero,shape:shape,light:solar,sigma:1.22)!
        precondition(first.near.light && first.near.field && first.far.light && first.far.field)
        precondition(timeline.finish(serial:first.serial,succeeded:true))
        let moon=CloudVolumeKey.originalNight(elevation:-4.01)!
        let changed=timeline.begin(focus:.zero,shape:shape,light:moon.direction,sigma:1.22)!
        precondition(changed.near.light && !changed.near.field && changed.far.light && !changed.far.field)
        precondition(timeline.finish(serial:changed.serial,succeeded:true))
        let later=CloudVolumeKey.originalNight(elevation:-12)!
        precondition(later.color != moon.color && later.direction==moon.direction)
        precondition(timeline.begin(focus:.zero,shape:shape,light:later.direction,sigma:1.22)==nil)
        let returned=timeline.begin(focus:.zero,shape:shape,light:solar,sigma:1.22)!
        precondition(returned.near.light && returned.far.light && !returned.near.field && !returned.far.field)
        FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
    }
}
