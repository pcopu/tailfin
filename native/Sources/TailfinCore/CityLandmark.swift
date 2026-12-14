import Foundation

public enum CityLandmark:String,CaseIterable,Sendable {
    case eiffel,needle,taipei,ifc,finance,jinMao,petronas,willis,empire,flyer,taj,marina,burj,oneWorld,shanghai,pearl,opera,cnTower,skytree,khufu,khafre,menkaure,giA,giB,giC,giiiA,giiiB,giiiC

    private var parameters:(Double,Double,Double,Double,Double,Double) {
        switch self {
        case .eiffel: return (48.85826,2.2945,83,0,0,0)
        case .taipei: return (25.033668,121.56481,41,0,0,0)
        case .ifc: return (22.285299,114.159276,41,0,0,0)
        case .finance: return (31.236578,121.503041,46,0,0,0)
        case .jinMao: return (31.237252,121.501397,43,0,0,0)
        case .petronas: return (3.157919,101.711791,67,0,0,0)
        case .willis: return (41.878886,-87.635898,54,0,0,0)
        case .empire: return (40.748421,-73.985671,49,0,0,0)
        case .flyer: return (1.289409,103.863126,78,0,0,0)
        case .taj: return (27.175035,78.042079,72,0,0,0)
        case .marina: return (1.283724,103.86054,81,0,0,0)
        case .burj: return (25.19719,55.27437,74,0,0,0)
        case .oneWorld: return (40.713,-74.01319,44,0,0,0)
        case .shanghai: return (31.23562,121.50127,58,0,0,0)
        case .pearl: return (31.241893,121.49526,58,0,0,0)
        case .opera: return (-33.857119,151.215158,65,0,0,0)
        case .needle: return (47.620504,-122.349308,33,0,0,0)
        case .cnTower: return (43.642589,-79.387086,35,0,0,0)
        case .skytree: return (35.710045,139.810719,39,0,0,0)
        case .khufu: return (29.97917,31.13421,114,230,139,0)
        case .khafre: return (29.97599,31.13073,107,215,136,24)
        case .menkaure: return (29.9725,31.12825,53,105,62,0)
        case .giA: return (29.97887,31.13621,36,47,30,0)
        case .giB: return (29.97834,31.13621,35,49,30,0)
        case .giC: return (29.97786,31.13621,34,46,28,0)
        case .giiiA: return (29.97163,31.12829,32,41,22,0)
        case .giiiB: return (29.97163,31.12782,32,33,18,0)
        case .giiiC: return (29.97163,31.1274,32,32,16,0)
        }
    }
    public var coordinates:SIMD2<Double> {SIMD2(parameters.0,parameters.1)}
    public var exclusionRadius:Double {parameters.2}
    private var boundsPadding:Double {self == .marina || self == .taj ? 235:Self.recipeIDs.contains(self) ? 128:self == .eiffel || self == .petronas || self == .willis || self == .empire || self == .flyer ? 128:self == .finance || self == .jinMao || self == .taipei || self == .ifc || self == .needle || self == .cnTower || self == .skytree ? 66:parameters.3*0.56+8}
    private static let recipeIDs:Set<Self>=[.willis,.empire,.flyer,.taj,.marina,.burj,.oneWorld,.shanghai,.pearl,.opera]
    private typealias Point=SIMD3<Double>

    public func localMesh()->[VectorBuildingMesh.Vertex] {
        if Self.recipeIDs.contains(self) {return AuthoredLandmarkRecipe.mesh(rawValue)}
        if self == .petronas {return PetronasMesh.make()}
        if self == .finance || self == .jinMao {return ShanghaiPair.make(self)}
        if self == .taipei || self == .ifc {return AsianSkyline.make(self)}
        if self == .needle {return SpaceNeedleMesh.make()}
        if self == .cnTower || self == .skytree {return ObservationTowers.make(self)}
        if self != .eiffel {
            let (_,_,_,width,height,cap)=parameters
            var a=BridgeArchitecture(angle:0,datum:0,base:SIMD2(width*0.56,0))
            func rim(_ y:Double,_ w:Double)->[Point] {
                a.ring(0,0,y,w*sqrt(0.5),4,Double.pi*0.25)
            }
            for i in 0..<40 {
                let t=Double(i)/40, y=height*t, next=(height*Double(i+1))/40
                let color=cap>0 && y>height-cap ? 0xe3d3ac:i%4==0 ? 0xb59d7e:0xbda284
                let span=width*(1-t*0.965)
                let lower=rim(i==0 ? -6:y,span),upper=rim(next,span-width/40)
                a.between(lower,upper,color,level:0,caps:i==39)
            }
            return a.vertices
        }
        var a=BridgeArchitecture(angle:0.68,datum:0,base:SIMD2(56,-48))
        Self.tower(&a)
        return a.vertices
    }

