// Port of Felix Yang's MIT Tailfin flight-quality.ts and cloud size functions.
import Foundation

public enum FlightQuality: String,CaseIterable,Sendable {
    case performance,balanced,high,ultra
    public struct Budget:Sendable {
        public let scale:Double,raw:Int,resolve:Int
        public let pixels:Int,minDPR:Double,maxDPR:Double
    }
    public var budget:Budget {
        switch self {
        case .performance: Budget(scale:0.49,raw:720,resolve:1440,pixels:1296000,minDPR:0.8,maxDPR:1)
        case .balanced: Budget(scale:0.61,raw:972,resolve:1920,pixels:2332800,minDPR:1,maxDPR:1.5)
        case .high: Budget(scale:0.74,raw:1280,resolve:2304,pixels:3800000,minDPR:1,maxDPR:2)
        case .ultra: Budget(scale:0.89,raw:1920,resolve:3328,pixels:8294400,minDPR:1.32,maxDPR:2)
        }
    }

    /// Bound the HDR scene and depth before the cloud-enabled decision.
    /// The drawable itself stays at display resolution.
    public func sceneSize(drawableWidth:Int,drawableHeight:Int)->SIMD2<Int>? {
        guard drawableWidth>0,drawableHeight>0 else {return nil}
        let limit=8192, budget=budget.pixels
        if drawableWidth<=limit,drawableHeight<=limit,drawableWidth<=budget/drawableHeight {
            return SIMD2(drawableWidth,drawableHeight)
        }
        let w=Double(drawableWidth),h=Double(drawableHeight)
        let factor=min(Double(limit)/w,Double(limit)/h,sqrt(Double(budget)/(w*h)))
        let width=min(limit,max(1,Int((w*factor).rounded(.down))))
        let height=min(limit,budget/width,max(1,Int((h*factor).rounded(.down))))
        return SIMD2(width,height)
    }

    public func sizes(pixelWidth:Int,pixelHeight:Int)->(raw:SIMD2<Int32>,resolve:SIMD2<Int32>) {
        let b=budget
        let width=Double(max(0,min(Int(Int32.max),pixelWidth))),height=Double(max(0,min(Int(Int32.max),pixelHeight)))
        func round(_ x:Double)->Int32 {Int32(max(1,floor(x+0.5)))}
        let rw=max(64,floor(max(64,width)*b.scale+0.5)),rh=max(64,floor(max(64,height)*b.scale+0.5))
        let rawScale=min(1,Double(b.raw)/max(rw,rh)), fullScale=min(1,Double(b.resolve)/max(1,width,height))
        return (SIMD2(max(64,round(rw*rawScale)),max(64,round(rh*rawScale))),SIMD2(round(width*fullScale),round(height*fullScale)))
    }

    /// No selection keeps the shipped native HDR default. Auto is explicit.
    public enum Preference:String,CaseIterable,Codable,Sendable {
        case auto,performance,balanced,high,ultra
        public var manual:FlightQuality? {FlightQuality(rawValue:rawValue)}
        /// A fresh ordinary launch matches the browser's Auto/High entry.
        /// Command-line setups keep the native fixture/default choice.
        public static func controllerForLaunch(_ preference:Self?,supplied:[String],explicitHandling:Bool)->Controller {
            if supplied.isEmpty && !explicitHandling {return controller(preference ?? .auto)}
            return controller(preference)
        }
        /// A strict offline flight is interactive even though its library
        /// path is explicit. The renderer choice is not a Graphics choice.
        public static func controllerForStrictInteractiveOffline(_ preference:Self?)->Controller {
            controller(preference ?? .auto)
        }
        public static func controller(_ preference:Self?)->Controller {
            if let preference {return Controller(manual:preference.manual)}
            return Controller(manual:.balanced)
        }
    }

    public struct Controller:Sendable {
        public private(set) var level:FlightQuality
        public private(set) var manual:FlightQuality?
        public private(set) var measured:Double?
        private var settle=3800.0
        private var headroom=0,overload=0
        private var failed:FlightQuality?
        private var samples=[Double]()
        public init(manual:FlightQuality? = nil) { self.manual=manual; self.level=manual ?? .high }
        public mutating func select(_ next:FlightQuality?) {
            manual=next
            if let next {level=next}
            measured=nil;failed=nil;samples.removeAll(keepingCapacity:true)
            headroom=0;overload=0;settle=1600
        }
        @discardableResult public mutating func observe(_ ms:Double)->Bool {
            guard ms.isFinite,ms>0,ms<=180 else { return false }
            if settle>0 {
                settle-=ms
                return false
            }
            samples.append(ms)
            guard samples.count==90 else { return false }
            samples.sort()
            let p=samples[67]
            measured=p
            samples.removeAll(keepingCapacity:true)
            if manual==nil {
                overload=p>32 ? overload+1 : 0
                headroom=p<(level == .high ? 13.9 : 18.1) ? headroom+1 : 0
                let levels=FlightQuality.allCases,i=levels.firstIndex(of:level)!
                if i>0 && (overload>=2 || p>47) {
                    failed=level;level=levels[i-1];settle=4600
                } else if i+1<levels.count {
                    let up=levels[i+1]
                    if headroom>=(up==failed ? 18 : 6) {level=up;settle=5100}
                }
                if settle>0 { headroom=0;overload=0 }
            }
            return true
        }
    }
}
