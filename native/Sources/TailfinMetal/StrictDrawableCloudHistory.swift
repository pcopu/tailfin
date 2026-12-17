/// A strict interactive drawable resize invalidates cloud history even when
/// the quality cap chooses the same internal raw and resolve raster.
struct StrictDrawableCloudHistory {
    struct Raster:Equatable,Sendable {
        let width,height:Int32
        init?(width:Double,height:Double) {
            let extent=Double(Int32.max)
            guard (1...extent).contains(width),(1...extent).contains(height),
                  width.rounded(.towardZero)==width,height.rounded(.towardZero)==height else {return nil}
            self.width=Int32(width);self.height=Int32(height)
        }
    }
    struct Change:Equatable,Sendable {
        fileprivate let serial:UInt64
        fileprivate let raster:Raster
    }
    private var observed:Raster?
    private var pending:Change?
    private var serial:UInt64=0
    var needsReset:Bool {pending != nil}

    mutating func seed(_ raster:Raster?) {
        if observed==nil {observed=raster}
    }

    /// Missing/duplicate notices do not consume an actual change. A second
    /// resize, including a return to the previous raster, invalidates the old token.
    @discardableResult mutating func resized(_ raster:Raster?)->Bool {
        guard let raster else {return false}
        guard let observed else {self.observed=raster;return false}
        guard observed != raster else {return false}
        self.observed=raster;serial &+= 1
        pending=Change(serial:serial,raster:raster)
        return true
    }

    func stage(actual raster:Raster?)->Change? {
        guard let pending,pending.raster==raster else {return nil}
        return pending
    }

    @discardableResult mutating func finish(_ change:Change,completed:Bool)->Bool {
        guard completed,pending==change else {return false}
        pending=nil
        return true
    }
}
