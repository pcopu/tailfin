// Vector constants from Felix Yang's MIT Tailfin brand, markings and felix-signature.
enum OriginalPaintMarks {
    private static let fy_wing="M2 8H54L60 21H12ZM16 26H53L46 37H34L28 57L12 68L24 37H20Z"
    private static let fy_fork="M59 8H73L78 23L95 6H115L83 37L78 53L59 65L69 36Z"
    private static let fy_tip="M34 62L58 46L55 56L30 72Z"
    private static let tailfin_symbol="M7 42 23 38 41 10H52L43 35 53 33 56 36 18 45Z"
    private static let tailfin_trail="M13 52 46 42 40 48 14 54Z"
    private static let creatorGlyphs:[String:String]=["F":"M0 0H8V2H2.45V4.2H7.05V6.2H2.45V10H0Z","E":"M0 0H8V2H2.45V4.01H7.07V5.94H2.45V8H8V10H0Z","L":"M0 0H2.45V8H7.9V10H0Z","I":"M2.72 0H5.28V10H2.72Z","X":"M0 0H2.78L4.38 3.18L6.37 0H9.13L5.79 4.91L8.78 10H6.02L4.37 6.74L2.41 10H-.32L2.96 4.97Z","Y":"M-.37 0H2.24L4.3 3.91L6.45 0H9.05L5.47 6.07V10H3.06V6.07Z","A":"M-.41 10L2.91 0H6.17L9.39 10H6.84L6.3 8H2.7L2.13 10ZM3.28 6H5.69L4.54 1.98Z","N":"M0 0H2.85L6.45 6.08V0H8.7V10H5.93L2.33 3.84V10H0Z","G":"M8.56 2.07H2.99L2.43 2.65V7.42L2.99 7.94H6.39V6.02H4.53V4.18H8.72V10H1.54L0 8.42V1.66L1.65 0H8.56Z"]
    private static let titleFront="M0 0H10V2.2H6.3V10H3.7V2.2H0Z M12 10L15.95 0H19.5L23.4 10H20.6L19.88 8H15.4L14.7 10Z M16.15 5.95H19.14L17.64 1.94Z M27 0H29.65V10H27Z M35 0H37.6V7.8H43.45V10H35Z M49 0H58V2.15H51.6V4.25H57.35V6.3H51.6V10H49Z M62.5 0H65.15V10H62.5Z M70.5 0H73.6L79 6.3V0H81.6V10H78.8L73.1 3.32V10H70.5Z",titleTip="M85.2 7.5L88.1 4.8V8.7L85.2 10.6Z",creatorTip="M47.1 6.43L54.61 2.24L51.61 6.28L46.34 8.28Z"
    static func vector(creator:Bool,title:Bool,x:Double,y:Double,w:Double,h:Double,ink:UInt32,accent:UInt32,race:Bool=false)->[AirlinerWingPaint.Command] {
        var tape=[AirlinerWingPaint.Command]()
        func emit(_ op:String,_ args:[Double]=[],_ ink:UInt32=0,text:String?=nil) {
            tape.append(.init(op,ink,args,text:text))
        }
        func svg(_ path:String,_ ink:UInt32) {emit("glyph",[],ink,text:path)}
        emit("save");emit("translate",[x,y])
        switch (creator,title) {
        case (false,false):
            emit("scale",[w/64,h/46]);emit("translate",[-31,-32])
            svg(tailfin_symbol,ink);svg(tailfin_trail,accent)
        case (true,false):
            emit("scale",[w/116,h/72]);emit("translate",[-58,-36])
            svg(fy_wing,ink);svg(fy_fork,accent);svg(fy_tip,accent)
        case (false,true):
            emit("scale",[w/88,h/10]);emit("transform",[1,0,race ? -0.24:-0.14,1,-43.5,-5])
            svg(titleFront,ink);svg(titleTip,accent)
        case (true,true):
            emit("scale",[w/99,h/10]);emit("transform",[1,0,race ? -0.245:-0.09,1,-49,-5])
            for (ch,dx) in [("F",0.0),("E",10.4),("L",20.85),("I",28.3),("X",36.68),("Y",55.45),("A",66.29),("N",77.98),("G",89.54)] {
                guard let path=creatorGlyphs[ch] else {continue}
                emit("save");emit("translate",[dx,0]);svg(path,ink);emit("restore")
            }
            svg(creatorTip,accent)
        }
        emit("restore");return tape
    }
}

public enum PaintGlyph {
    public static func polygons(_ raw:String)->[[SIMD2<Double>]]? {
        guard raw.utf8.count<=1600 else {return nil}
        let re=#"[MLHVZ]|[-+]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)"#
        var tokens=[String](),cursor=raw.startIndex
        while cursor<raw.endIndex {
            if raw[cursor].isWhitespace || raw[cursor]=="," {cursor=raw.index(after:cursor);continue}
            guard let match=raw.range(of:re,options:[.regularExpression,.anchored],range:cursor..<raw.endIndex)
            else {return nil}
            tokens.append(String(raw[match]));cursor=match.upperBound
        }
        var contours=[[SIMD2<Double>]](),path=[SIMD2<Double>]()
        var i=0,mode="",x=0.0,y=0.0
        while i<tokens.count {
            if ["M","L","H","V","Z"].contains(tokens[i]) {
                mode=tokens[i];i+=1
                if mode=="Z" {
                    guard path.count>=3 else {return nil}
                    contours.append(path);path=[];mode=""
                }
                continue
            }
            guard let n=Double(tokens[i]),n.isFinite else {return nil}
            i+=1
            switch mode {
            case "M","L":
                guard i<tokens.count,let v=Double(tokens[i]),v.isFinite,mode != "M" || path.isEmpty else {return nil}
                x=n;y=v;i+=1;mode="L"
            case "H":x=n
            case "V":y=n
            default:return nil
            }
            path.append(SIMD2(x,y))
        }
        return path.isEmpty && !contours.isEmpty ? contours:nil
    }
}
