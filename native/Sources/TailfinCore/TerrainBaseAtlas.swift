// Shape and placement of Felix Yang's MIT Tailfin far imagery canvas.
import Foundation

public enum TerrainBaseAtlas {
    public enum Issue:Error {case layout}
    public static let side=2048, levels=12, regionalLevel=8, byteCount=2048*2048*4
    public static let span=220_000.0

    public static func read(_ file:URL)throws->Data {
        let image=try HangarFinishes.read(file.standardizedFileURL,cap:byteCount)
        guard image.count==byteCount else {throw Issue.layout}
        return image
    }
    public static func matches(span:Double,moving:Bool)->Bool {
        !moving && span.isFinite && abs(span-self.span)<0.01
    }
    public static func baseWeight(uv:SIMD2<Double>)->Double {
        let x=abs(uv.x-0.5)*2,y=abs(uv.y-0.5)*2
        let box=max(x,y),r=hypot(x,y),edge=box+(r-box)*0.65
        let t=min(1,max(0,(edge-0.76)/0.20))
        return 1-t*t*(3-2*t)
    }
}

/// The original mid and detail canvases share 4096 square pixels. Admission is
/// paired and fixed: different generations must not masquerade as local tiers.
public enum TerrainFineAtlas {
    public static let side=4096,levels=13,bytes=4096*4096*4
    public static func matches(mid:Double,detail:Double,moving:Bool)->Bool {
        guard !moving,mid.isFinite,detail.isFinite,abs(mid-64_000)<0.01 else {return false}
        return [9200.0,14000,28000].contains {abs(detail-$0)<0.01}
    }
    public static func read(mid:URL,detail:URL)throws->(mid:Data,detail:Data) {
        let m=mid.standardizedFileURL,d=detail.standardizedFileURL
        guard m.path != d.path else {throw TerrainBaseAtlas.Issue.layout}
        let first=try HangarFinishes.read(m,cap:bytes),second=try HangarFinishes.read(d,cap:bytes)
        guard first.count==bytes,second.count==bytes else {throw TerrainBaseAtlas.Issue.layout}
        return (first,second)
    }
}