    /// Keep model-relative heights private until the actual DEM can supply the
    /// architecture's specific ground sample, not just the landmark coordinate.
    public func stage(anchor:GeoAnchor,mesh:GroundMesh)->(SIMD2<Double>,[VectorBuildingMesh.Vertex])? {
        guard let point=anchor.world(latitude:coordinates.x,longitude:coordinates.y),
              mesh.height(at:point-SIMD2(repeating:boundsPadding)) != nil,
              mesh.height(at:point+SIMD2(repeating:boundsPadding)) != nil else {return nil}
        var vertices=localMesh()
        guard !vertices.isEmpty else {return nil}
        for i in vertices.indices {
            let v=vertices[i],site=point+SIMD2(Double(v.site.x),Double(v.site.y))
            guard let elevation=mesh.height(at:site) else {return nil}
            let ground=v.material.y == -1 || v.material.y == -3 ? 0:max(0,elevation)
            vertices[i].position += SIMD4(Float(point.x),Float(ground),Float(point.y),0)
        }
        return (point,vertices)
    }

    private static func tower(_ a:inout BridgeArchitecture) {
        let metal=0x634d39,lit=0xe29a42
        let sections:[(Double,Double,Double)]=[
            (0,50,24),(25,43,22),(57,32,18),(84,25,15),(115,18,11),(154,12,8),(200,8.6,6),(245,6.5,5),(276,5.1,4)
        ]
        for x in [-1.0,1.0] {for z in [-1.0,1.0] {
            for i in 1..<sections.count {
                let (y0,w0,r0)=sections[i-1],(y1,w1,r1)=sections[i]
                for h in [-0.5,0.5] {for b in [-0.5,0.5] {
                    let foot=Point(x*(w0+r0*h),y0-1,z*(w0+r0*b))
                    let crown=Point(x*(w1+r1*h),y1,z*(w1+r1*b))
                    a.beam(foot,crown,y0<116 ? 2.6:1.55,metal)
                    if b>0 {a.beam(foot,Point(x*(w1-r1*h),y1,z*(w1+r1*b)),1.32,metal)}
                    if h>0 {a.beam(foot,Point(x*(w1+r1*h),y1,z*(w1-r1*b)),1.32,lit,1.32,level:-2)}
                }}
            }
        }}
        for (y,w) in [(57.0,73.0),(115,41),(276,19)] {
            let edge=w*0.365
            for side in [-1.0,1.0] {
                a.box(edge*side,0,y-2.8,y+2.8,w*0.27,w,metal)
                a.box(0,edge*side,y-2.8,y+2.8,w*0.46,w*0.27,metal)
                a.box(w*0.5*side,0,y+2,y+3,1.2,w,lit,level:-2)
                a.box(0,w*0.5*side,y+2,y+3,w,1.2,lit,level:-2)
            }
        }
        for s in [-1.0,1.0] {
            for i in -7..<7 {
                func arch(_ i:Int)->Double {52-pow(Double(i)/7,2)*27}
                a.beam(Point(Double(5*i),arch(i),40*s),Point(Double(5*i+5),arch(i+1),40*s),2.8,metal)
                a.beam(Point(40*s,arch(i),Double(5*i)),Point(40*s,arch(i+1),Double(5*i+5)),2.8,metal)
            }
            for j in 0..<8 {
                let h=Double(122+19*j),r=17-1.45*Double(j)
                a.beam(Point(s*r,h,-r),Point(s*(r-1),h+19,r-1),1.35,metal)
                a.beam(Point(-r,h,s*r),Point(r-1,h+19,s*(r-1)),1.35,metal)
                a.beam(Point(s*r,h,r),Point(s*(r-1),h+19,1-r),1.3,metal)
                a.beam(Point(r,h,s*r),Point(1-r,h+19,s*(r-1)),1.3,metal)
            }
        }
        let profile:[(Double,Double,Int,Double?)]=[(278,9,0,nil),(289,8,metal,nil),(298,5,lit,-2),
            (301,4,metal,nil),(325,1,0xe8e0cb,nil),(330,0.65,0xff5238,-2)]
        for i in 1..<profile.count {
            let (h0,r0,_,_)=profile[i-1],(h,r,p,l)=profile[i]
            let bottom=a.ring(0,0,h0,r0,12),top=a.ring(0,0,h,r,12)
            a.between(bottom,top,p,level:l,caps:i==profile.count-1)
        }
    }
}
