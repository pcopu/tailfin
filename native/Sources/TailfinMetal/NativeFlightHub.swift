#if os(macOS)
import AppKit
import TailfinCore

/// The subset of upstream Flight Menu controls backed by the native flight.
@MainActor final class NativeFlightHub:NSObject {
    enum Result {
        case cancel,apply(FlightHubSettings),album,atlas,hangar,share
    }
    private let box=NSAlert(),tabs=NSTabView(),language=NSPopUpButton(frame:.zero,pullsDown:false)
    private let trim=NSPopUpButton(frame:.zero,pullsDown:false),flaps=NSPopUpButton(frame:.zero,pullsDown:false)
    private let rate=NSPopUpButton(frame:.zero,pullsDown:false)
    private let camera=NSPopUpButton(frame:.zero,pullsDown:false),weather=NSPopUpButton(frame:.zero,pullsDown:false)
    private let daylight=NSPopUpButton(frame:.zero,pullsDown:false),flashes=NSPopUpButton(frame:.zero,pullsDown:false)
    private let autoAtlasWeather=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let autopilot=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let level=NSButton(checkboxWithTitle:"",target:nil,action:nil),hud=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let qualityMenu=NSPopUpButton(frame:.zero,pullsDown:false)
    private let aircraft=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let clouds=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let terrain=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let ocean=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let weatherFx=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private var labels:[(NSTextField,String)]=[],choices:[(NSPopUpButton,[String])]=[]
    private var toggleLabels:[(NSButton,String)]=[]
    private var readouts:[(NSSlider,NSTextField)]=[]
    private let altitude,elevation,azimuth,coverage,effects,music:NSSlider
    private let preferred=Locale.preferredLanguages
    private let original:FlightHubSettings
    private let heavy:Bool
    private let hasAlbum,hasAtlas,hasHangar,hasShare:Bool
    private var shareButton:NSButton?
    private let previousPage:FlightHubPage
    private(set) var chosenPage:FlightHubPage = .atlas
    private var localAction:Result?
    private let rendering:String
    private let quality:FlightQuality.Controller?
    private let localOcean:Bool
    private let tileCache:LocalTileDiskCache?

    init(_ draft:FlightHubSettings,heavy:Bool,hasAlbum:Bool,rendering:String,tileCache:LocalTileDiskCache?=nil,quality:FlightQuality.Controller?=nil,localOcean:Bool=false,hasAtlas:Bool=false,hasHangar:Bool=false,hasShare:Bool=false,previousPage:FlightHubPage = .atlas) {
        self.previousPage=previousPage
        original=draft;self.heavy=heavy;self.hasAlbum=hasAlbum;self.rendering=rendering;self.tileCache=tileCache;self.quality=quality;self.localOcean=localOcean;self.hasAtlas=hasAtlas;self.hasHangar=hasHangar;self.hasShare=hasShare
        altitude=NSSlider(value:draft.altitude,minValue:4000,maxValue:12000,target:nil,action:nil)
        elevation=NSSlider(value:draft.sun.x,minValue:-12,maxValue:65,target:nil,action:nil)
        azimuth=NSSlider(value:draft.sun.y,minValue:0,maxValue:359,target:nil,action:nil)
        coverage=NSSlider(value:draft.coverage,minValue:0.05,maxValue:0.95,target:nil,action:nil)
        effects=NSSlider(value:draft.effects ?? 0.68,minValue:0,maxValue:1,target:nil,action:nil)
        music=NSSlider(value:draft.music ?? 0.55,minValue:0,maxValue:1,target:nil,action:nil)
        super.init()
    }

