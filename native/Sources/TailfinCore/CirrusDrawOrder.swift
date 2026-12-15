// Tailfin's opt-in SR22T transparent render policy.
public enum CirrusDrawOrder {
    public static func layer(node:String?)->Int {
        if node=="Canopy_Glass" {return 12}
        if node=="Prop_BlurDisk" {return 11}
        return 0
    }
    public static func before(layer:Int,depth:Float,index:Int,otherLayer:Int,otherDepth:Float,otherIndex:Int)->Bool {
        if layer != otherLayer {return layer<otherLayer}
        if depth != otherDepth {return depth>otherDepth}
        return index<otherIndex
    }
}
