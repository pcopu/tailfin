// Original carrier geometry ported from Felix Yang's MIT Tailfin deck-panels.ts.
import Foundation

public enum AirbusCarrier {
    public static let width=3072,height=808
    public static let gradient:[Double]=[0,0.41,1]
    public static let gradientInks:[UInt32]=[0x171c24,0x88919a,0x495059]
    public struct Mark:Codable,Sendable {
        public let x,y,w,h,r,blur:Double
        public let ink:UInt32
        public let text:String?
    }

    public static func plan()->[Mark] {
        var result=[Mark]()
        func plate(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ r:Double,_ ink:UInt32,_ blur:Double=0) {
            result.append(.init(x:x-w/2,y:-y-h/2,w:w,h:h,r:r,blur:blur,ink:ink,text:nil))
        }
        func text(_ x:Double,_ y:Double,_ value:String,_ size:Double=11) {
            result.append(.init(x:x,y:-y,w:size,h:0,r:0,blur:0,ink:0xfcf8ec,text:value))
        }
        func tool(_ x:Double,_ y:Double,_ r:Double) {
            for i in 0...12 {
                let a=Double(i-6)*0.312,m=i%3==0
                plate(x+r*sin(a),y+r*cos(a),m ? 2.5:1.8,m ? 5:2.2,1,0xe4eae5)
            }
            plate(x,y,r*1.5,r*1.5,21,0x0e1015,9)
        }
        func screw(_ x:Double,_ y:Double) {
            plate(x,y,8,8,4,0x1e2027,2);plate(x,y,6,6,3,0x91949a)
            plate(x,y,1.4,4,0.6,0x262733);plate(x,y,4,1,0.6,0x262733)
        }
        for x:Double in [-1011,-510,0,510,1011] {
            plate(x,728,466,357,18,0x363d47,26);plate(x,728,457,346,16,0x0f1720,12)
            for dx:Double in [-1,1] {for dy:Double in [-1,1] {screw(x+dx*226,728+dy*167)}}
        }
        for sign:Double in [-1,1] {
            for x:Double in [763,1263] {
                for i in 0...2 {
                    let k=Double(i)
                    tool(sign*x,x==763 ? 829-k*113:849-k*137,x==763 ? 25:21)
                }
            }
            for (i,t) in ["BRT","WX","TERR"].enumerated() {text(sign*763,865-113*Double(i),t,10)}
            for (i,t) in ["BRT","GAIN","ND"].enumerated() {text(sign*1263,878-137*Double(i),t,9)}
            for y:Double in [631,820] {tool(sign*265,y,24)}
            for x:Double in [250,286,728,799,887,1156] {screw(sign*x,504)}
            for (i,t) in ["DMC","NAV","ADR","ATT","GPWS","OXY"].enumerated() {
                let x=sign*(331+76*Double(i))
                plate(x,531,69,38,5,0x242b34,9);text(x,502,t)
            }
            plate(sign*510,412,444,124,14,0x252933,18)
            plate(sign*510,416,440,118,14,0x5a626c)
            plate(sign*510,447,393,12,6,0x1f2730,4)
            plate(sign*510,429,337,11,5,0x353c47)
            text(sign*510,386,"PULL    •    TABLE")
            plate(sign*980,483,365,123,6,0x3f4953,12)
            text(sign*980,528,"DISPLAY SYSTEM     /     REVERSION")
            for (i,t) in ["PFD","ND","ECAM","OIS"].enumerated() {
                let x=sign*(866+Double(i)*74)
                plate(x,486,55,34,5,0x202831,4);text(x,486,t)
                plate(x,458,13,4,1,i==0 ? 0x76dfa1:0x303841)
            }
            plate(sign*756,410,18,202,3,0x292c33)
            for i in 0..<6 {screw(sign*756,326+Double(i)*33)}
        }
        plate(0,525,288,34,3,0x1a2230,5)
        text(0,524,"A350-1000    /    N350FX",16)
        return result
    }
}