    private var selectedLanguage:String? {
        let index=language.indexOfSelectedItem-1
        return FlightLanguage.tags.indices.contains(index) ? FlightLanguage.tags[index] : nil
    }
    private var locale:String {FlightLanguage.choose(selectedLanguage,preferred:preferred)}
    private func t(_ id:String)->String {FlightLanguage.text(id,locale:locale)}
    private func label(_ key:String)->NSTextField {
        let field=NSTextField(labelWithString:t(key));labels.append((field,key));return field
    }
    private func choose(_ box:NSPopUpButton,_ messages:[String],_ selection:Int) {
        box.addItems(withTitles:messages.map(t));box.selectItem(at:selection);choices.append((box,messages))
    }
    private func toggle(_ box:NSButton,_ key:String,_ value:Bool) {
        box.title=t(key);box.state=value ? .on : .off;toggleLabels.append((box,key))
    }
    private func row(_ key:String,_ widget:NSView)->NSStackView {
        var fields=[label(key) as NSView,widget]
        if let slider=widget as? NSSlider {
            slider.setAccessibilityLabel(t(key))
            slider.target=self;slider.action=#selector(sliderChanged(_:))
            let amount=NSTextField(labelWithString:"")
            readouts.append((slider,amount));fields.append(amount)
        }
        let stack=NSStackView(views:fields)
        stack.orientation = .horizontal;stack.spacing=14
        return stack
    }
    private func tab(_ id:String,_ views:[NSView]) {
        let item=NSTabViewItem(identifier:id)
        item.label=t("tabs."+id)
        let column=NSStackView(views:views)
        column.orientation = .vertical;column.alignment = .leading;column.spacing=10
        let wrapper=NSView(frame:NSRect(x:0,y:0,width:490,height:300))
        column.translatesAutoresizingMaskIntoConstraints=false
        wrapper.addSubview(column)
        NSLayoutConstraint.activate([column.leadingAnchor.constraint(equalTo:wrapper.leadingAnchor,constant:16),
                                    column.topAnchor.constraint(equalTo:wrapper.topAnchor,constant:16)])
        item.view=wrapper;tabs.addTabViewItem(item)
    }
    @objc private func sliderChanged(_ sender:NSSlider) {
        if sender === elevation || sender === azimuth || sender === coverage {autoAtlasWeather.state = .off}
        showValues()
    }
    private func showValues() {
        let fmt=NumberFormatter();fmt.locale=Locale(identifier:locale);fmt.maximumFractionDigits=1
        for (slider,amount) in readouts {
            let value=slider.doubleValue
            let number:Double
            let unit:String
            if slider === altitude {number=(value/1000).rounded()*1000;unit=" m"}
            else if slider === elevation {number=(value*2).rounded()/2;unit="°"}
            else if slider === azimuth {number=value.rounded();unit="°"}
            else {number=(value*100).rounded();unit="%"}
            amount.stringValue=(slider === coverage && !coverage.isEnabled) ? t("sky.clear") :
                (fmt.string(from:NSNumber(value:number)) ?? String(number))+unit
        }
    }
    @objc private func changedLanguage(){
        language.item(at:0)?.title=t("language.system")
        box.messageText=t("menu.settings")
        box.buttons.first?.title=t("menu.return")
        atlasButton?.title=t("tabs.atlas");albumButton?.title=t("tabs.album");shareButton?.title=t("flyby.share")
        for (l,key) in labels {l.stringValue=t(key)}
        for (b,key) in toggleLabels {b.title=t(key)}
        for (p,keys) in choices {
            let selected=p.indexOfSelectedItem
            p.removeAllItems();p.addItems(withTitles:keys.map(t));p.selectItem(at:selected)
        }
        let index=rate.indexOfSelectedItem,number=NumberFormatter()
        number.locale=Locale(identifier:locale);number.maximumFractionDigits=2
        rate.removeAllItems()
        rate.addItems(withTitles:FlightPlaybackRate.options.map {(number.string(from:NSNumber(value:$0)) ?? String($0))+"×"})
        rate.selectItem(at:index>=0 ? index : (FlightPlaybackRate.options.firstIndex(of:original.rate) ?? 2))
        if let quality, original.flight.quality == .auto {
            qualityMenu.item(at:0)?.title=t("quality.auto")+" · "+t("quality."+quality.level.rawValue)
        }
        flashes.item(at:0)?.title="System Reduce Motion"
        flashes.item(at:2)?.title="Full lightning effects"
        for item in tabs.tabViewItems {
            if let id=item.identifier as? String {item.label=t("tabs."+id)}
        }
        showValues()
    }
    @objc private func changedDaylight(){
        let i=daylight.indexOfSelectedItem
        guard Daylight.allCases.indices.contains(i) else {return}
        let values=Daylight.allCases[i].anglesDegrees
        elevation.doubleValue=values.x;azimuth.doubleValue=values.y;autoAtlasWeather.state = .off;showValues()
    }
    @objc private func changedWeather(){
        autoAtlasWeather.state = .off;updateCoverageAvailability()
    }
    private func updateCoverageAvailability(){
        coverage.isEnabled=weather.indexOfSelectedItem != 0;showValues()
    }
    @objc private func manageCache(){
        guard let tileCache else {return}
        Task { @MainActor in await TileCachePanel.open(tileCache) }
    }
    private func localTab(_ page:FlightHubPage, action:Selector) {
        let button=NSButton(title:t("tabs."+page.rawValue),target:self,action:action)
        button.bezelStyle = .rounded
        tab(page.rawValue,[button])
    }
    @objc private func openAtlas(){localAction = .atlas;NSApp.stopModal()}
    @objc private func openHangar(){localAction = .hangar;NSApp.stopModal()}
    @objc private func openAlbum(){localAction = .album;NSApp.stopModal()}

