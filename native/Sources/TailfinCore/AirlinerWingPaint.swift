// Native draw recipe from Felix Yang's MIT src/aircraft/models/a350/paint.ts paintWing.
import Foundation

public enum AirlinerWingPaint {
    public static let width=2048,height=1024
    public struct Command:Encodable,Sendable {
        public let kind:String,ink:UInt32,args:[Double]
        public let text:String?
        init(_ kind:String,_ ink:UInt32,_ args:[Double],text:String?=nil) {self.kind=kind;self.ink=ink;self.args=args;self.text=text}
    }

    public static func draw(_ scheme:AircraftFinish.Scheme)->[Command] {
        let base:UInt32,trim:UInt32
        switch scheme {
        case .cobalt:(base,trim)=(0x16316b,0xff5621)
        case .midnight:(base,trim)=(0x10243e,0xc9672e)
        case .glacier:(base,trim)=(0x074657,0x1bc5c0)
        case .meridian:(base,trim)=(0x76172e,0xf24439)
        }
        var ops:[Command]=[.init("fillRect",0xe6ebf0,[0,0,2048,1024]),.init("fillRect",0xd3dbe1,[185,196,1654,493])]
        for (y,h,n) in [(23.0,114.0,8),(192,272,18),(465,87,9),(553,154,13),(750,238,7)] {
            for i in 0..<n {
                let x=203+1665*Double(i)/Double(n),w=1665/Double(n)
                ops.append(.init("roundRect",0x657786,[x,y,w,h,2,1.4]))
                var stud=x+3
                while stud<x+w-2 {
                    ops.append(.init("fillRect",0x96a1ac,[stud,y+4,1.21,1.5]))
                    ops.append(.init("fillRect",0x96a1ac,[stud,y+h-5,1.21,1.5]))
                    stud+=6
                }
            }
        }
        ops.append(.init("strokeRect",0x495668,[228,214,920,272,3]))
        for x in stride(from:241.0,to:1160,by:91) {
            ops.append(.init("fillRect",0x859398,[x,491,4,21]))
            ops.append(.init("circle",0x495668,[x,266,5,3]))
        }
        ops.append(.init("polygon",base,[1943,-20,1752,1044,2048,1044,2048,-20]))
        ops.append(.init("line",trim,[1917,-20,1726,1044,28]))
        return ops
    }
}

public enum AirlinerFinPaint {
    public static let width=2048,height=1024
    public static func draw(_ finish:AircraftFinish)->[AirlinerWingPaint.Command]? {
        guard let scheme=AircraftFinish.Scheme(rawValue:finish.livery) else {return nil}
        let name=finish.airline.text.uppercased(),visible=finish.airline.visible
        let inks:(base:UInt32,shadow:UInt32,stripe:UInt32,trim:UInt32,foil:UInt32)
        switch scheme {
        case .cobalt:inks=(0x16316b,0x101c37,0x156be1,0xff5621,0xffbc57)
        case .midnight:inks=(0x10243e,0x071832,0x234766,0xc9672e,0xefc082)
        case .glacier:inks=(0x074657,0x082734,0x107f90,0x1bc5c0,0xaefff2)
        case .meridian:inks=(0x76172e,0x3a0b23,0xbc183c,0xf24439,0xffc49a)
        }
        var tape=[AirlinerWingPaint.Command]()
        func put(_ op:String,_ args:[Double]=[],_ ink:UInt32=0) {tape.append(.init(op,ink,args))}
        func glyph(_ points:[Double],_ ink:UInt32) {put("polygon",points,ink)}
        for port in [true,false] {
            put("save");put("translate",[port ? 0:2048,1024]);put("scale",[port ? 1024.0/21:-1024.0/21,-1024/11.2])
            put("clipRect",[0,0,21,11.2])
            put("gradient",[0,0,21,11.2,0,0,0,11.2,Double(inks.shadow)],inks.stripe)
            for (d,ink) in [(0.0,inks.trim),(0.095,inks.foil),(0.48,inks.base),(0.69,inks.stripe),(0.77,inks.base)] {
                put("begin",[0,-2]);put("to",[1,1-d])
                if scheme == .meridian {put("to",[14,2.7-d]);put("to",[22,8-d])}
                else {put("curve",[16,1.73-d,15,4-d,22,7.84-d])}
                put("to",[22,-2]);put("fill",[],ink)
            }
            put("fillRect",[0,10.688,21,0.139],inks.foil)
            put("save");put("translate",[13.7,6.6]);put("transform",[port ? 1:-1,0,-0.448,-1,0,0])
            if visible && name != "TAILFIN" && name != "FELIX YANG" {
                tape.append(.init("lettering",0xf9f8ec,[0,0,6.17,3.95*0.76,1],text:finish.tailLetters))
            } else if visible {
                put("save");put("translate",[0,0])
                if name=="TAILFIN" {
                    put("scale",[6.17/64,3.95/46]);put("translate",[-31,-32])
                    glyph([7,42,23,38,41,10,52,10,43,35,53,33,56,36,18,45],0xf9f8ec)
                    glyph([13,52,46,42,40,48,14,54],inks.foil)
                } else {
                    put("scale",[6.17/116,3.95/72]);put("translate",[-58,-36])
                    glyph([2,8,54,8,60,21,12,21],0xf9f8ec)
                    glyph([16,26,53,26,46,37,34,37,28,57,12,68,24,37,20,37],0xf9f8ec)
                    glyph([59,8,73,8,78,23,95,6,115,6,83,37,78,53,59,65,69,36],inks.foil)
                    glyph([34,62,58,46,55,56,30,72],inks.foil)
                }
                put("restore")
            }
            put("restore");put("restore")
        }
        return tape
    }
}
