// Coordinate-place subset of Felix Yang's MIT Tailfin flyby-link and flight-code.
import Foundation

public enum FlightPlaceCode {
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