    func run()->Result {
        language.addItems(withTitles:["System"]+FlightLanguage.names)
        language.selectItem(at:original.flight.language.flatMap {FlightLanguage.tags.firstIndex(of:$0)}.map {$0+1} ?? 0)
        language.target=self;language.action=#selector(changedLanguage)
        box.messageText=t("menu.settings")
        box.addButton(withTitle:t("menu.return"))
        box.addButton(withTitle:"Cancel")
        if hasShare {shareButton=box.addButton(withTitle:t("flyby.share"))}
        let mode=FlightHandling.Response.allCases
        choose(trim,mode.map {"response."+$0.rawValue},mode.firstIndex(of:original.flight.turnResponse) ?? 1)
        let flapsValues=[0.0,0.5,1.0]
        choose(flaps,["flaps.up","flaps.half","flaps.full"],flapsValues.firstIndex(of:original.flaps) ?? 0)
        choose(camera,["camera.chase","camera.cockpit",heavy ? "camera.window" : "camera.wing","camera.airToAir",
                       "camera.valley","camera.survey","camera.formation"],original.camera.rawValue-1)
        toggle(autopilot,"flight.auto",original.autopilot)
        toggle(level,"flight.level",original.flight.autoLevel)
        toggle(hud,"flight.hud",original.hud)
        choose(weather,FlightHubSettings.weather.map {"weather."+$0.rawValue},FlightHubSettings.weather.firstIndex(of:original.weather) ?? 0)
        weather.target=self;weather.action=#selector(changedWeather);updateCoverageAvailability()
        choose(daylight,Daylight.allCases.map {"time."+$0.rawValue},Daylight.allCases.firstIndex(of:original.daylight) ?? 0)
        daylight.target=self;daylight.action=#selector(changedDaylight)
        choose(flashes,["language.system","sky.reduce","sky.soften"],original.flight.reduceFlashes.map {$0 ? 1 : 2} ?? 0)
        // The third selection explicitly retains full lightning rather than softening it.
        flashes.item(at:2)?.title="Full lightning effects"
        for slider in [altitude,elevation,azimuth,coverage,effects,music] {
            slider.widthAnchor.constraint(equalToConstant:230).isActive=true
        }
        if hasAtlas {localTab(.atlas,action:#selector(openAtlas))}
        if hasHangar {localTab(.hangar,action:#selector(openHangar))}
        tab("flight",[autopilot,row("flight.response",trim),level,row("flight.flaps",flaps),
                      row("flight.selected",altitude),row("flight.rate",rate),row("flight.camera",camera)])
        toggle(autoAtlasWeather,"sky.lighting",original.atlasWeather)
        autoAtlasWeather.toolTip=t("sky.onArrival")
        tab("conditions",[row("sky.weather",weather),autoAtlasWeather,row("sky.time",daylight),row("sky.elevation",elevation),
                           row("sky.direction",azimuth),row("sky.cover",coverage),row("sky.reduce",flashes)])
        if original.effects != nil {tab("audio",[row("radio.effects",effects),row("radio.music",music)])}
        toggle(aircraft,"layers.aircraft",original.layers.aircraft)
        toggle(clouds,"layers.clouds",original.layers.clouds)
        toggle(terrain,"layers.terrain",original.layers.terrain)
        toggle(weatherFx,"layers.weatherFx",original.layers.weatherEffects)
        var renderingControls:[NSView]=[hud,row("graphics.rendering",NSTextField(labelWithString:rendering)),
                                        label("graphics.layers"),aircraft,clouds,terrain,weatherFx]
        if tileCache != nil {renderingControls.append(NSButton(title:"Map cache…",target:self,action:#selector(manageCache)))}
        if localOcean {toggle(ocean,"layers.ocean",original.layers.ocean);renderingControls.append(ocean)}
        if let quality {
            let options=FlightQuality.Preference.allCases,active=original.flight.quality ?? .balanced
            choose(qualityMenu,options.map {"quality."+$0.rawValue},options.firstIndex(of:active) ?? 2)
            renderingControls.insert(row("graphics.title",qualityMenu),at:1)
            if let ms=quality.measured {
                renderingControls.insert(row("graphics.frame",NSTextField(labelWithString:String(format:"%.1f ms",ms))),at:2)
            }
        }
        tab("graphics",renderingControls)
        if hasAlbum {localTab(.album,action:#selector(openAlbum))}
        tabs.widthAnchor.constraint(equalToConstant:520).isActive=true
        tabs.heightAnchor.constraint(equalToConstant:360).isActive=true
        let outer=NSStackView(views:[row("language.title",language),tabs])
        outer.orientation = .vertical;outer.alignment = .leading;outer.spacing=10
        outer.frame.size=outer.fittingSize;box.accessoryView=outer;changedLanguage()
        let pages=FlightHubPage.available(atlas:hasAtlas,hangar:hasHangar,audio:original.effects != nil,album:hasAlbum)
        let opening=FlightHubPage.opening(previous:previousPage,available:pages)
        if let index=pages.firstIndex(of:opening) {tabs.selectTabViewItem(at:index)}
        box.window.initialFirstResponder=tabs
        let result=box.runModal()
        let slot=tabs.selectedTabViewItem.map {tabs.indexOfTabViewItem($0)}
        chosenPage=slot.flatMap {pages.indices.contains($0) ? pages[$0] : nil} ?? opening
        if let localAction {return localAction}
        if let shareButton,let slot=box.buttons.firstIndex(where:{$0 === shareButton}),
           result.rawValue==NSApplication.ModalResponse.alertFirstButtonReturn.rawValue+slot {return .share}
        guard result == .alertFirstButtonReturn,
              let mode=mode[safe:trim.indexOfSelectedItem],let wing=flapsValues[safe:flaps.indexOfSelectedItem],
              let camera=FlightCameraMode(rawValue:camera.indexOfSelectedItem+1),
              let weather=FlightHubSettings.weather[safe:weather.indexOfSelectedItem],
              let day=Daylight.allCases[safe:daylight.indexOfSelectedItem] else {return .cancel}
        var next=original
        let soft:Bool?=flashes.indexOfSelectedItem==0 ? nil : flashes.indexOfSelectedItem==1
        next.flight=FlightHandling(turnResponse:mode,autoLevel:level.state == .on,reduceFlashes:soft,
                                   language:selectedLanguage,quality:original.flight.quality)
        if quality != nil,let option=FlightQuality.Preference.allCases[safe:qualityMenu.indexOfSelectedItem],
           option != (original.flight.quality ?? .balanced) {next.flight.quality=option}
        if let speed=FlightPlaybackRate.options[safe:rate.indexOfSelectedItem] {next.rate=speed}
        next.autopilot=autopilot.state == .on;next.flaps=wing
        if altitude.doubleValue != original.altitude {next.altitude=min(12000,max(4000,(altitude.doubleValue/1000).rounded()*1000))}
        next.camera=camera;next.weather=weather;next.daylight=day
        next.atlasWeather=autoAtlasWeather.state == .on
        if elevation.doubleValue != original.sun.x || azimuth.doubleValue != min(359,original.sun.y) {
            let el=elevation.doubleValue==original.sun.x ? original.sun.x : (elevation.doubleValue*2).rounded()/2
            let az=azimuth.doubleValue==min(359,original.sun.y) ? original.sun.y : azimuth.doubleValue.rounded()
            next.setSun(elevation:el,azimuth:az)
        }
        if coverage.doubleValue != original.coverage {next.coverage=min(0.95,max(0.05,(coverage.doubleValue*100).rounded()/100))}
        next.hud=hud.state == .on
        next.layers.aircraft=aircraft.state == .on;next.layers.clouds=clouds.state == .on
        next.layers.terrain=terrain.state == .on;next.layers.weatherEffects=weatherFx.state == .on
        if localOcean {next.layers.ocean=ocean.state == .on}
        if original.effects != nil {next.effects=effects.doubleValue;next.music=music.doubleValue}
        return .apply(next)
    }
}
private extension Array {
    subscript(safe index:Int)->Element? {indices.contains(index) ? self[index] : nil}
}
#endif
