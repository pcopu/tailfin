// Original MIT Tailfin near-to-far synthetic vision heightfield slices.
import Foundation

public struct CirrusTerrainVision:Sendable {
    public static let width=224,height=200
    static let depthSlices=80,horizon=78
    static let scale=6.0,focal=9.2/(Double.pi/180)/6.0
    public struct Image:Sendable {
        let pixels:[UInt8]
        public func rgba()->[UInt8] {pixels}
        public func sample(displayX:Double,displayY:Double)->SIMD4<UInt8>? {
            let x=floor(displayX/CirrusTerrainVision.scale+112),y=floor(displayY/CirrusTerrainVision.scale+78)
            guard (0..<224).contains(x),(0..<200).contains(y) else {return nil}
            let i=(Int(y)*224+Int(x))*4
            guard pixels[i+3]>0 else {return nil}
            return SIMD4(pixels[i],pixels[i+1],pixels[i+2],pixels[i+3])
        }
    }
    private var stamp = -1.0
    private var revision:String?,image:Image?
    public init() {}
    public mutating func update(position:SIMD2<Double>,altitude:Double,aglFeet:Double,heading:Double,
                                elapsed:Double,revision:String?,elevation:(SIMD2<Double>)->Double?)->Image? {
        guard revision != nil, [position.x,position.y,altitude,aglFeet,heading,elapsed].allSatisfy({$0.isFinite && abs($0)<1e8}) else {
            image=nil;self.revision=nil;stamp = -1;return nil
        }
        if revision==self.revision,elapsed>=stamp,elapsed-stamp<0.18 {return image}
        self.revision=revision;stamp=elapsed
        func clamp(_ x:Double,_ a:Double,_ b:Double)->Double { min(max(x,a),b) }
        func byte(_ x:Double)->UInt8 {UInt8(clamp(x,0,255).rounded(.toNearestOrEven))}
        var pixels=[UInt8](repeating:0,count:Self.width*Self.height*4)
        var sky=[Int](repeating:Self.height,count:Self.width)
        var prior=[Float?](repeating:nil,count:Self.width)
        let angle=heading*(Double.pi/180),east=sin(angle),north=cos(angle)
        let near=clamp(aglFeet*0.15,100,5700),ratio=pow(62000/near,1/Double(Self.depthSlices))
        var distance=near
        for row in 0...Self.depthSlices {
            let spacing=distance/Self.focal
            let dx=north*spacing,dz=east*spacing
            let x=position.x+east*distance-Double(Self.width-1)*0.5*dx
            let z=position.y-north*distance-Double(Self.width-1)*0.5*dz
            let opacity=byte(245*clamp((63500-distance)/24500,0,1))
            var left:Double?
            for col in 0..<Self.width {
                let p=SIMD2(x+Double(col)*dx,z+Double(col)*dz)
                guard let height=elevation(p),height.isFinite,abs(height)<100_000 else {
                    left=nil;prior[col]=nil;continue
                }
                let terrain=max(0,height)
                let top=max(0,Int(floor(Double(Self.horizon)+(altitude-terrain)/spacing+0.5)))
                let lateral=left.map {(terrain-$0)/spacing} ?? 0
                let forward=row>0 ? (prior[col].map {(terrain-Double($0))/(distance-distance/ratio)} ?? 0) : 0
                left=terrain;prior[col]=Float(terrain)
                let bottom=sky[col]
                guard top<bottom else {continue}
                sky[col]=top
                let slope=clamp(0.83+lateral*0.48+forward*0.4,0.56,1.1),snow=clamp((terrain-2300)/2000,0,1)
                let sea=terrain<0.5
                let r=sea ? 17 : byte((115+snow*62)*slope)
                let g=sea ? 68 : byte((82+snow*70)*slope)
                let b=sea ? 116 : byte((47+snow*91)*slope)
                for y in top..<bottom {
                    let i=(y*Self.width+col)*4
                    pixels[i]=r;pixels[i+1]=g;pixels[i+2]=b;pixels[i+3]=opacity
                }
            }
            distance*=ratio
        }
        image=Image(pixels:pixels)
        return image
    }
}
