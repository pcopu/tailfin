import Foundation
import CZlib

/// Bounded PNG decoder for the exact Mapzen Terrarium raster. No color management:
/// RGB channel integers encode meters, not display color.
public enum TerrariumPNG {
    public enum Issue:Error {case invalid}
    public static let maxBytes=524_288
    public static func decode(_ data:Data)throws->Data {try decode(data,alphaOnly:false)}
    /// VIIRS uses its alpha channel as the exact settlement mask, not RGB brightness.
    public static func decodeAlpha(_ data:Data)throws->Data {try decode(data,alphaOnly:true)}
    private static func decode(_ data:Data,alphaOnly:Bool)throws->Data {
        guard (57...maxBytes).contains(data.count) else {throw Issue.invalid}
        let bytes=Array(data)
        guard Array(bytes.prefix(8))==[137,80,78,71,13,10,26,10] else {throw Issue.invalid}
        func be(_ i:Int)->Int {(Int(bytes[i])<<24)|(Int(bytes[i+1])<<16)|(Int(bytes[i+2])<<8)|Int(bytes[i+3])}
        var i=8,channels=0,compressed=[UInt8](),finished=false,idat=false,afterIDAT=false
        while i+12<=bytes.count {
            let len=be(i),start=i+8,end=start+len
            guard end>=start,end<=bytes.count-4 else {throw Issue.invalid}
            let type=String(decoding:bytes[(i+4)..<start],as:UTF8.self)
            let crc=bytes.withUnsafeBufferPointer {p in crc32(0,p.baseAddress!+i+4,uInt(len+4))}
            guard Int(crc)==be(end) else {throw Issue.invalid}
            switch type {
            case "IHDR":
                guard i==8,len==13,be(start)==256,be(start+4)==256,bytes[start+8]==8,
                      [2,6].contains(bytes[start+9]),bytes[start+10...start+12].allSatisfy({$0==0})
                else {throw Issue.invalid}
                channels=bytes[start+9]==2 ? 3 : 4
            case "IDAT":
                guard channels != 0,!afterIDAT,len<=maxBytes-compressed.count else {throw Issue.invalid}
                compressed.append(contentsOf:bytes[start..<end]);idat=true
            case "IEND":
                guard len==0,idat,end+4==bytes.count else {throw Issue.invalid}
                finished=true
            default:
                // Ancillary metadata is irrelevant to numeric heights.
                guard i>8,bytes[i+4]&0x20 != 0 else {throw Issue.invalid}
                if idat {afterIDAT=true}
            }
            i=end+4
            if finished {break}
        }
        guard finished,!compressed.isEmpty,(!alphaOnly || channels==4) else {throw Issue.invalid}
        let stride=256*channels+1,total=256*stride
        var count=uLongf(total),filtered=[UInt8](repeating:0,count:total)
        let code=filtered.withUnsafeMutableBufferPointer {dst in
            compressed.withUnsafeBufferPointer {src in
                uncompress(dst.baseAddress!,&count,src.baseAddress!,uLong(src.count))
            }
        }
        guard code==Z_OK,count==total else {throw Issue.invalid}
        var out=[UInt8](repeating:0,count:256*256*(alphaOnly ? 1 : 3))
        func paeth(_ a:Int,_ b:Int,_ c:Int)->Int {
            let p=a+b-c,aa=abs(p-a),bb=abs(p-b),cc=abs(p-c)
            return aa<=bb && aa<=cc ? a : bb<=cc ? b : c
        }
        for y in 0..<256 {
            let row=y*stride,filter=filtered[row]
            guard filter<=4 else {throw Issue.invalid}
            for j in 0..<(stride-1) {
                let k=row+j+1,x=j%channels
                let a=j>=channels ? Int(filtered[k-channels]) : 0
                let b=y>0 ? Int(filtered[k-stride]) : 0
                let c=y>0 && j>=channels ? Int(filtered[k-stride-channels]) : 0
                let pred:Int
                switch filter {case 1:pred=a;case 2:pred=b;case 3:pred=(a+b)/2;case 4:pred=paeth(a,b,c);default:pred=0}
                filtered[k] &+= UInt8(pred)
                if alphaOnly {
                    if x==3 {out[y*256+j/channels]=filtered[k]}
                } else if x<3 {out[(y*256+j/channels)*3+x]=filtered[k]}
                else if filtered[k] != 255 {throw Issue.invalid}
            }
        }
        return Data(out)
    }
}
