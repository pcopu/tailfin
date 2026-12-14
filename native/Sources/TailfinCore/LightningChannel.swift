// Procedural channel/leader and projected arc from Felix Yang's MIT Tailfin.
import Foundation

public enum LightningChannel {
    public struct Point:Sendable {
        public let position:SIMD3<Double>
        public let energy,progress:Double
        public let depth:Int
    }
    public struct Cell:Sendable {
        public var center:SIMD3<Double>
        public let paths:[[Point]],range:Double
        public var axis:SIMD3<Double> {
            guard let spine=paths.first else {return .zero}
            let span=(spine.count-1)/3
            return LightningChannel.unit(spine[2*span].position-spine[span].position)
        }
    }
    public struct Vertex:Sendable {
        public let corner,profile:SIMD4<Float>
    }
    public struct Light:Encodable,Sendable {
        public let intensity,energy:Double
    }
    public static func visual(_ flash:FlightThunder.Flash,enabled:Bool,reduced:Bool)->Light {
        Light(intensity:enabled ? (reduced ? flash.soft : flash.intensity) : 0,
              energy:enabled && !reduced ? flash.channel : 0)
    }
    public static let capacity=4200
    private static func magnitude(_ p:SIMD3<Double>)->Double {sqrt(p.x*p.x+p.y*p.y+p.z*p.z)}
    private static func unit(_ p:SIMD3<Double>)->SIMD3<Double> {
        let len=magnitude(p)
        return len>0 ? p*(1/len) : .zero
    }

    public static func build(id:Int,aircraft:SIMD3<Double>,forward f:SIMD2<Double>,imc:Bool,
                             base:Double,top:Double)->Cell {
        var rng=UInt32(truncatingIfNeeded:id &* 432139 &+ 61 &+ 127193)
        func random()->Double {
            rng ^= rng << 13;rng ^= rng >> 17;rng ^= rng << 5
            return Double(rng)/4294967296
        }
        func noise()->Double {random()*2-1}
        let r=imc ? 385+random()*414 : 2360+random()*1810
        let shifts=[-0.056,0.595,0.35,-0.42,0.74,0.195],index=id%6
        let lateral=index<0 ? 0 : shifts[index]
        let center=SIMD3(aircraft.x+r*(f.x-f.y*lateral),
                         min(top-160,max(base+200,aircraft.y+r*(0.066+0.08*noise()))),
                         aircraft.z+r*(f.y+f.x*lateral))
        let right=SIMD3(-f.y,0,f.x),forward=SIMD3(f.x,0,f.y)
        func locate(_ x:Double,_ y:Double,_ z:Double)->SIMD3<Double> {
            SIMD3(0,y*r,0)+right*(x*r)+forward*(z*r)
        }
        let side=id%2==0 ? 1.0 : -1.0,across=id%3==2,ground = !imc && aircraft.y<6600 && id%3 != 2
        var start=locate(side*(across ? 0.83 : 0.12+0.29*random()),across ? 0.22 : 0.72+0.34*random(),0.23*noise())
        var tip=locate(-side*(across ? 0.84 : 0.12+0.46*random()),across ? -0.16 : -0.76-0.36*random(),0.36*noise())
        start.y=min(start.y,top+240-center.y)
        tip.y=ground ? -center.y : max(tip.y,base-290-center.y)
        var paths=[[Point]]()
        func branch(_ anchors:[SIMD3<Double>],_ energy:Double,_ depth:Int,_ phase:Double,_ span:Double) {
            var points=[anchors[0]]
            func divide(_ a:SIMD3<Double>,_ b:SIMD3<Double>,_ n:Int){
                if n==0 {points.append(b);return}
                let t=0.5+0.124*noise()
                var mid=a+(b-a)*t
                let amp=magnitude(a-b)*(0.139+0.118*random())
                mid.x+=noise()*amp;mid.y+=noise()*amp*0.82;mid.z+=noise()*amp
                divide(a,mid,n-1);divide(mid,b,n-1)
            }
            for i in 1..<anchors.count {divide(anchors[i-1],anchors[i],[8,6,4][depth])}
            let path=points.enumerated().map { i,p -> Point in
                let t=Double(i)/Double(points.count-1)
                let envelope=depth==0 ? min(1,0.16+t*9,ground ? 1 : 0.08+(1-t)*7) : pow(1-t,0.84)
                return Point(position:p,energy:energy*envelope*(0.87+0.21*random()),progress:phase+t*span,depth:depth)
            }
            paths.append(path)
            guard depth<2 else {return}
            let count=depth==0 ? 17+Int(random()*7) : 2+Int(random()*3)
            for i in 0..<count {
                let u=0.08+(0.81*(Double(i)+random()))/Double(count)
                let ix=Int(u*Double(path.count-1)),node=path[ix],v=node.position
                let direction=unit(path[ix+1].position-v)
                let length=depth==0 ? 0.049+0.49*pow(random(),2) : 0.016+0.058*random()
                let variation=locate((random()>0.5 ? 1 : -1)*(0.63+0.29*random()),noise()*0.55-0.27,noise()*0.45)
                let end=v+variation*length+direction*(r*length*0.51)
                let power=depth==0 ? 0.243+0.54*random() : 0.34+0.42*random()
                branch([v,end],node.energy*power,depth+1,node.progress,length*0.72)
            }
        }
        let a=locate(side*(across ? 0.37 : 0.1),across ? 0.069 : 0.215,noise()*0.079)
        let b=locate(-side*(across ? 0.22 : 0.048),-0.096+noise()*0.085,noise()*0.072)
        branch([start,a,b,tip],1,0,0,1)
        return Cell(center:center,paths:paths,range:r)
    }

