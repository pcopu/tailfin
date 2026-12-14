// Swift atlas recipe from Felix Yang's MIT aircraft/models/sr22t/paint.ts and paint-patterns.ts.
public enum CirrusPaint {
    public static func draw(_ f:AircraftFinish)->[AirlinerWingPaint.Command]? {
        guard f.paintAirframe == .light,let scheme=AircraftFinish.Scheme(rawValue:f.livery) else {return nil}
        let ink:(base:UInt32,shadow:UInt32,stripe:UInt32,trim:UInt32,foil:UInt32)
        switch scheme {
        case .cobalt:ink=(0x16316b,0x101c37,0x156be1,0xff5621,0xffbc57)
        case .midnight:ink=(0x10243e,0x071832,0x234766,0xc9672e,0xefc082)
        case .glacier:ink=(0x074657,0x082734,0x107f90,0x1bc5c0,0xaefff2)
        case .meridian:ink=(0x76172e,0x3a0b23,0xbc183c,0xf24439,0xffc49a)
        }
        var tape=[AirlinerWingPaint.Command]()
        func put(_ kind:String,_ args:[Double]=[],_ color:UInt32=0,text:String?=nil) {tape.append(.init(kind,color,args,text:text))}
        func mark(_ brand:Bool,x:Double,y:Double,w:Double,h:Double,primary:UInt32,accent:UInt32) {
            guard f.airline.visible else {return}
            let name=f.airline.text.uppercased()
            if name=="TAILFIN" || name=="FELIX YANG" {
                tape+=OriginalPaintMarks.vector(creator:name=="FELIX YANG",title:!brand,x:x,y:y,w:w,h:h,ink:primary,accent:accent,race:!brand)
            } else {put("lettering",[x,y,w,brand ? h*0.76:h,1],primary,text:brand ? f.tailLetters:f.airline.text)}
        }
        put("save");put("base",[0,0,4096,4096]);put("scale",[4096,4096])
        for port in [true,false] {
            let v=port ? 0.985:0.65,vertical=0.31/2.15
            func u(_ t:Double)->Double {port ? t:1-t}
            func y(_ h:Double)->Double {1-v+0.31*(1-(h+0.54)/2.15)}
            put("save");put("translate",[port ? 0:1,1-v+0.31*(1-0.54/2.15)])
            put("scale",[port ? 1:-1,-vertical]);put("clipRect",[0,-0.54,1,2.15])
            for (k,c) in [(0.034,ink.trim),(0.012,ink.foil),(-0.018,0xf6f4ed),(-0.031,ink.shadow)] {
                put("begin",[0,-0.52]);put("to",[0,k-0.019])
                put("curve",[0.237,k+0.035,0.453,k-0.079,0.73,k+0.184])
                put("curve",[0.84,k+0.285,0.818,k+1.21,0.947,k+1.59])
                put("to",[1,1.6]);put("to",[1,-0.54]);put("close")
                if k == -0.031 {put("pathGradient",[0,-0.32,0,1.45,Double(ink.base),Double(ink.shadow)],ink.shadow)}
                else {put("fill",[],c)}
            }
            put("begin",[0.162,-0.34])
            if scheme == .meridian {put("to",[0.64,-0.13]);put("to",[0.913,0.761])}
            else {put("curve",[0.555,scheme == .glacier ? -0.24:-0.05,0.777,-0.213,0.913,0.761])}
            put("curve",[0.791,-0.21,0.68,-0.33,0.61,-0.347]);put("to",[0.162,-0.34]);put("fill",[],ink.stripe)
            put("begin",[0.495,-0.16]);put("curve",[0.71,-0.11,0.824,0.26,0.952,1.42])
            put("to",[0.982,1.45]);put("curve",[0.83,0.196,0.802,-0.17,0.495,-0.16]);put("fill",[],ink.trim)
            put("polygon",[0.784,0.171,0.985,1.489,0.985,1.625],ink.foil)
            put("fillRect",[0.85,1.29,0.132,0.022],0xf3f5f7);put("fillRect",[0.85,1.326,0.13,0.119],ink.trim)
            put("polygon",[0.853,0.715,0.91,1.29,0.993,1.29,0.942,0.715],ink.base)
            put("restore");put("save");put("translate",[u(0.891),y(0.943)])
            put("transform",[1,0,port ? -0.4:0.4,1,0,0])
            mark(true,x:0,y:0,w:0.087,h:0.07,primary:0xffffff,accent:ink.foil);put("restore")
            mark(false,x:u(0.352),y:y(0.112),w:0.256,h:0.0159,primary:ink.base,accent:ink.trim)
            mark(true,x:u(port ? 0.197:0.51),y:y(0.113),w:0.037,h:0.024,primary:ink.base,accent:ink.trim)
            if port {
                put("save");put("clipRect",[0,0.671,1,0.325]);put("transform",[1,0,-0.44,1,0.377,0])
                put("fillRect",[0.838,0.67,0.32,0.33],ink.base);put("fillRect",[0.849,0.67,0.016,0.33],ink.stripe)
                put("fillRect",[0.792,0.67,0.033,0.33],ink.trim);put("fillRect",[0.783,0.67,0.005,0.33],ink.foil);put("restore")
            }
            if f.github.visible && !f.github.text.isEmpty {put("github",[u(0.274),y(-0.111),0.093,0.0128],ink.trim,text:f.github.text)}
            if f.x.visible && !f.x.text.isEmpty {put("x",[u(0.392),y(-0.111),0.096,0.0128],ink.trim,text:f.x.text)}
            put("lettering",[u(0.088),y(-0.149),0.094,0.0086,0],0xf5f8f7,text:"SR22T G7")
            for h in [0.234,0.407] {
                put("fillRoundRect",[u(h)-0.007,y(0.167),0.014,0.003,0.0014],0xbbc0c3)
                put("fillRect",[u(h)-0.006,y(0.167)+0.002,0.012,0.0011],0x384050)
            }
        }
        put("restore");return tape
    }
}

public extension CirrusPaint {
    struct Wing:Encodable,Sendable {
        public let width,height:Int
        public let flipY:Bool
        public let commands:[AirlinerWingPaint.Command]
    }
    static func wing(_ service:SponsorPaint.Service,finish f:AircraftFinish)->Wing? {
        guard f.paintAirframe == .light else {return nil}
        let trim:UInt32
        switch AircraftFinish.Scheme(rawValue:f.livery) {
        case .cobalt:trim=0xff5621
        case .glacier:trim=0x1bc5c0
        case .meridian:trim=0xf24439
        default:return nil
        }
        var ops=[AirlinerWingPaint.Command("clear",0,[0,0,1536,256])]
        let mark=service == .github ? f.github:f.x
        if mark.visible && !mark.text.isEmpty {
            ops.append(.init(service.rawValue,trim,[768,128,1460,225],text:mark.text))
        }
        return Wing(width:1536,height:256,flipY:true,commands:ops)
    }
}
