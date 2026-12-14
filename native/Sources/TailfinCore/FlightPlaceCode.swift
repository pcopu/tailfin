// Coordinate-place subset of Felix Yang's MIT Tailfin flyby-link and flight-code.
import Foundation

public enum FlightPlaceCode {
    public static func encode(_ coordinates:SIMD2<Double>)->String? {
        guard (-85...85).contains(coordinates.x),(-180...180).contains(coordinates.y) else {return nil}
        func field(_ value:Double)->String {
            // JS toFixed resolves a true binary half toward larger magnitude.
            // FMA distinguishes real ties from a rounded scaled double.
            let absolute=abs(value), whole=floor(absolute*100_000), half=whole+0.5
            let tie=(-half).addingProduct(absolute,100_000)==0
            let printable=tie ? (value<0 ? -1.0 : 1.0)*(whole+1)/100_000 : value
            var word=String(format:"%.5f",locale:Locale(identifier:"en_US_POSIX"),printable)
            while word.last=="0" {word.removeLast()}
            if word.last=="." {word.removeLast()}
            return word=="-0" ? "0" : word
        }
        return "tf:version=1;lat="+field(coordinates.x)+";lon="+field(coordinates.y)
    }

    /// Pasted links are parsed only. Never visit a host or degrade a framed view
    /// into a different flight to the same location.
    public static func decode(_ raw:String)->SIMD2<Double>? {
        guard raw.utf16.count<=2048 else {return nil}
        var input=raw.trimmingCharacters(in:.whitespacesAndNewlines)
        input=input.replacingOccurrences(of:"(?i)^#tailfin\\s+|\\s+#tailfin$",with:"",options:.regularExpression)
        if input.hasPrefix("?") || ["http://","https://"].contains(where:input.lowercased().hasPrefix) {
            guard let url=URLComponents(string:input.hasPrefix("?") ? "https://tailfin.invalid/"+input : input),
                  let entries=url.queryItems?.filter({$0.name=="flight"}),entries.count==1,
                  let code=entries[0].value else {return nil}
            input=code
        }
        guard input.hasPrefix("tf:"),input.utf16.count<=512 else {return nil}
        var fields=[String:String]()
        for token in input.dropFirst(3).split(separator:";",omittingEmptySubsequences:false) {
            let bits=token.split(separator:"=",omittingEmptySubsequences:false)
            guard bits.count==2,["version","lat","lon"].contains(bits[0]),
                  fields.updateValue(String(bits[1]),forKey:String(bits[0]))==nil else {return nil}
        }
        func number(_ name:String,_ range:ClosedRange<Double>)->Double? {
            guard let value=fields[name],value.range(of:#"\A-?[0-9]{1,9}(?:\.[0-9]{1,8})?\z"#,options:.regularExpression) != nil,
                  let n=Double(value),range.contains(n) else {return nil}
            return n
        }
        guard fields["version"]=="1",let lat=number("lat",-85...85),let lon=number("lon",-180...180) else {return nil}
        return SIMD2(lat,lon)
    }
}
