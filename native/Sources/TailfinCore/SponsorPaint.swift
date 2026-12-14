// Sponsor geometry/spacing from Felix Yang's MIT aircraft/markings.ts.
// The upstream logo path bytes are not shipped. Only local exact matches are admitted.
import Foundation

public enum SponsorPaint {
    public enum Service:String,Sendable,CaseIterable {case github,x}
    public enum Surface:String,Sendable {
        case airliner,cirrus,wing
        var diameter:Double {switch self {case .airliner:0.91;case .cirrus:0.74;case .wing:0.86}}
    }
    public struct Layout:Encodable,Sendable {
        public let label:String,showWord:Bool
        public let diameter,span,group:Double
    }
    public static func layout(_ service:Service,_ surface:Surface,text:String,advance:Double)->Layout? {
        guard !text.isEmpty,text.utf8.count<=64,advance.isFinite,advance>0,advance<10_000 else {return nil}
        let label=service == .x ? "@"+text:text
        let word=service == .github && label.utf16.count<=9,d=surface.diameter
        let span=min(word ? 2.41:5.7-d,(advance/100)*1.09)
        return Layout(label:label,showWord:word,diameter:d,span:span,group:d+0.21+span+(word ? 2.37:0))
    }
    public static func artwork(_ raw:Data,service:Service)->[SponsorPath.Segment]? {
        let expected=service == .github
          ? "c990dd0a507db328bf1ae7f4dfcfe468e26acf44d62ad4c305002b7f642e4188"
          : "332f6893df73ff65da41f06a32552d40533c671405f2b12fd656dae14280d445"
        guard raw.count<=1024,let s=String(data:raw,encoding:.utf8) else {return nil}
        let text=s.trimmingCharacters(in:.whitespacesAndNewlines)
        guard LocalDigest.sha256(Data(text.utf8))==expected else {return nil}
        return SponsorPath.read(text)
    }
}

public enum SponsorPath {
    public struct Segment:Encodable,Sendable {public let op:String,values:[Double]}
    /// Bounded subset for the exact pinned, hash-verified sponsor outlines.
    static func read(_ s:String)->[Segment]? {
        let regex=#"[MHLVCZAac]|[-+]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)"#
        var tokens=[String](),p=s.startIndex
        while p<s.endIndex {
            if s[p].isWhitespace || s[p]=="," {p=s.index(after:p);continue}
            guard let hit=s.range(of:regex,options:[.regularExpression,.anchored],range:p..<s.endIndex) else {return nil}
            tokens.append(String(s[hit]));p=hit.upperBound
        }
        var out=[Segment](),i=0,mode="",x=0.0,y=0.0,start=SIMD2<Double>.zero
        let widths=["M":2,"L":2,"H":1,"V":1,"C":6,"c":6,"A":7,"a":7]
        func emit(_ op:String,_ values:[Double]) {out.append(.init(op:op,values:values))}
        while i<tokens.count {
            if tokens[i]=="Z" {emit("Z",[]);x=start.x;y=start.y;mode="";i+=1;continue}
            if widths[tokens[i]] != nil {mode=tokens[i];i+=1}
            guard let n=widths[mode],i+n<=tokens.count else {return nil}
            var v=tokens[i..<(i+n)].compactMap(Double.init);i+=n
            guard v.count==n,v.allSatisfy({$0.isFinite && abs($0)<=256}) else {return nil}
            switch mode {
            case "M":
                x=v[0];y=v[1];start=SIMD2(x,y);emit("M",v);mode="L"
            case "L": x=v[0];y=v[1];emit("L",v)
            case "H": x=v[0];emit("L",[x,y])
            case "V": y=v[0];emit("L",[x,y])
            case "C","c":
                if mode=="c" {for j in stride(from:0,to:6,by:2) {v[j]+=x;v[j+1]+=y}}
                x=v[4];y=v[5];emit("C",v)
            case "A","a":
                if mode=="a" {v[5]+=x;v[6]+=y}
                guard v[0]==v[1],v[0]>0,v[2]==0,(v[3]==0 || v[3]==1),(v[4]==0 || v[4]==1) else {return nil}
                let end=SIMD2(v[5],v[6]),begin=SIMD2(x,y),delta=(begin-end)/2
                let length=hypot(delta.x,delta.y)
                guard length>0 else {return nil}
                let r=max(length,v[0]),sign=v[3]==v[4] ? -1.0:1.0
                let center=(begin+end)/2+SIMD2(delta.y,-delta.x)*(sign*sqrt(max(0,r*r-length*length))/length)
                let a=atan2(y-center.y,x-center.x),b=atan2(end.y-center.y,end.x-center.x)
                var sweep=b-a
                if v[4]==0 && sweep>0 {sweep-=2 * .pi}
                if v[4]==1 && sweep<0 {sweep+=2 * .pi}
                emit("A",[center.x,center.y,r,a,sweep,end.x,end.y])
                x=end.x;y=end.y
            default:return nil
            }
        }
        return out.first?.op=="M" && out.last?.op=="Z" && out.count<=256 ? out:nil
    }
}
