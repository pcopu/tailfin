// Local implementation of the corresponding Tailfin Flight Menu settings.
import Foundation

public enum FlightLanguage {
    public static let tags=["en","zh-CN","zh-TW","ja","ko","fr","de","es","pt-BR","it","nl","pl","ru"]
    public static let names=["English","简体中文","繁體中文","日本語","한국어","Français","Deutsch","Español",
                             "Português (Brasil)","Italiano","Nederlands","Polski","Русский"]
    private static let aliases=["eng":"en","zho":"zh","chi":"zh","cmn":"zh","jpn":"ja","kor":"ko","fra":"fr","fre":"fr",
                                "deu":"de","ger":"de","spa":"es","por":"pt","ita":"it","nld":"nl","dut":"nl","pol":"pl","rus":"ru"]
    public static func choose(_ saved:String?,preferred:[String])->String {
        if let saved,tags.contains(saved) {return saved}
        for value in preferred.prefix(32) where value.utf8.count<=128 {
            // Well-formed language, script and region, with optional BCP 47 variants/extensions.
            guard value.range(of:#"\A[a-zA-Z]{2,3}(?:-[a-zA-Z]{4})?(?:-[a-zA-Z]{2}|-[0-9]{3})?(?:-(?:[a-zA-Z0-9]{5,8}|[0-9][a-zA-Z0-9]{3}))*(?:-[a-wy-zA-WY-Z0-9](?:-[a-zA-Z0-9]{2,8})+)*(?:-[xX](?:-[a-zA-Z0-9]{1,8})+)?\z"#,
                              options:.regularExpression) != nil else {continue}
            let parts=value.lowercased().split(separator:"-").map(String.init)
            // Duplicate variants or extension singletons make an Intl.Locale tag invalid.
            var i=1
            if i<parts.count,parts[i].count==4,parts[i].first?.isLetter==true {i+=1}
            if i<parts.count,(parts[i].count==2 || (parts[i].count==3 && parts[i].allSatisfy(\.isNumber))) {i+=1}
            var seen=Set<String>(),valid=true,extensionMode=false
            for later in parts.dropFirst(i) {
                if later=="x" {break}
                if later.count==1 {extensionMode=true;if !seen.insert(later).inserted {valid=false}}
                else if !extensionMode && !seen.insert(later).inserted {valid=false}
            }
            guard valid,let base=parts.first else {continue}
            let language=aliases[base] ?? base
            if language=="pt" {return "pt-BR"}
            if language=="zh" {
                let rest=parts.dropFirst()
                if rest.first?.count==4,let script=rest.first {return script=="hant" ? "zh-TW" : "zh-CN"}
                return rest.first.map {["tw","hk","mo"].contains($0)}==true ? "zh-TW" : "zh-CN"
            }
            if tags.contains(language) {return language}
        }
        return "en"
    }
    public static func text(_ key:String,locale:String)->String {
        FlightHubStrings.local[locale]?[key] ?? FlightHubStrings.local["en"]?[key] ?? key
    }
    public static var keys:[String] {FlightHubStrings.local["en"]?.keys.sorted() ?? []}
}

/// The live viewport clock; the flight integrator retains its own original step clamp.
public enum FlightPlaybackRate {
    public static let options=[0.25,0.5,1.0,1.5,2.0]
    public static let standard=1.0
    public static func delta(seconds:Double,rate:Double,paused:Bool)->Double {
        guard !paused,seconds.isFinite,seconds>0,options.contains(rate) else {return 0}
        return min(seconds,0.1)*rate
    }
}

public struct FlightHubSettings {
    public static let weather:[Weather]=[.skyClear,.goldenCumulus,.clearAlpine,.overcastRain,.thunderstorm,.imcStorm]
    public static let altitudeRange=4000.0...12000.0
    public static let coverageRange=0.05...0.95
    public static let solarRange = -12.0...65.0
    public static let tabOrder=["atlas","hangar","flight","conditions","audio","graphics","album"]
    public static func visibleTabs(audio:Bool,album:Bool)->[String] {
        tabOrder.filter {["flight","conditions","graphics"].contains($0) || (audio && $0=="audio") || (album && $0=="album")}
    }
    public var flight:FlightHandling
    public var autopilot:Bool
    public var flaps,altitude:Double
    public var camera:FlightCameraMode
    public var weather:Weather
    public var daylight:Daylight
    public var sun:SIMD2<Double>
    public var coverage:Double
    public var atlasWeather=true
    public var hud:Bool
    public var rate:Double
    public var layers:FlightLayers
    public var effects,music:Double?

    public init(flight:FlightHandling,autopilot:Bool,flaps:Double,altitude:Double,camera:FlightCameraMode,
                weather:Weather,daylight:Daylight,sun:SIMD2<Double>,coverage:Double,hud:Bool,effects:Double?,music:Double?,rate:Double=FlightPlaybackRate.standard,layers:FlightLayers = .init()) {
        self.flight=flight;self.autopilot=autopilot;self.flaps=flaps;self.altitude=altitude;self.camera=camera
        self.weather=weather;self.daylight=daylight;self.sun=sun;self.coverage=coverage;self.hud=hud
        self.effects=effects;self.music=music;self.rate=rate;self.layers=layers
    }
    public mutating func changeDaylight(_ next:Daylight) {
        daylight=next;sun=next.anglesDegrees
    }
    public mutating func setSun(elevation:Double,azimuth:Double) {
        guard elevation.isFinite,azimuth.isFinite else {return}
        let a=(azimuth.truncatingRemainder(dividingBy:360)+360).truncatingRemainder(dividingBy:360)
        sun=SIMD2(min(65,max(-12,elevation)),a)
    }
}