    public static func size(width:Int,height:Int)->SIMD2<Int>? {
        guard width>0,height>0 else {return nil}
        let ratio=min(1,2560/Double(max(width,height)))
        return SIMD2(max(1,Int((Double(width)*ratio).rounded())),max(1,Int((Double(height)*ratio).rounded())))
    }

    public static func project(_ cell:Cell,age:Double,width:Int,height:Int,camera:SIMD3<Double>,imc:Bool,
                               clip:(SIMD3<Double>)->SIMD3<Double>,sample:(SIMD3<Double>)->Double)->[Vertex] {
        guard width>0,height>0,max(width,height)<=2560 else {return []}
        let scale=Double(height)/1080,w=Double(width),h=Double(height),offset=cell.center-camera
        var output=[Vertex](),previous=SIMD3<Double>.zero
        output.reserveCapacity(min(capacity*4,10000))
        for path in cell.paths {
            var attenuation=1.0,lastDistance=0.0
            for (i,point) in path.enumerated() {
                let d=offset+point.position
                let distance=hypot(hypot(d.x,d.y),d.z),z0=lastDistance
                let a=previous
                var b=clip(point.position+cell.center)
                b.x*=w*0.5;b.y*=h*0.5
                previous=b;lastDistance=distance
                if i==0 || max(a.z,b.z)>1 || min(distance,z0)<65 {continue}
                if min(abs(a.x),abs(b.x))>w*0.5+48 && a.x*b.x>0 {continue}
                if min(abs(a.y),abs(b.y))>h*0.5+48 && a.y*b.y>0 {continue}
                if age<0 && point.progress>1+age/0.064 {break}
                let len=hypot(b.x-a.x,b.y-a.y)
                if len<0.013 {continue}
                if imc {attenuation=0.89*exp(-max(0,distance-140)/320)}
                else if i%9==1 {
                    var optical=0.0
                    for k in 0..<5 {optical+=sample(camera+d*((Double(k)+0.5)/5))}
                    attenuation=exp(-optical*distance*0.00069-distance*0.000094)
                }
                let power=point.energy*attenuation*(point.depth==0 ? 1 : point.depth==1 ? 0.405 : 0.22)
                let half=max(0.56,scale*(0.44+0.88*point.energy)*pow(cell.range/distance,0.48))
                let far=half*14,ux=(b.x-a.x)/len,uy=(b.y-a.y)/len
                let span=(len*0.5)/half
                for j in 0..<4 {
                    let side=j%2==0 ? 1.0 : -1.0,end=j<2 ? -1.0 : 1.0
                    let x=(j<2 ? a.x : b.x)+far*(end*ux+side*uy)
                    let y=(j<2 ? a.y : b.y)+far*(end*uy-side*ux)
                    output.append(Vertex(corner:SIMD4(Float(x*2/w),Float(y*2/h),Float((distance+z0)*0.0005),0),
                                         profile:SIMD4(Float(side*14),Float(end*(span+14)),Float(span),Float(power))))
                }
                if output.count==capacity*4 {return output}
            }
        }
        return output
    }
}
