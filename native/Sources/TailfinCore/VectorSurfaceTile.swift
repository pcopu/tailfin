import Foundation

/// Offline Mapbox Vector Tile subset used by Tailfin's surface worker.
public enum VectorSurfaceTile {
    public enum Issue: Error { case invalid }
    public static let limit = 6_000_000
    struct Reader {
        let bytes:[UInt8]
        var offset=0
        mutating func varint() throws -> UInt64 {
            var value:UInt64=0
            for i in 0..<10 {
                guard offset<bytes.count else {throw Issue.invalid}
                let b=bytes[offset];offset+=1
                guard i<9 || b<=1 else {throw Issue.invalid}
                value |= UInt64(b&127) << (7*i)
                if b&128==0 {return value}
            }
            throw Issue.invalid
        }
        mutating func field() throws -> (UInt64,UInt64) {
            let key=try varint()
            guard key>>3>0 else {throw Issue.invalid}
            return (key>>3,key&7)
        }
        mutating func data() throws -> [UInt8] {
            let n=try varint()
            guard n<=bytes.count-offset else {throw Issue.invalid}
            let end=offset+Int(n); defer {offset=end}
            return Array(bytes[offset..<end])
        }
        mutating func skip(_ wire:UInt64) throws {
            switch wire {
            case 0: _=try varint()
            case 2:
                let n=try varint()
                guard n<=bytes.count-offset else {throw Issue.invalid};offset+=Int(n)
            case 1,5:
                let count=wire==1 ? 8:4
                guard count<=bytes.count-offset else {throw Issue.invalid};offset+=count
            default: throw Issue.invalid
            }
        }
    }
    struct Value {
        var text="";var active=false
        var number:Double?
    }
    public struct Shape: Sendable {
        public let points:[[SIMD2<Double>]]
        public let isWater,bridge,oneWay:Bool
        public let buildingHeight,buildingBase:Double?
        public let featureID:UInt32?
        public let facadeColor:String?
        public let roadWidth,roadPower:Double
        var sourceBuildingExtent:Double?=nil
    }
    static let streets:[String:(Double,Double)]=["motorway":(29,0.95),"trunk":(23,0.88),"primary":(18,0.77),
        "secondary":(14,0.64),"tertiary":(12,0.5),"minor":(8,0.32),"service":(6,0.21)]
    public static func decode(_ data:Data)throws->[Shape] {try decodeSurface(data).shapes}
    public static func decodeSurface(_ data:Data)throws->(shapes:[Shape],transportation:Int) {
        guard (1..<limit).contains(data.count) else {throw Issue.invalid}
        var r=Reader(bytes:Array(data)),shapes=[Shape](),seen=Set<String>(),transportation=0
        while r.offset<r.bytes.count {
            let (f,w)=try r.field()
            if f==3,w==2 {
                let (name,result,count)=try layer(r.data())
                if name=="transportation" {transportation=count}
                if name=="water" || name=="transportation" || name=="building" {
                    guard seen.insert(name).inserted,shapes.count+result.count<=4096 else {throw Issue.invalid}
                    shapes+=result
                }
            } else {try r.skip(w)}
        }
        return (shapes,transportation)
    }
    static func layer(_ bytes:[UInt8]) throws -> (String,[Shape],Int) {
        var r=Reader(bytes:bytes),name="",extent:UInt64=4096,features=[[UInt8]](),keys=[String](),values=[Value]()
        while r.offset<r.bytes.count {
            switch try r.field() {
            case (1,2): name=String(decoding:try r.data(),as:UTF8.self)
            case (2,2):
                guard features.count<4096 else {throw Issue.invalid}; features.append(try r.data())
            case (3,2):keys.append(String(decoding:try r.data(),as:UTF8.self))
            case (4,2):values.append(try value(r.data()))
            case (5,0):extent=try r.varint()
            case (_,let w):try r.skip(w)
            }
        }
        guard name=="water" || name=="transportation" || name=="building" else {return (name,[],features.count)}
        guard (1...65536).contains(extent) else {throw Issue.invalid}
        return (name,try features.compactMap {try feature($0,name,Double(extent),keys,values)},features.count)
    }
    static func value(_ bytes:[UInt8])throws->Value {
        var r=Reader(bytes:bytes),v=Value()
        while r.offset<r.bytes.count {
            switch try r.field() {
            case (1,2): v.text=String(decoding:try r.data(),as:UTF8.self);v.active = !v.text.isEmpty;v.number=Double(v.text)
            case (2,5):
                // Float and double are both standard MVT Value forms.
                let width=4
                guard width<=bytes.count-r.offset else {throw Issue.invalid}
                var bits:UInt64=0
                for i in 0..<width {bits |= UInt64(bytes[r.offset+i]) << (8*i)}
                r.offset+=width
                let n=Double(Float(bitPattern:UInt32(bits)))
                v.number=n;v.active=n != 0 && !n.isNaN
            case (3,1):
                guard 8<=bytes.count-r.offset else {throw Issue.invalid}
                var bits:UInt64=0
                for i in 0..<8 {bits |= UInt64(bytes[r.offset+i]) << (8*i)}
                r.offset+=8;let n=Double(bitPattern:bits);v.number=n;v.active=n != 0 && !n.isNaN
            case (4,0):let n=Int64(bitPattern:try r.varint());v.number=Double(n);v.active=n != 0
            case (5,0),(7,0):let n=try r.varint();v.number=Double(n);v.active=n != 0
            case (6,0):
                let u=try r.varint(),n=Int64(u>>1) ^ -Int64(u&1)
                v.number=Double(n);v.active=n != 0
            case (_,let w):try r.skip(w)
            }
        }
        return v
    }
    static func feature(_ bytes:[UInt8],_ name:String,_ extent:Double,_ keys:[String],_ values:[Value]) throws -> Shape? {
        var r=Reader(bytes:bytes),kind:UInt64=0,tags=[UInt8](),geometry=[UInt8](),featureID:UInt32?
        while r.offset<r.bytes.count {
            switch try r.field() {
            case (1,0):featureID=UInt32(truncatingIfNeeded:try r.varint())
            case (2,2):tags+=try r.data()
            case (3,0):kind=try r.varint()
            case (4,2):geometry+=try r.data()
            case (_,let w):try r.skip(w)
            }
        }
        let water=name=="water",building=name=="building",polygon=water || building
        guard kind==(polygon ? 3:2) else {return nil}
        var t=Reader(bytes:tags),props=[String:Value]()
        while t.offset<t.bytes.count {
            let k=try t.varint(),v=try t.varint()
            guard k<keys.count,v<values.count else {throw Issue.invalid}
            props[keys[Int(k)]]=values[Int(v)]
        }
        let brunnel=props["brunnel"]?.text
        if building {
            if props["hide_3d"]?.active==true {return nil}
        } else if brunnel=="tunnel" || props[water ? "intermittent":"indoor"]?.active==true {return nil}
        let height=props["render_height"]?.number
        let base=props["render_min_height"]?.number ?? 0
        if building {
            guard let height,(18...1000).contains(height),base.isFinite,max(0,base)<height else {return nil}
        }
        let (width,power):(Double,Double)
        if polygon {(width,power)=(0,0)}
        else if let entry=streets[props["class"]?.text ?? ""] {(width,power)=entry}
        else {return nil}
        var g=Reader(bytes:geometry),paths=[[SIMD2<Double>]](),path=[SIMD2<Double>](),x=0,y=0,closed=false
        func zig(_ u:UInt64)throws->Int {
            guard u<=UInt32.max else {throw Issue.invalid}
            return Int(u>>1) ^ -Int(u&1)
        }
        while g.offset<g.bytes.count {
            let c=try g.varint(),n=c>>3,op=c&7
            guard (1...65_536).contains(n) else {throw Issue.invalid}
            if op==7 {
                guard polygon,n==1,path.count>=3,!closed else {throw Issue.invalid}
                closed=true; continue
            }
            if op==1 {
                guard n==1 else {throw Issue.invalid}
                if !path.isEmpty {
                    guard polygon ? closed:path.count>=2 else {throw Issue.invalid}
                    paths.append(path);path=[]
                }
                closed=false
            } else if op != 2 || path.isEmpty || closed {throw Issue.invalid}
            for _ in 0..<n {
                x+=try zig(g.varint());y+=try zig(g.varint())
                guard abs(x)<=1_048_576,abs(y)<=1_048_576 else {throw Issue.invalid}
                path.append(SIMD2(Double(x)/extent,Double(y)/extent))
            }
        }
        guard polygon ? closed:path.count>=2 else {throw Issue.invalid}
        paths.append(path)
        return Shape(points:paths,isWater:water,bridge:brunnel=="bridge",oneWay:props["oneway"]?.active==true,buildingHeight:building ? height:nil,buildingBase:building ? max(0,base):nil,featureID:featureID,facadeColor:building ? props["colour"]?.text:nil,roadWidth:width,roadPower:power,sourceBuildingExtent:building ? extent:nil)
    }
}

