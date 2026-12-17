import Foundation
import TailfinCore

@main struct StrictDryTopFixture {
    struct Row:Encodable {
        let requested:Double
        let nearBake,farBake:Bool
        let retained:Double?
    }
    static func main()throws {
        typealias S=StrictDryCloudShadow
        let solar=SIMD3<Double>(0.48,0.55,-0.684),focus=SIMD2<Double>(0,0),sigma=0.028
        let cover=0.72,cloudBase=2200.0
        func shape(_ top:Double,base:Double=2200,coverage:Double=0.72,overcast:Double=0.02,
                   storm:Double=0,clearance:Double=0.21,imc:Double=0,hero:SIMD2<Double> = .zero)->CloudCacheSchedule.Shape {
            .init(base:base,top:top,coverage:coverage,overcast:overcast,storm:storm,clearance:clearance,imc:imc,hero:hero)
        }
        var schedule=CloudCacheSchedule(),rows:[Row]=[]
        let tops:[Double]=[6800,6818,6850,6905,(6905.0).nextUp,6918,6960,6905,6820,6800,6695,(6695.0).nextDown,6680,6800,6800]
        for top in tops {
            let current=shape(top)
            let work=schedule.begin(focus:focus,shape:current,light:solar,sigma:sigma)
            let proof=schedule.completedReceiverTop(focus:focus,shape:current,light:solar,sigma:sigma)
            rows.append(.init(requested:top,nearBake:work?.near.field ?? false,farBake:work?.far.field ?? false,retained:proof?.baked))
            if let work {
                precondition(proof==nil)
                precondition(schedule.finish(serial:work.serial,succeeded:true))
            }
        }

        var n=0
        func reject(_ condition:Bool) {precondition(condition);n+=1}
        func proof(_ top:Double)->CloudCacheSchedule.ReceiverTop? {
            schedule.completedReceiverTop(focus:focus,shape:shape(top),light:solar,sigma:sigma)
        }
        precondition(proof(6850)?.baked==6800)
        let retained=proof(6850)!
        precondition(retained.current==6850)
        for changed in [shape(6850,base:2201),shape(6850,coverage:cover+0.00001),shape(6850,overcast:0.021),
                        shape(6850,storm:0.02),shape(6850,clearance:0.22),shape(6850,imc:0.01),
                        shape(6850,hero:SIMD2(1,0)),shape(.infinity),shape(.nan),shape((6905.0).nextUp)] {
            reject(schedule.completedReceiverTop(focus:focus,shape:changed,light:solar,sigma:sigma)==nil)
        }
        reject(schedule.completedReceiverTop(focus:SIMD2(1280,0),shape:shape(6850),light:solar,sigma:sigma)==nil)
        reject(schedule.completedReceiverTop(focus:focus,shape:shape(6850),light:solar+SIMD3(0.0002,0,0),sigma:sigma)==nil)
        reject(schedule.completedReceiverTop(focus:focus,shape:shape(6850),light:solar,sigma:sigma+Double.ulpOfOne)==nil)
        reject(proof(6800)==nil)
        precondition(proof(6905)?.baked==6800 && proof(6810)?.baked==6800)

        final class Token {}
        let ids=(0..<16).map {_ in Token()}
        func id(_ i:Int)->ObjectIdentifier {ObjectIdentifier(ids[i])}
        func cache(_ i:Int,_ top:Double,wrong:Int=0)->S.Input {
            let floor=cloudBase-400
            return .init(field:.init(output:id(wrong==1 ? 12:i),noise:id(wrong==2 ? 12:7),weather:id(wrong==3 ? 12:8),
                  layers:SIMD4(Float(cloudBase),Float(top),0,0.02),
                  style:SIMD4(0,0,wrong==4 ? 0.22:0.21,0),coverage:SIMD4(wrong==5 ? 0.73:Float(cover),0,0,0),
                  placement:SIMD4(wrong==6 ? 1:0,0,i==0 ? 40960:249600,Float(floor)),
                  dimensions:SIMD3(i==0 ? 256:208,i==0 ? 56:32,Float(top-floor+280)+(wrong==7 ? 1:0))),
                lightOutput:id(wrong==8 ? 12:2+i),ray:SIMD4(SIMD3<Float>(solar+(wrong==9 ? SIMD3(0.01,0,0):.zero)),0),
                sigma:wrong==10 ? 0.029:Float(sigma))
        }
        func basis(_ top:Double,_ at:Double=1,_ wind:SIMD2<Double> = SIMD2(3,2))->S.Basis {
            .init(eye:SIMD3(0,4000,0),wind:wind,sun:solar,base:cloudBase,top:top,elapsed:at)!
        }
        var h=S.History()
        reject(!h.admitsCompletedTop(retained,near:cache(0,6850),far:cache(1,6850),basis:basis(6850)))
        h.near.record(cache(0,6800),fieldWrote:true,lightWrote:true)
        reject(!h.admitsCompletedTop(retained,near:cache(0,6850),far:cache(1,6850),basis:basis(6850)))
        h.far.record(cache(1,6800),fieldWrote:true,lightWrote:true)
        precondition(!h.admits(near:cache(0,6850),far:cache(1,6850)))
        for _ in 0..<20 {
            precondition(h.admitsCompletedTop(retained,near:cache(0,6850),far:cache(1,6850),basis:basis(6850)))
        }
        for bad in 1...10 {
            reject(!h.admitsCompletedTop(retained,near:cache(0,6850,wrong:bad),far:cache(1,6850),basis:basis(6850)))
            reject(!h.admitsCompletedTop(retained,near:cache(0,6850),far:cache(1,6850,wrong:bad),basis:basis(6850)))
        }
        reject(!h.admitsCompletedTop(retained,near:cache(0,6850),far:cache(1,6850),basis:basis(6851)))
        reject(!h.admitsCompletedTop(retained,near:cache(1,6850),far:cache(0,6850),basis:basis(6850)))
        let witness=S.Receipt(command:id(10),near:id(2),far:id(3),basis:basis(6850))
        precondition(witness.matches(command:id(10),near:id(2),far:id(3),basis:basis(6850)))
        reject(!witness.matches(command:id(11),near:id(2),far:id(3),basis:basis(6850)))
        reject(!witness.matches(command:id(10),near:id(2),far:id(3),basis:basis(6850,2)))
        reject(!witness.matches(command:id(10),near:id(2),far:id(3),basis:basis(6850,1,SIMD2(4,2))))
        reject(!witness.matches(command:id(10),near:id(2),far:id(3),basis:basis(6800)))

        let due=schedule.begin(focus:focus,shape:shape((6905.0).nextUp),light:solar,sigma:sigma)!
        precondition(due.near.field&&due.far.field)
        reject(proof(6850)==nil)
        reject(!schedule.finish(serial:due.serial+1,succeeded:true))
        reject(proof(6850)==nil)
        reject(!schedule.finish(serial:due.serial,succeeded:false))
        reject(proof(6850)==nil)
        let repaired=schedule.begin(focus:focus,shape:shape(6910),light:solar,sigma:sigma)!
        precondition(repaired.near.field&&repaired.far.field)
        precondition(schedule.finish(serial:repaired.serial,succeeded:true))
        precondition(proof(6915)?.baked==6910)
        reject(!h.admitsCompletedTop(proof(6915)!,near:cache(0,6915),far:cache(1,6915),basis:basis(6915)))
        h.near.record(cache(0,6910),fieldWrote:true,lightWrote:true)
        reject(!h.admitsCompletedTop(proof(6915)!,near:cache(0,6915),far:cache(1,6915),basis:basis(6915)))
        h.far.record(cache(1,6910),fieldWrote:true,lightWrote:true)
        precondition(h.admitsCompletedTop(proof(6915)!,near:cache(0,6915),far:cache(1,6915),basis:basis(6915)))
        struct Result:Encodable {let timeline:[Row];let refusals:Int;let rendered=false}
        FileHandle.standardOutput.write(try JSONEncoder().encode(Result(timeline:rows,refusals:n)))
    }
}
