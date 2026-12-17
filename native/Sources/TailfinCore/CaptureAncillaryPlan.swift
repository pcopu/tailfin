// Indexed local capture requirements from MIT Tailfin surface-tiles, city-tiles,
// terrain-world and night-lights, without any provider endpoint.
import Foundation

public struct CaptureAncillaryPlan:Sendable {
    public struct Slot:Sendable,Encodable,Equatable {
        public let key:String,layer:Int
    }
    public struct City:Sendable,Encodable,Equatable {
        public let key:String
        public let origin:SIMD2<Double>
        public let meters:Double
    }
    public let surface:[Slot]
    public let surfaceOrigin,surfaceCenter:SIMD2<Double>,tileScale:Double
    public let cities:[City],night:[Slot]
    public let nightWindow:NightLightMosaic?
    public init(anchor:GeoAnchor,focus:SIMD2<Double>,cityFocus:SIMD2<Double>,altitude:Double,sunY:Double,
                land:Bool=true,reservesNight:Bool=false,transportation:[String:Int])throws {
        guard [focus.x,focus.y,cityFocus.x,cityFocus.y,altitude,sunY].allSatisfy({$0.isFinite}),
              let geo=anchor.coordinates(at:anchor.center),abs(geo.x)<=85.05
        else {throw ShowcasePlan.Issue.detail}
        let norm=1/(40_075_016.685_578_49*cos(geo.x*(.pi/180)))
        let zoom=min(12,Int(floor(log2(1/(5500*norm)))))
        guard let origin=anchor.tileFraction(world:.zero,zoom:zoom) else {throw ShowcasePlan.Issue.detail}
        let n=1<<zoom,scale=norm*Double(n),f=origin+focus*scale
        guard abs(f.x)<1e8,abs(f.y)<1e8 else {throw ShowcasePlan.Issue.detail}
        let cx=Int(floor(f.x)),cy=Int(floor(f.y))
        func wrap(_ x:Int,_ mod:Int)->Int {(x%mod+mod)%mod}
        var slots=[Slot](),byLayer=[Int:String]()
        for dy in [0,-1,1] where (0..<n).contains(cy+dy) {
            for dx in [0,-1,1] {
                let x=cx+dx,y=cy+dy,layer=wrap(x,3)+(y%3)*3
                let key="\(zoom)/\(wrap(x,n))/\(y)"
                slots.append(Slot(key:key,layer:layer));byLayer[layer]=key
            }
        }
        guard !slots.isEmpty else {throw ShowcasePlan.Issue.detail}
        surface=slots;surfaceOrigin=origin;surfaceCenter=SIMD2(Double(cx),Double(cy));tileScale=scale
        var city=[City]()
        if land,altitude<=9500,abs(geo.x)<=74,let c=anchor.tileFraction(world:.zero,zoom:14) {
            let count=1<<14,meters=1/(norm*Double(count)),point=c+cityFocus/meters
            guard abs(point.x)<1e8,abs(point.y)<1e8 else {throw ShowcasePlan.Issue.detail}
            var candidates=[(City,Double,Int)]()
            for dy in -2...2 {
                let ty=Int(floor(point.y))+dy
                guard (0..<count).contains(ty) else {continue}
                for dx in -2...2 {
                    let tx=Int(floor(point.x))+dx
                    let offset=SIMD2(Double(tx)+0.5,Double(ty)+0.5)-point
                    guard offset.x*offset.x+offset.y*offset.y<=4.95 else {continue}
                    let o=(SIMD2(Double(tx),Double(ty))-c)*meters
                    let delta=o+SIMD2(repeating:meters*0.5)-cityFocus
                    candidates.append((City(key:"14/\(wrap(tx,count))/\(ty)",origin:o,meters:meters),
                                       delta.x*delta.x+delta.y*delta.y,candidates.count))
                }
            }
            for (tile,_,_) in candidates.sorted(by:{$0.1==$1.1 ? $0.2<$1.2 : $0.1<$1.1}).prefix(13) {
                let p=origin+(tile.origin+SIMD2(repeating:meters*0.5))*scale
                let a=Int(floor(p.x)),b=Int(floor(p.y))
                guard abs(a-cx)<=1,abs(b-cy)<=1,
                      let key=byLayer[wrap(a,3)+(b%3)*3],transportation[key,default:0]>68 else {continue}
                city.append(tile)
            }
        }
        cities=city
        if sunY<0.064 || reservesNight,let window=NightLightMosaic(latitude:geo.x,longitude:geo.y,capture:true) {
            let n=1<<window.zoom
            var map=[Slot]()
            for row in [1,0,2] where (0..<n).contains(window.top+row) {
                for col in [1,0,2] {
                    map.append(.init(key:"\(window.zoom)/\(wrap(window.left+col,n))/\(window.top+row)",layer:row*3+col))
                }
            }
            nightWindow=window;night=map
        } else {nightWindow=nil;night=[]}
    }
}