extension VectorSurfaceTile {
    /// CPU preview for admitted vectors: even-odd water with dry holes, round road decks.
    /// Deliberately does not claim browser Canvas antialiasing, lamps or shore distance.
    public static func preview(_ data:Data,meters:Double,size:Int=256)throws->Data {
        let rgb=try mask(data,meters:meters,size:size)
        var output=Data("P6\n\(size) \(size)\n255\n".utf8)
        output.append(contentsOf:rgb);return output
    }
    public static func mask(_ data:Data,meters:Double,size s:Int=256)throws->[UInt8] {
        guard meters.isFinite,(1...5_000_000).contains(meters),(16...512).contains(s) else {throw Issue.invalid}
        return try mask(shapes:decode(data),meters:meters,size:s)
    }
    static func mask(shapes:[Shape],meters:Double,size s:Int)throws->[UInt8] {
        let scale=Double(s)
        var work=0,rgb=[UInt8](repeating:0,count:s*s*3)
        func spend(_ n:Int)throws {
            guard n<=24_000_000-work else {throw Issue.invalid}; work+=n
        }
        for shape in shapes where shape.buildingHeight==nil {
            if shape.isWater {
                for y in 0..<s {
                    let py=(Double(y)+0.5)/scale
                    var hits=[Double]()
                    for ring in shape.points {
                        try spend(ring.count)
                        for i in ring.indices {
                            let a=ring[i],b=ring[(i+1)%ring.count]
                            if (a.y>py) != (b.y>py) {hits.append(a.x+(b.x-a.x)*(py-a.y)/(b.y-a.y))}
                        }
                    }
                    guard hits.count%2==0 else {throw Issue.invalid}
                    hits.sort()
                    for i in stride(from:0,to:hits.count,by:2) {
                        let l=max(0,min(s,Int(ceil(hits[i]*scale-0.5))))
                        let r=max(0,min(s,Int(ceil(hits[i+1]*scale-0.5))))
                        try spend(r-l)
                        for x in l..<r {rgb[(y*s+x)*3]=255}
                    }
                }
            } else {
                let radius=max(1.1,shape.roadWidth*(shape.oneWay && !shape.bridge ? 0.6:1)*scale/meters)/2
                var touched=[Bool](repeating:false,count:s*s)
                try spend(touched.count)
                for line in shape.points {
                    for i in 1..<line.count {
                        let a=line[i-1]*scale,b=line[i]*scale,d=b-a,q=d.x*d.x+d.y*d.y
                        let l=max(0,min(s,Int(floor(min(a.x,b.x)-radius))))
                        let r=max(0,min(s,Int(ceil(max(a.x,b.x)+radius))))
                        let t=max(0,min(s,Int(floor(min(a.y,b.y)-radius))))
                        let z=max(0,min(s,Int(ceil(max(a.y,b.y)+radius))))
                        try spend((r-l)*(z-t))
                        for y in t..<z {for x in l..<r {
                            let p=SIMD2(Double(x)+0.5,Double(y)+0.5)-a
                            let f=q==0 ? 0:max(0,min(1,(p.x*d.x+p.y*d.y)/q))
                            let e=p-f*d
                            if e.x*e.x+e.y*e.y<=radius*radius {touched[y*s+x]=true}
                        }}
                    }
                }
                let amount=Int((shape.roadPower*47).rounded())
                for i in touched.indices where touched[i] {
                    rgb[i*3+1]=UInt8(min(255,Int(rgb[i*3+1])+amount))
                    if shape.bridge {rgb[i*3+2]=255}
                }
            }
        }
        return rgb
    }
}
