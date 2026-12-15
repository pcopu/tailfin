// Explicit-sharing payload from Felix Yang's MIT Tailfin flyby-link.ts.
import Foundation

public struct FlybyCaption:Sendable,Encodable {
    public let title:String?
    public let text:String
    public let url:String?
    public var caption:String {url.map {$0+"\n"+text} ?? text}

    public enum Issue:LocalizedError {
        case input
        public var errorDescription:String? {"Expected a bounded framed Flyby code and an optional HTTP(S) share base."}
    }

    /// A native install has no web origin. It uses the original localhost
    /// caption unless its user explicitly supplies a deployment base URL.
    public static func base(_ input:String)throws->URLComponents {
        guard input.utf8.count<=2048,var c=URLComponents(string:input),
              let scheme=c.scheme?.lowercased(),["http","https"].contains(scheme),
              let host=c.host?.lowercased(),!host.isEmpty else {throw Issue.input}
        c.scheme=scheme;c.host=host
        c.user=nil;c.password=nil;c.query=nil;c.fragment=nil
        if (scheme=="http" && c.port==80) || (scheme=="https" && c.port==443) {c.port=nil}
        if c.path.isEmpty {c.path="/"}
        guard c.url != nil else {throw Issue.input}
        return c
    }

    public static func make(code:String,deployment:String?=nil,title:String="Tailfin")throws->Self {
        guard let frame=FlightPlaceCode.decodeFrame(code),FlightPlaceCode.encodeFrame(frame)==code,
              !title.isEmpty,title.utf8.count<=240 else {throw Issue.input}
        guard let deployment else {return Self(title:nil,text:code+"\n#Tailfin",url:nil)}
        var c=try base(deployment)
        let h=c.host ?? ""
        let local=["localhost","[::1]","::1","0.0.0.0"].contains(h) || h.hasPrefix("127.") || h.hasSuffix(".localhost")
        if local {return Self(title:nil,text:code+"\n#Tailfin",url:nil)}
        // Flight-code alphabet is sealed above and excludes query delimiters.
        c.percentEncodedQuery="flight="+code
        guard let href=c.url?.absoluteString else {throw Issue.input}
        return Self(title:title,text:"#Tailfin",url:href)
    }
}
