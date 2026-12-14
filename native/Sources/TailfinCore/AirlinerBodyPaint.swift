// Native A350 atlas geometry from Felix Yang's MIT Tailfin a350/paint.ts.
import Foundation

public enum AirlinerBodyPaint {
    public static func draw(_ f:AircraftFinish)->[AirlinerWingPaint.Command]? {
        guard let scheme=AircraftFinish.Scheme(rawValue:f.livery) else {return nil}
        let inks:(base:UInt32,shadow:UInt32,trim:UInt32,foil:UInt32,stripe:UInt32)
        switch scheme {
        case .cobalt:inks=(0x16316b,0x101c37,0xff5621,0xffbc57,0x156be1)
        case .midnight:inks=(0x10243e,0x071832,0xc9672e,0xefc082,0x234766)
        case .glacier:inks=(0x074657,0x082734,0x1bc5c0,0xaefff2,0x107f90)
        case .meridian:inks=(0x76172e,0x3a0b23,0xf24439,0xffc49a,0xbc183c)
        }
        let ice:UInt32=0xf5f8f7,skin:UInt32=0x657281
        var tape=[AirlinerWingPaint.Command]()
        func emit(_ op:String,_ args:[Double]=[],_ ink:UInt32=0,text:String?=nil) {
            tape.append(.init(op,ink,args,text:text))
        }
        emit("fillRect",[0,0,4096,1024],ice)
        let unit=4096/73.79
        for port in [true,false] {
            emit("save");emit("translate",[port ? 0:4096,port ? 256:768])
            emit("scale",[port ? unit:-unit,1024/13.6]);emit("clipRect",[0,-3.4,73.79,6.8])
            for (offset,ink) in [(-0.21,inks.trim),(-0.125,inks.foil),(0.036,inks.base)] {
                emit("begin",[-1,3.6]);emit("to",[-1,1.65+offset])
                if scheme == .meridian {emit("to",[30,2.86+offset]);emit("to",[51,0.98+offset])}
                else {emit("curve",[19,0.74+offset,34,(scheme == .glacier ? 4.7:3.39)+offset,51,0.98+offset])}
                emit("curve",[61,-0.32+offset,60.5,-4.22+offset,69,-4.32+offset])
                emit("to",[75,-4.65]);emit("to",[75,4.01]);emit("fill",[],ink)
            }
            emit("begin",[43,3.29]);emit("curve",[53,2.03,60,0.54,69,-3.4])
            emit("to",[75,-3.5]);emit("to",[75,3.4]);emit("fill",[],inks.stripe)
            var j=1.92
            while j<72 {
                emit("begin",[j,-3.3]);emit("to",[j,3.3]);emit("stroke",[0.015,0.21],0x213144)
                j+=1.945
            }
            for d in [7.6,19,42.09,60.4] {
                emit("roundRect",[d-0.594,-1.349,1.188,2.284,0.224,0.031],skin)
                emit("fillRect",[d-0.29,-0.04,0.58,0.079],0xb7bdc6)
                emit("fillRect",[d-0.176,-0.032,0.358,0.05],0xc9672e)
                emit("fillRect",[d-0.223,-1.445,0.435,0.051],0x949ea6)
                emit("fillRect",[d-0.459,0.726,0.075,0.092],0x949ea6)
            }
            emit("begin",[2.013,-1.5]);emit("to",[1.699,2.51]);emit("stroke",[0.03],skin)
            emit("roundRect",[9.85,1.19,3.949,1.352,0.269,0.03],skin)
            emit("roundRect",[48.82,1.484,3.98,1.033,0.22,0.03],skin)
            emit("save")
            if !port {emit("translate",[73.79,0]);emit("scale",[-1,1])}
            func at(_ x:Double)->Double {port ? x:73.79-x}
            if f.airline.visible {
                let upper=f.airline.text.uppercased()
                if upper=="TAILFIN" || upper=="FELIX YANG" {
                    let mark=OriginalPaintMarks.vector(creator:upper=="FELIX YANG",title:false,x:at(13.36),y:-1.81,w:2.45,h:1.58,ink:inks.base,accent:inks.trim)
                    let title=OriginalPaintMarks.vector(creator:upper=="FELIX YANG",title:true,x:at(30.381),y:-1.703,w:18.294,h:1.166,ink:inks.shadow,accent:inks.trim)
                    tape+=mark+title
                } else {
                    emit("lettering",[at(13.36),-1.81,2.45,1.58*0.76,1],inks.base,text:f.tailLetters)
                    emit("lettering",[at(30.381),-1.703,18.294,1.166,1],inks.shadow,text:f.airline.text)
                }
            }
            emit("lettering",[at(4.775),0.63,3.45,0.369,0],inks.shadow,text:"A350-1000")
            emit("lettering",[at(57.66),0.397,2.77,0.429,0],ice,text:"N350FX")
            if f.github.visible && !f.github.text.isEmpty {
                emit("github",[at(port ? 46.444:53.552),-1.536,6.38,0.966],inks.trim,text:f.github.text)
            }
            if f.x.visible && !f.x.text.isEmpty {
                emit("x",[at(port ? 53.192:46.804),-1.536,5.7,0.966],inks.trim,text:f.x.text)
            }
            emit("restore");emit("restore")
        }
        return tape
    }
}
