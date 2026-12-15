import Foundation
import TailfinCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(ImageIO)
import ImageIO
import CoreGraphics
#endif

enum AuthorizedDaylight {
    static func open(_ start:SIMD2<Double>,esri:EsriImagery,
                     elevation:@escaping @Sendable (TerrainStream.Address) async throws->Data?,
                     transport:@escaping @Sendable (URLRequest) async throws->Data,
                     decode:@escaping @Sendable (Data)throws->Data,diagnostics:EsriImagery.Diagnostics?=nil)throws->LocalSurfaceInput {
        guard let anchor=GeoAnchor(latitude:start.x,longitude:start.y) else {throw EsriImagery.Issue.configuration}
        let stream=try SurfaceStream(anchor:anchor,spacing:125,budgetFallbacks:(0...10).reversed().map {.init(dem:min(10,$0),color:$0)},source:{ key in
            if key.layer == .elevation {
                return try await elevation(key.address)
            }
            do {return try await esri.read(key.address,transport:transport,decode:decode)}
            catch let safe as EsriImagery.Diagnostic {await diagnostics?.record(safe);throw safe}
        })
        return LocalSurfaceInput(anchor:anchor,stream:stream,base:.init(dem:10,color:11),detail:nil,diskCache:nil)
    }
    static func initial(_ input:LocalSurfaceInput,at point:SIMD2<Double>?,
                        diagnostics:EsriImagery.Diagnostics) async throws -> SurfaceStream.Result {
        do {return try await input.initial(point)}
        catch {
            if Task.isCancelled || error is CancellationError {throw CancellationError()}
            if let safe=await diagnostics.failure() {throw safe}
            throw EsriImagery.Issue.unavailable
        }
    }
#if canImport(ImageIO)
    static func decode(_ body:Data)throws->Data {
        guard let source=CGImageSourceCreateWithData(body as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              CGImageSourceGetCount(source)==1,
              let properties=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [String:Any]
        else {throw EsriImagery.Diagnostic(.decode)}
        let width=properties[kCGImagePropertyPixelWidth as String] as? Int
        let height=properties[kCGImagePropertyPixelHeight as String] as? Int
        guard width==256,height==256 else {throw EsriImagery.Diagnostic(.dimensions,width:width,height:height)}
        guard let image=CGImageSourceCreateImageAtIndex(source,0,nil),
              let space=CGColorSpace(name:CGColorSpace.sRGB)
        else {throw EsriImagery.Issue.invalid}
        var rgba=[UInt8](repeating:0,count:256*256*4)
        let ok=rgba.withUnsafeMutableBytes { bytes -> Bool in
            guard let ctx=CGContext(data:bytes.baseAddress,width:256,height:256,bitsPerComponent:8,bytesPerRow:256*4,
                space:space,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            else {return false}
            ctx.draw(image,in:CGRect(x:0,y:0,width:256,height:256))
            return true
        }
        guard ok else {throw EsriImagery.Issue.invalid}
        var rgb=Data();rgb.reserveCapacity(256*256*3)
        for i in stride(from:0,to:rgba.count,by:4) {rgb.append(contentsOf:rgba[i..<(i+3)])}
        return rgb
    }
#endif
}
