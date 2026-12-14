// Native draw recipe from Felix Yang's MIT src/aircraft/models/a350/paint.ts paintWing.
import Foundation

public enum AirlinerWingPaint {
    public static let width=2048,height=1024
    public struct Command:Encodable,Sendable {
        public let kind:String,ink:UInt32,args:[Double]
        fileprivate init(_ kind:String,_ ink:UInt32,_ args:[Double]) {self.kind=kind;self.ink=ink;self.args=args}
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
