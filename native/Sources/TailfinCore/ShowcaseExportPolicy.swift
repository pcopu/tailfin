import Foundation

public struct ShowcaseExportPolicy {
    public enum Issue:LocalizedError {
        case invalid,sequence,incomplete
        public var errorDescription:String? {
            switch self {
            case .invalid: "Invalid showcase format or destination."
            case .sequence: "Missing, duplicated or mismatched showcase frame."
            case .incomplete: "Showcase ended before all frames were written and verified."
            }
        }
    }
    public let fps,frames,width,height,stride:Int
    public private(set) var next=0
    private var pending=false
    public init(fps:Int,frames:Int,width:Int,height:Int)throws {
        guard (15...120).contains(fps),(1...7200).contains(frames),
              (16...1920).contains(width),(16...1080).contains(height),
              width%2==0,height%2==0 else {throw Issue.invalid}
        (self.fps,self.frames,self.width,self.height)=(fps,frames,width,height)
        stride=(width*4+255)&(~255)
    }
    public var byteCount:Int {stride*height}
    public mutating func reserve(frame:Int,width:Int,height:Int)throws {
        guard !pending,frame==next,next<frames,width==self.width,height==self.height else {throw Issue.sequence}
        pending=true
    }
    public mutating func append(frame:Int,bytes:Int)throws {
        guard pending,frame==next,bytes==byteCount else {throw Issue.sequence}
        pending=false;next+=1
    }
    public func finish(verifiedFrames:Int)throws {
        guard !pending,next==frames,verifiedFrames==frames else {throw Issue.incomplete}
    }
}
