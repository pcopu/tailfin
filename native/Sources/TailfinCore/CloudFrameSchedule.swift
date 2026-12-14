/// Single-in-flight cloud-frame bookkeeping for the staged Metal passes.
/// Failed or outdated command buffers never become temporal history.
public struct CloudFrameSchedule:Sendable {
    public struct Size:Equatable,Sendable {
        public let raw,resolved:SIMD2<Int32>
    }
    public struct Work:Sendable {
        public enum Kind:Sendable {case clear,render}
        public let serial:UInt64,size:Size,kind:Kind
        public let allocate,historyValid:Bool
        public let readSlot,writeSlot:Int
        public let jitter:SIMD2<Double>
    }
    private var serial:UInt64=0
    private var activeSize:Size?,pending:Work?
    private var readSlot=0,valid=false,disabledClearNeeded=true
    private var invalidation:UInt64=0,pendingInvalidation:UInt64=0
    public init() {}
    public mutating func reset() {
        invalidation &+= 1
        valid=false
    }

    public mutating func begin(width:Int,height:Int,quality:FlightQuality,enabled:Bool,
                               history:CloudHistory.Step)->Work? {
        guard pending==nil,width>0,height>0 else {return nil}
        let target=quality.sizes(pixelWidth:width,pixelHeight:height)
        let size=Size(raw:target.raw,resolved:target.resolve)
        let resize=activeSize != size
        if resize { valid=false;disabledClearNeeded=true }
        if !enabled {
            valid=false
            if !disabledClearNeeded {return nil}
        }
        serial &+= 1
        let phase=(history.sample%8+8)%8
        let work=Work(serial:serial,size:size,kind:enabled ? .render : .clear,allocate:resize,
                      historyValid:enabled && valid && history.valid && !resize,readSlot:readSlot,writeSlot:1-readSlot,
                      jitter:enabled ? CloudSampling.subpixel[phase] : .zero)
        pending=work
        pendingInvalidation=invalidation
        return work
    }

    /// Call only after all stage writes and presentation reads have completed.
    /// A stale callback is ignored. Failed frames request a fresh history.
    @discardableResult public mutating func finish(serial:UInt64,succeeded:Bool)->Bool {
        guard let work=pending,work.serial==serial else {return false}
        pending=nil
        guard succeeded else { valid=false;disabledClearNeeded=true;return false }
        activeSize=work.size
        switch work.kind {
        case .clear: disabledClearNeeded=false;valid=false
        case .render:
            readSlot=work.writeSlot
            valid=pendingInvalidation==invalidation
            disabledClearNeeded=true
        }
        return true
    }
}
