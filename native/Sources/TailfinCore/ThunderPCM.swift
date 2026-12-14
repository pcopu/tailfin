import Foundation

/// Offline approximation of the browser's bandpass and equal-power panner.
/// The upstream envelopes, rates, offsets and per-peal noise choice are preserved.
public enum ThunderPCM {
    public static func render(proximity:Double,pan:Double,cabin:Bool,seed:UInt32,rate:Int=24000)->FlightThunder.Noise {
        let zero=FlightThunder.Noise(left:[],right:[])
        guard (8000...48000).contains(rate),(0.01...1).contains(proximity),(-1...1).contains(pan) else {return zero}
        let plan=FlightThunder.peals(proximity:proximity,pan:pan,cabin:cabin,seed:seed)
        let pink=FlightThunder.noise(sampleRate:rate,brown:false,seed:seed ^ 0x21067843)
        let brown=FlightThunder.noise(sampleRate:rate,brown:true,seed:seed ^ 0x678be240)
        let n=Int(ceil((plan.map {$0.delay+$0.duration+0.024}.max() ?? 0)*Double(rate)))
        var left=[Float](repeating:0,count:n),right=left
        for peal in plan {
            if Task.isCancelled {return zero}
            let bank=peal.brown ? brown : pink
            let start=Int((peal.delay*Double(rate)).rounded())
            let count=min(n-start,Int(ceil(peal.duration*Double(rate))))
            guard count>0 else {continue}
            let pan=peal.pan
            let theta=(pan<=0 ? pan+1 : pan)*Double.pi/2
            let ca=cos(theta),sa=sin(theta)
            // Direct-form II transposed per channel. Recompute at 32-sample intervals.
            var z1=SIMD2<Double>.zero,z2=z1,b=0.0,a1=0.0,a2=0.0
            for i in 0..<count {
                let t=Double(i)/Double(rate),p=t/peal.duration
                if i%32==0 {
                    let hz=peal.top*pow(peal.low/peal.top,min(1,p/0.61))
                    let angle=2*Double.pi*hz/Double(rate),alpha=sin(angle)/(2*0.64)
                    let a0=1+alpha
                    b=alpha/a0;a1 = -2*cos(angle)/a0;a2=(1-alpha)/a0
                }
                let src=(peal.skip+t*peal.rate)*Double(rate),j=Int(src),x=src-Double(j)
                guard bank.left.indices.contains(j+1) else {break}
                let a=SIMD2(Double(bank.left[j]),Double(bank.right[j]))
                let next=SIMD2(Double(bank.left[j+1]),Double(bank.right[j+1]))
                let input=a+(next-a)*x
                let filtered=input*b+z1
                z1=z2-filtered*a1;z2 = -input*b-filtered*a2
                let gain:Double
                if p<0.031 {gain=peal.peak*p/0.031}
                else if p<0.33 {gain=peal.peak*pow(0.31,(p-0.031)/(0.33-0.031))}
                else {let decay=peal.peak*0.31;gain=decay*pow(0.0001/decay,(p-0.33)/0.67)}
                let l=(pan<=0 ? filtered.x+filtered.y*ca : filtered.x*ca)*gain
                let r=(pan<=0 ? filtered.y*sa : filtered.y+filtered.x*sa)*gain
                left[start+i]+=Float(l);right[start+i]+=Float(r)
            }
        }
        return FlightThunder.Noise(left:left,right:right)
    }
}
