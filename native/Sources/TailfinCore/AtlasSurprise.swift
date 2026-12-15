/// Original Tailfin Atlas chooses from visible matches when they offer a
/// choice, otherwise from the original full catalog without launching.
public enum AtlasSurprise {
    public struct Choice:Equatable,Sendable {
        public let id:String
        public let resetCollection:Bool
    }
    public static func choose(matches:[String], ordered:[String], selected:String?, unit:Double)->Choice? {
        let reset=matches.count<=1
        let pool=reset ? ordered:matches
        guard !pool.isEmpty,unit.isFinite,unit>=0,unit<1 else {return nil}
        let randomIndex=min(pool.count-1,Int((unit*Double(pool.count)).rounded(.down)))
        let index=pool[randomIndex]==selected ? (randomIndex+1)%pool.count:randomIndex
        return Choice(id:pool[index],resetCollection:reset)
    }
}
