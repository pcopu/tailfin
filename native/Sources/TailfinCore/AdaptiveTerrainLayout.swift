// Original MIT Tailfin world/streaming/tile-layout.ts and atlas-streamer.ts.
import Foundation

public struct AdaptiveTerrainLayout:Sendable,Equatable,Codable {
    public let far,mid,midColor,detail,detailColor:Int
    public let farDem,farColors,midDem,midColors,detailDem,detailColors:[Int]

    public init?(latitude:Double,profile:SurfaceDetail.Profile) {
        self.init(latitude:latitude,window:Double(profile.window),zoom:profile.zoom,latitudeLimit:85)
    }
    public init?(latitude:Double,capture:CaptureTerrainPlan.Profile) {
        self.init(latitude:latitude,window:capture.window,zoom:capture.zoom,latitudeLimit:85.05)
    }
    private init?(latitude:Double,window:Double,zoom:Int,latitudeLimit:Double) {
        guard latitude.isFinite,abs(latitude)<=latitudeLimit else {return nil}
        let normalized=1/(40_075_016.685_578_49*cos(latitude*(.pi/180)))
        func fit(_ span:Double,_ tiles:Double,_ cap:Int)->Int {
            min(cap,Int(floor(log2(tiles/(span*normalized)))))
        }
        far=fit(220_000,12,10);mid=fit(64_000,10.5,12);midColor=min(mid+1,13)
        detail=fit(window,11,13);detailColor=min(latitude < -60 ? 13:22,fit(window,22,zoom))
        farDem=[far,far-1];farColors=[far-1,far]
        midDem=[mid]+farDem;midColors=farColors+[mid,midColor]
        detailDem=[detail]+midDem
        detailColors=detailColor > midColor ? midColors+Array((midColor+1)...detailColor):midColors
    }

    public func span(_ ring:Int,profile:SurfaceDetail.Profile)->Double {
        [220_000,64_000,Double(profile.window)][ring]
    }

    /// Local packs admit a complete pair rather than mixing partial parent
    /// and child images. Lower one layer at a time, retaining actual zooms.
    public func levels(_ ring:Int)->[SurfaceStream.Level] {
        let dem=[farDem,midDem,detailDem][ring].sorted(by:>)
        let colors=[farColors,midColors,detailColors][ring].sorted(by:>)
        var result=[SurfaceStream.Level]()
        func append(_ level:SurfaceStream.Level) { if !result.contains(level) {result.append(level)} }
        if let d=dem.first,let c=colors.first {
            append(.init(dem:d,color:c))
            // Order by cumulative precision lost; try a complete closest pair first.
            for band in 1..<(dem.count+colors.count) {
                for i in dem.indices where colors.indices.contains(band-i) {
                    append(.init(dem:dem[i],color:colors[band-i]))
                }
            }
        }
        return result
    }

    public static func stagingOrder(ready:[Bool],touched:[Bool],elapsedMS:[Double],pendingDetail:Int)->[Int] {
        guard ready.count==3,touched.count==3,elapsedMS.count==3 else {return []}
        var result=[Int]()
        func include(_ ring:Int,_ interval:Double) {
            if touched[ring] && !result.contains(ring) && (!ready[ring] || elapsedMS[ring]>=interval ||
                    (pendingDetail==0 && elapsedMS[ring]>=320)) {result.append(ring)}
        }
        if !ready[0] {include(0,180)}
        if !ready[1] {include(1,180)}
        include(2,760);include(1,1120);include(0,1850)
        return result
    }
}
