import Foundation

public struct ShowcaseExportPolicy {
    public enum Raster:String,Sendable {case nativeDefault="native-default",originalUltra="original-ultra"}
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
    public let raster:Raster
    public var quality:FlightQuality {raster == .originalUltra ? .ultra:.balanced}
    public private(set) var next=0
    private var pending=false
    public init(fps:Int,frames:Int,width:Int,height:Int,raster:Raster = .nativeDefault)throws {
        guard (15...120).contains(fps),(1...7200).contains(frames),
              width>=16,height>=16,width%2==0,height%2==0 else {throw Issue.invalid}
        switch raster {
        case .nativeDefault:
            guard width<=1920,height<=1080 else {throw Issue.invalid}
        case .originalUltra:
            // Match the original 4K pixel budget, within the native HDR
            // texture-axis and the existing bounded encoder limits.
            let size=FlightQuality.ultra.sceneSize(drawableWidth:width,drawableHeight:height)
            guard size==SIMD2(width,height) else {throw Issue.invalid}
        }
        (self.fps,self.frames,self.width,self.height)=(fps,frames,width,height)
        self.raster=raster
        stride=(width*4+255)&(~255)
    }
    public func admitsHDR(scene:SIMD2<Int>,depth:SIMD2<Int>,drawable:SIMD2<Int>)->Bool {
        let expected=SIMD2(width,height)
        return raster != .originalUltra || (scene==expected && depth==expected && drawable==expected)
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
