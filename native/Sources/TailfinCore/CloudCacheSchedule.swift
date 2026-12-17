import Foundation

/// Tracks the original field/light invalidation thresholds separately per
/// cascade and only publishes cache generation keys after a successful bake.
public struct CloudCacheSchedule:Sendable {
    public struct Shape:Sendable {
        public let base,top,coverage,overcast,storm,clearance,imc:Double
        public let hero:SIMD2<Double>
        public init(base:Double,top:Double,coverage:Double,overcast:Double,storm:Double,clearance:Double,imc:Double,
                    hero:SIMD2<Double>) {
            (self.base,self.top,self.coverage,self.overcast,self.storm,self.clearance,self.imc,self.hero) =
            (base,top,coverage,overcast,storm,clearance,imc,hero)
        }
        fileprivate func changed(since old:Shape)->Bool {
            abs(old.coverage-coverage)>0.0001 || abs(old.top-top)>105 || old.base != base
                || old.overcast != overcast || old.storm != storm || old.clearance != clearance || old.hero != hero
                || old.imc != imc
        }
    }

    public struct Bake:Sendable {
        public let cascade:CloudCascade,field:Bool,light:Bool
    }

    public struct Work:Sendable {
        public let serial:UInt64,near:Bake,far:Bake
        fileprivate let shape:Shape,sigma:Double,sun:SIMD3<Double>
        fileprivate let shapeChanged:Bool,lightChanged:Bool
    }
    private var nearCenter:SIMD2<Double>?,farCenter:SIMD2<Double>?
    private var lastShape:Shape?,lastSun:SIMD3<Double>?,lastSigma:Double?
    private var pending:Work?
    private var serial:UInt64=0
    public init() {}
    public mutating func retryAll() {
        pending=nil;nearCenter=nil;farCenter=nil;lastShape=nil;lastSun=nil;lastSigma=nil
    }
    public mutating func begin(focus:SIMD2<Double>,shape:Shape,light:SIMD3<Double>,sigma:Double)->Work? {
        guard pending==nil else {return nil}
        let near=CloudCascade(layout:.near,focus:focus,cloudBase:shape.base,cloudTop:shape.top)
        let far=CloudCascade(layout:.far,focus:focus,cloudBase:shape.base,cloudTop:shape.top)
        let shapeChanged=lastShape.map(shape.changed(since:)) ?? true
        let delta=lastSun.map { $0-light }
        let movedLight=delta.map { $0.x*$0.x+$0.y*$0.y+$0.z*$0.z>1e-6 } ?? true
        let lightChanged=lastSigma != sigma || movedLight
        let nearField=shapeChanged || near.center != nearCenter
        let farField=shapeChanged || far.center != farCenter
        guard nearField || farField || lightChanged else {return nil}
        serial &+= 1
        let work=Work(serial:serial,near:Bake(cascade:near,field:nearField,light:nearField || lightChanged),
                      far:Bake(cascade:far,field:farField,light:farField || lightChanged),shape:shape,sigma:sigma,
                      sun:light,shapeChanged:shapeChanged,lightChanged:lightChanged)
        pending=work
        return work
    }
    public struct ReceiverTop:Sendable {
        public let baked,current:Double
        fileprivate init(baked:Double,current:Double) {(self.baked,self.current)=(baked,current)}
    }

    /// The source samples a deliberately retained field at the current top.
    /// A strict receiver may accept *only* that top-only difference. This
    /// queries the completed scheduler without recording a request or bake.
    public func completedReceiverTop(focus:SIMD2<Double>,shape:Shape,light:SIMD3<Double>,sigma:Double)->ReceiverTop? {
        guard pending==nil,let old=lastShape,let lastSun,let lastSigma,
              focus.x.isFinite,focus.y.isFinite,shape.base.isFinite,shape.top.isFinite,old.top.isFinite,
              shape.top>shape.base,old.top>old.base,shape.top != old.top,
              !shape.changed(since:old),shape.coverage==old.coverage,light==lastSun,sigma==lastSigma
        else {return nil}
        let near=CloudCascade(layout:.near,focus:focus,cloudBase:shape.base,cloudTop:shape.top)
        let far=CloudCascade(layout:.far,focus:focus,cloudBase:shape.base,cloudTop:shape.top)
        guard nearCenter==near.center,farCenter==far.center else {return nil}
        return ReceiverTop(baked:old.top,current:shape.top)
    }

    @discardableResult public mutating func finish(serial:UInt64,succeeded:Bool)->Bool {
        guard let work=pending,work.serial==serial else {return false}
        pending=nil
        if !succeeded {
            // A partial command may already have overwritten either texture.
            retryAll()
            return false
        }
        if work.near.field {nearCenter=work.near.cascade.center}
        if work.far.field {farCenter=work.far.cascade.center}
        if work.shapeChanged {lastShape=work.shape}
        if work.lightChanged {lastSun=work.sun;lastSigma=work.sigma}
        return true
    }
}
