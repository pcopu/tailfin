#if os(macOS)
import AppKit
import TailfinCore

/// Scope flight-menu shortcuts to this view. Text editing, sheets and every
/// other window keep their own shortcuts; the flight's altitude keys are untouched.
@MainActor private final class FlightMenuTabs:NSTabView {
    var photograph:(()->Void)?
    override func performKeyEquivalent(with event:NSEvent)->Bool {
        guard event.type == .keyDown,!event.isARepeat,
              event.modifierFlags.intersection([.command,.control,.option]).isEmpty,
              !(window?.firstResponder is NSTextView) else {return super.performKeyEquivalent(with:event)}
        if event.keyCode==40,!event.modifierFlags.contains(.shift),let photograph {
            photograph()
            return true
        }
        if event.keyCode==30 || event.keyCode==33,let item=selectedTabViewItem,
           let next=FlightHubPage.adjacentIndex(current:indexOfTabViewItem(item),count:numberOfTabViewItems,
                                                forward:event.keyCode==30) {
            selectTabViewItem(at:next)
            window?.makeFirstResponder(self)
            return true
        }
        return super.performKeyEquivalent(with:event)
    }
}

/// The subset of upstream Flight Menu controls backed by the native flight.
@MainActor final class NativeFlightHub:NSObject {
    enum Action { case resume,album,atlas,hangar,share,photograph }
    enum LiveFlight {
        case autopilot(Bool),flaps(Double),altitude(Double),rate(Double),camera(FlightCameraMode),hud(Bool)
        case handling(FlightHandling.ControlEdit),effects(Double),music(Double)
    }
    private static let flapsValues=[0.0,0.5,1.0]
    struct Result {
        let settings:FlightHubSettings
        let action:Action
    }
    struct Presentation {
        let settings:FlightHubSettings
        let instruments:FlightHUD
        let place:String?
        let terrainFloor:Double
    }
    private let box=NSAlert(),tabs=FlightMenuTabs(),language=NSPopUpButton(frame:.zero,pullsDown:false)
    private let trim=NSPopUpButton(frame:.zero,pullsDown:false),flaps=NSPopUpButton(frame:.zero,pullsDown:false)
    private let rate=NSPopUpButton(frame:.zero,pullsDown:false)
    private let camera=NSPopUpButton(frame:.zero,pullsDown:false),weather=NSPopUpButton(frame:.zero,pullsDown:false)
    private let daylight=NSPopUpButton(frame:.zero,pullsDown:false),flashes=NSPopUpButton(frame:.zero,pullsDown:false)
    private let autoAtlasWeather=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let autopilot=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let level=NSButton(checkboxWithTitle:"",target:nil,action:nil),hud=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let qualityMenu=NSPopUpButton(frame:.zero,pullsDown:false)
    private let stations=NSPopUpButton(frame:.zero,pullsDown:false)
    private let radioReading=NSTextField(labelWithString:"")
    private var radioMuteButton:NSButton?,radioRetryButton:NSButton?,radioStopButton:NSButton?
    private var radioSnapshot:CabinRadio.MenuSnapshot?
    private let aircraft=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let clouds=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let terrain=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let ocean=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private let weatherFx=NSButton(checkboxWithTitle:"",target:nil,action:nil)
    private var widgetLabels:[(NSView,String)]=[]
    private var labels:[(NSTextField,String)]=[],choices:[(NSPopUpButton,[String])]=[]
    private var toggleLabels:[(NSButton,String)]=[]
    private var readouts:[(NSSlider,NSTextField)]=[]
    private var summary=""
    private let altitude,elevation,azimuth,coverage,effects,music:NSSlider
    private let preferred=Locale.preferredLanguages
    private let original:FlightHubSettings
    private let heavy:Bool
    private let hasAlbum,hasAtlas,hasHangar,hasShare:Bool
    private var shareButton:NSButton?
    private let previousPage:FlightHubPage
    private(set) var chosenPage:FlightHubPage = .atlas
    private var localAction:Action?
    private let wasPaused:Bool
    private var instruments:FlightHUD
    private var place:String?
    private var terrainFloor:Double
    private let rendering:String
    private var quality:FlightQuality.Controller?
    private var qualityMode:FlightQuality.Preference?
    private var qualityReading:NSTextField?
    private let localOcean:Bool
    private let sceneryCredits:String?
    private let tileCache:LocalTileDiskCache?
    private let library:FlightLibraryStorage
    private let onConditions:(FlightConditions.Action)->FlightConditions
    private let onReducedFlashes:(Bool?)->Void
    private let onLayerVisibility:(FlightLayers.Layer,Bool)->Void
    private let onQuality:(FlightQuality.Preference)->FlightQuality.Controller
    private let onFlightControl:(LiveFlight)->Void
    private let onReset:()->Presentation
    private let onRadio:(CabinRadio.MenuAction?)->CabinRadio.MenuSnapshot?
    private var measuring=false

    init(_ initial:Presentation,library:FlightLibraryStorage,wasPaused:Bool,heavy:Bool,hasAlbum:Bool,rendering:String,tileCache:LocalTileDiskCache?=nil,quality:FlightQuality.Controller?=nil,localOcean:Bool=false,sceneryCredits:String?=nil,hasAtlas:Bool=false,hasHangar:Bool=false,hasShare:Bool=false,previousPage:FlightHubPage = .atlas,onConditions:@escaping (FlightConditions.Action)->FlightConditions,onReducedFlashes:@escaping (Bool?)->Void,onLayerVisibility:@escaping (FlightLayers.Layer,Bool)->Void,onQuality:@escaping (FlightQuality.Preference)->FlightQuality.Controller,onFlightControl:@escaping (LiveFlight)->Void,onReset:@escaping ()->Presentation,onRadio:@escaping (CabinRadio.MenuAction?)->CabinRadio.MenuSnapshot?) {
        self.onConditions=onConditions;self.onReducedFlashes=onReducedFlashes;self.onLayerVisibility=onLayerVisibility;self.onQuality=onQuality;self.onFlightControl=onFlightControl;self.onReset=onReset;self.onRadio=onRadio
        let draft=initial.settings
        qualityMode=draft.flight.quality
        self.library=library;self.wasPaused=wasPaused;self.previousPage=previousPage;self.instruments=initial.instruments;self.place=initial.place;self.terrainFloor=initial.terrainFloor
        original=draft;self.heavy=heavy;self.hasAlbum=hasAlbum;self.rendering=rendering;self.tileCache=tileCache;self.quality=quality;self.localOcean=localOcean;self.sceneryCredits=sceneryCredits;self.hasAtlas=hasAtlas;self.hasHangar=hasHangar;self.hasShare=hasShare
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
        widgetLabels.append((widget,key))
        if let slider=widget as? NSSlider {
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
        if sender === elevation {changeConditions(.elevation(sender.doubleValue))}
        else if sender === azimuth {changeConditions(.direction(sender.doubleValue))}
        else if sender === coverage {changeConditions(.coverage(sender.doubleValue))}
        else if sender === altitude {
            let selected=Altitude.target(selected:sender.doubleValue,terrainPeak:0).selected
            sender.doubleValue=selected
            onFlightControl(.altitude(selected));showValues()
        } else if sender === effects {onFlightControl(.effects(sender.doubleValue));showValues()}
        else if sender === music {onFlightControl(.music(sender.doubleValue));showValues()}
        else {showValues()}
    }
    @objc private func selectRadio(){
        guard let station=CabinRadio.Station.allCases[safe:stations.indexOfSelectedItem] else {return}
        updateRadio(.choose(station))
    }
    @objc private func nextRadio(){updateRadio(.next)}
    @objc private func stopRadio(){updateRadio(.stop)}
    @objc private func toggleRadioMute(){updateRadio(.toggleMute)}
    @objc private func retryRadio(){updateRadio(.retry)}
    private func updateRadio(_ action:CabinRadio.MenuAction?=nil){
        let latest=onRadio(action)
        if latest != radioSnapshot {radioSnapshot=latest;showRadio()}
    }
    private func showRadio(){
        guard let current=radioSnapshot else {return}
        stations.item(at:0)?.title=t("radio.off")
        if let index=CabinRadio.Station.allCases.firstIndex(of:current.station) {stations.selectItem(at:index)}
        radioReading.stringValue=t(current.statusKey)
        radioMuteButton?.title=t(current.muted ? "radio.unmute":"radio.mute")
        radioStopButton?.isHidden=current.station == .off
        radioRetryButton?.title=t(current.retryKey ?? "radio.retry")
        radioRetryButton?.isHidden=current.retryKey == nil
    }
    @objc private func resetLiveFlight(){
        let reset=onReset()
        instruments=reset.instruments;place=reset.place;terrainFloor=reset.terrainFloor
        let latest=reset.settings
        autopilot.state=latest.autopilot ? .on : .off
        flaps.selectItem(at:Self.flapsValues.firstIndex(of:latest.flaps) ?? 0)
        altitude.doubleValue=latest.altitude
        rate.selectItem(at:FlightPlaybackRate.options.firstIndex(of:latest.rate) ?? 2)
        camera.selectItem(at:latest.camera.rawValue-1)
        hud.state=latest.hud ? .on : .off
        if let value=latest.effects {effects.doubleValue=value}
        if let value=latest.music {music.doubleValue=value}
        displayConditions(.init(weather:latest.weather,sun:latest.sun,coverage:latest.coverage,automatic:latest.atlasWeather))
        changedLanguage();updateRadio()
    }
    @objc private func changedFlightControl(_ sender:NSControl) {
        if sender === trim,let mode=FlightHandling.Response.allCases[safe:trim.indexOfSelectedItem] {
            onFlightControl(.handling(.response(mode)))
        } else if sender === level {onFlightControl(.handling(.autoLevel(level.state == .on)))}
        else if sender === autopilot {onFlightControl(.autopilot(autopilot.state == .on))}
        else if sender === hud {onFlightControl(.hud(hud.state == .on))}
        else if sender === flaps,let value=Self.flapsValues[safe:flaps.indexOfSelectedItem] {onFlightControl(.flaps(value))}
        else if sender === rate,let value=FlightPlaybackRate.options[safe:rate.indexOfSelectedItem] {onFlightControl(.rate(value))}
        else if sender === camera,let value=FlightCameraMode(rawValue:camera.indexOfSelectedItem+1) {onFlightControl(.camera(value))}
    }
    private func showValues() {
        let fmt=NumberFormatter();fmt.locale=Locale(identifier:locale);fmt.maximumFractionDigits=1
        var message=summary
        let selected=altitude.doubleValue==original.altitude ? original.altitude : (altitude.doubleValue/1000).rounded()*1000
        if terrainFloor > selected {
            let minimum=terrainFloor.formatted(.number.locale(Locale(identifier:locale)))+" m"
            message+="\n"+t("flight.clearance").replacingOccurrences(of:"{{height}}",with:minimum)
        }
        box.informativeText=message
        for (slider,amount) in readouts {
            let value=slider.doubleValue
            let number:Double
            let unit:String
            if slider === altitude {number=selected;unit=" m"}
            else if slider === elevation {number=(value*2).rounded()/2;unit="°"}
            else if slider === azimuth {number=value.rounded();unit="°"}
            else {number=(value*100).rounded();unit="%"}
            amount.stringValue=(slider === coverage && !coverage.isEnabled) ? t("sky.clear") :
                (fmt.string(from:NSNumber(value:number)) ?? String(number))+unit
            slider.setAccessibilityValueDescription(amount.stringValue)
        }
    }
    @objc private func changedLanguage(){
        language.item(at:0)?.title=t("language.system")
        box.messageText=t("menu.settings")
        box.buttons.first?.title=t(wasPaused ? "menu.return":"menu.resume")
        if box.buttons.count>1 {box.buttons[1].title=t("studio.cancel")}
        autoAtlasWeather.toolTip=t("sky.onArrival")
        let model=heavy ? "Airbus A350-1000" : "Cirrus SR22T G7"
        let location=place.map {$0+" · "} ?? ""
        let meters=instruments.altitude.formatted(.number.locale(Locale(identifier:locale)))
        summary=location+model+"\n"+t("flight.speed")+" "+String(instruments.tas)+" kt · " +
            t("flight.heading")+" "+instruments.heading+"° · "+t("flight.altitude")+" "+meters+" m"
        shareButton?.title=t("flyby.share")
        for (l,key) in labels {l.stringValue=t(key)}
        for (b,key) in toggleLabels {b.title=t(key)}
        for (widget,key) in widgetLabels {widget.setAccessibilityLabel(t(key))}
        tabs.setAccessibilityLabel(t("menu.settings"))
        for (p,keys) in choices {
            let selected=p.indexOfSelectedItem
            p.removeAllItems();p.addItems(withTitles:keys.map(t))
            if selected >= 0 {p.selectItem(at:selected)} else {p.select(nil)}
        }
        let index=rate.indexOfSelectedItem,number=NumberFormatter()
        number.locale=Locale(identifier:locale);number.maximumFractionDigits=2
        rate.removeAllItems()
        rate.addItems(withTitles:FlightPlaybackRate.options.map {(number.string(from:NSNumber(value:$0)) ?? String($0))+"×"})
        rate.selectItem(at:index>=0 ? index : (FlightPlaybackRate.options.firstIndex(of:original.rate) ?? 2))
        showQuality();showRadio()
        flashes.item(at:0)?.title="System Reduce Motion"
        flashes.item(at:2)?.title="Full lightning effects"
        for item in tabs.tabViewItems {
            if let id=item.identifier as? String {
                item.label=t("compact."+id)
                item.view?.toolTip=t("tabs."+id)
            }
        }
        showValues()
    }
    @objc private func changedQuality(){
        guard quality != nil,let next=FlightQuality.Preference.allCases[safe:qualityMenu.indexOfSelectedItem] else {return}
        quality=onQuality(next)
        qualityMode=next
        showQuality()
    }
    private func showQuality(){
        guard let quality else {return}
        qualityMenu.item(at:0)?.title=t("quality.auto")+(qualityMode == .auto ? " · "+t("quality."+quality.level.rawValue):"")
        let ms=quality.measured.map {$0.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier:locale)))+" ms"}
        qualityReading?.stringValue=ms ?? t("graphics.sampling")
    }
    @objc private func changedLayer(_ button:NSButton) {
        let layer:FlightLayers.Layer
        if button === aircraft {layer = .aircraft}
        else if button === clouds {layer = .clouds}
        else if button === terrain {layer = .terrain}
        else if button === ocean && localOcean {layer = .ocean}
        else if button === weatherFx {layer = .weatherEffects}
        else {return}
        onLayerVisibility(layer,button.state == .on)
    }
    @objc private func changedDaylight(){
        let i=daylight.indexOfSelectedItem
        guard Daylight.allCases.indices.contains(i) else {return}
        changeConditions(.preset(Daylight.allCases[i]))
    }
    @objc private func changedWeather(){
        guard let chosen=FlightHubSettings.weather[safe:weather.indexOfSelectedItem] else {return}
        changeConditions(.weather(chosen))
    }
    @objc private func changedReducedFlashes(){
        switch flashes.indexOfSelectedItem {
        case 0:onReducedFlashes(nil)
        case 1:onReducedFlashes(true)
        case 2:onReducedFlashes(false)
        default:break
        }
    }
    @objc private func changedAutomatic(){
        changeConditions(.automaticallyOnArrival(autoAtlasWeather.state == .on))
    }
    private func changeConditions(_ action:FlightConditions.Action) {
        displayConditions(onConditions(action))
    }
    private func displayConditions(_ current:FlightConditions) {
        if let i=FlightHubSettings.weather.firstIndex(of:current.weather) {weather.selectItem(at:i)}
        if let preset=current.selectedPreset,let i=Daylight.allCases.firstIndex(of:preset) {daylight.selectItem(at:i)}
        else {daylight.select(nil)}
        elevation.doubleValue=current.sun.x;azimuth.doubleValue=current.sun.y
        coverage.doubleValue=current.coverage;coverage.isEnabled=current.canSetCoverage
        autoAtlasWeather.state=current.automatic ? .on : .off
        showValues()
    }
    @objc private func showSceneryCredits(){
        guard let sceneryCredits else {return}
        let credits=NSAlert()
        credits.messageText="Scenery credits"
        credits.addButton(withTitle:t("menu.return"))
        let scroll=NSScrollView(frame:NSRect(x:0,y:0,width:480,height:220))
        scroll.hasVerticalScroller=true
        let text=NSTextView(frame:scroll.bounds)
        text.isEditable=false;text.isRichText=false;text.isAutomaticLinkDetectionEnabled=false
        text.string=sceneryCredits
        text.isVerticallyResizable=true;text.autoresizingMask=[.width]
        text.maxSize=NSSize(width:scroll.contentSize.width,height:CGFloat.greatestFiniteMagnitude)
        text.textContainer?.containerSize=text.maxSize
        text.textContainer?.widthTracksTextView=true
        text.textContainerInset=NSSize(width:8,height:8)
        scroll.documentView=text
        credits.accessoryView=scroll
        _=credits.runModal()
    }
    @objc private func manageStorage(){
        guard !measuring else {return}
        measuring=true
        Task { @MainActor [weak self] in
            guard let self else {return}
            defer {self.measuring=false}
            let open=await FlightStoragePanel.open(self.library,cache:self.tileCache,locale:self.locale,over:self.box.window)
            if open,NSApp.modalWindow === self.box.window,self.hasAlbum {
                if let item=self.tabs.tabViewItems.first(where:{($0.identifier as? String)=="album"}) {
                    self.tabs.selectTabViewItem(item)
                }
                self.openAlbum()
            }
        }
    }
    private func button(_ key:String,action:Selector)->NSButton {
        let b=NSButton(title:t(key),target:self,action:action)
        b.bezelStyle = .rounded
        toggleLabels.append((b,key))
        return b
    }
    private func localTab(_ page:FlightHubPage, action:Selector) {
        tab(page.rawValue,[button("tabs."+page.rawValue,action:action)])
    }
    @objc private func openKeyboard() {
        FlightShortcutSheet.present(locale:locale,audio:original.effects != nil,album:hasAlbum,share:hasShare)
    }
    @objc private func takePhoto(){localAction = .photograph;NSApp.stopModal()}
    @objc private func openAtlas(){localAction = .atlas;NSApp.stopModal()}
    @objc private func openHangar(){localAction = .hangar;NSApp.stopModal()}
    @objc private func openAlbum(){localAction = .album;NSApp.stopModal()}

    func run()->Result? {
        language.addItems(withTitles:["System"]+FlightLanguage.names)
        language.selectItem(at:original.flight.language.flatMap {FlightLanguage.tags.firstIndex(of:$0)}.map {$0+1} ?? 0)
        language.target=self;language.action=#selector(changedLanguage)
        box.messageText=t("menu.settings")
        box.addButton(withTitle:t(wasPaused ? "menu.return":"menu.resume"))
        box.addButton(withTitle:t("studio.cancel")).keyEquivalent="\u{1b}"
        if hasShare {shareButton=box.addButton(withTitle:t("flyby.share"))}
        let mode=FlightHandling.Response.allCases
        choose(trim,mode.map {"response."+$0.rawValue},mode.firstIndex(of:original.flight.turnResponse) ?? 1)
        choose(flaps,["flaps.up","flaps.half","flaps.full"],Self.flapsValues.firstIndex(of:original.flaps) ?? 0)
        choose(camera,["camera.chase","camera.cockpit",heavy ? "camera.window" : "camera.wing","camera.airToAir",
                       "camera.valley","camera.survey","camera.formation"],original.camera.rawValue-1)
        toggle(autopilot,"flight.auto",original.autopilot)
        toggle(level,"flight.level",original.flight.autoLevel)
        toggle(hud,"flight.hud",original.hud)
        let liveControls:[NSControl]=[autopilot,hud,flaps,rate,camera,trim,level]
        for control in liveControls {
            control.target=self;control.action=#selector(changedFlightControl(_:))
        }
        altitude.isContinuous=true
        choose(weather,FlightHubSettings.weather.map {"weather."+$0.rawValue},FlightHubSettings.weather.firstIndex(of:original.weather) ?? 0)
        weather.target=self;weather.action=#selector(changedWeather)
        choose(daylight,Daylight.allCases.map {"time."+$0.rawValue},Daylight.allCases.firstIndex(of:original.daylight) ?? 0)
        daylight.target=self;daylight.action=#selector(changedDaylight)
        choose(flashes,["language.system","sky.reduce","sky.soften"],original.flight.reduceFlashes.map {$0 ? 1 : 2} ?? 0)
        flashes.target=self;flashes.action=#selector(changedReducedFlashes)
        // The third selection explicitly retains full lightning rather than softening it.
        flashes.item(at:2)?.title="Full lightning effects"
        for slider in [altitude,elevation,azimuth,coverage,effects,music] {
            slider.widthAnchor.constraint(equalToConstant:230).isActive=true
        }
        if hasAtlas {localTab(.atlas,action:#selector(openAtlas))}
        if hasHangar {localTab(.hangar,action:#selector(openHangar))}
        tab("flight",[autopilot,row("flight.response",trim),level,row("flight.flaps",flaps),
                      row("flight.selected",altitude),row("flight.rate",rate),row("flight.camera",camera),
                      NSStackView(views:[button("keys.title",action:#selector(openKeyboard)),
                                         button("flight.reset",action:#selector(resetLiveFlight))])])
        toggle(autoAtlasWeather,"sky.lighting",original.atlasWeather)
        autoAtlasWeather.toolTip=t("sky.onArrival")
        autoAtlasWeather.target=self;autoAtlasWeather.action=#selector(changedAutomatic)
        for slider in [elevation,azimuth,coverage] {slider.isContinuous=true}
        displayConditions(FlightConditions(weather:original.weather,sun:original.sun,coverage:original.coverage,automatic:original.atlasWeather))
        tab("conditions",[row("sky.weather",weather),autoAtlasWeather,row("sky.time",daylight),row("sky.elevation",elevation),
                           row("sky.direction",azimuth),row("sky.cover",coverage),row("sky.reduce",flashes)])
        if original.effects != nil {
            effects.isContinuous=true;music.isContinuous=true
            stations.addItems(withTitles:CabinRadio.Station.allCases.map {$0.metadata.label})
            stations.target=self;stations.action=#selector(selectRadio)
            let stop=button("radio.stop",action:#selector(stopRadio))
            let mute=button("radio.mute",action:#selector(toggleRadioMute))
            let retry=button("radio.retry",action:#selector(retryRadio))
            radioStopButton=stop;radioMuteButton=mute;radioRetryButton=retry
            tab("audio",[row("radio.stations",stations),radioReading,
                         NSStackView(views:[stop,button("radio.next",action:#selector(nextRadio)),mute]),
                         row("radio.effects",effects),row("radio.music",music),retry])
            updateRadio()
        }
        toggle(aircraft,"layers.aircraft",original.layers.aircraft)
        toggle(clouds,"layers.clouds",original.layers.clouds)
        toggle(terrain,"layers.terrain",original.layers.terrain)
        toggle(weatherFx,"layers.weatherFx",original.layers.weatherEffects)
        var renderingControls:[NSView]=[hud,row("graphics.rendering",NSTextField(labelWithString:rendering)),
                                        label("graphics.layers"),aircraft,clouds,terrain,weatherFx]
        if localOcean {toggle(ocean,"layers.ocean",original.layers.ocean);renderingControls.append(ocean)}
        for button in [aircraft,clouds,terrain,ocean,weatherFx] {
            button.target=self;button.action=#selector(changedLayer(_:))
        }
        if quality != nil {
            let options=FlightQuality.Preference.allCases,active=qualityMode ?? .balanced
            choose(qualityMenu,options.map {"quality."+$0.rawValue},options.firstIndex(of:active) ?? 2)
            qualityMenu.target=self;qualityMenu.action=#selector(changedQuality)
            renderingControls.insert(row("graphics.title",qualityMenu),at:1)
            let reading=NSTextField(labelWithString:"")
            qualityReading=reading
            renderingControls.insert(row("graphics.frame",reading),at:2)
            showQuality()
        }
        tab("graphics",renderingControls)
        if hasAlbum {localTab(.album,action:#selector(openAlbum))}
        tabs.widthAnchor.constraint(equalToConstant:620).isActive=true
        tabs.heightAnchor.constraint(equalToConstant:360).isActive=true
        var top:[NSView]=[row("language.title",language)]
        if tileCache != nil || library.configured {top.append(button("space.title",action:#selector(manageStorage)))}
        if hasAlbum {
            let photo=button("menu.photograph",action:#selector(takePhoto))
            photo.toolTip="K"
            top.append(photo)
            tabs.photograph={ [weak self] in self?.takePhoto() }
        }
        let header=NSStackView(views:top)
        header.orientation = .horizontal;header.spacing=12
        var panes:[NSView]=[header,tabs]
        if sceneryCredits != nil {
            let source=NSButton(title:"Scenery credits",target:self,action:#selector(showSceneryCredits))
            panes.append(source)
        }
        let outer=NSStackView(views:panes)
        outer.orientation = .vertical;outer.alignment = .leading;outer.spacing=10
        changedLanguage()
        outer.frame.size=outer.fittingSize;box.accessoryView=outer
        let pages=FlightHubPage.available(atlas:hasAtlas,hangar:hasHangar,audio:original.effects != nil,album:hasAlbum)
        let opening=FlightHubPage.opening(previous:previousPage,available:pages)
        if let index=pages.firstIndex(of:opening) {tabs.selectTabViewItem(at:index)}
        box.window.initialFirstResponder=tabs
        let radioStatusTimer:Timer?
        if original.effects != nil {
            let timer=Timer(timeInterval:0.25,repeats:true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self,NSApp.modalWindow === self.box.window,
                          (self.tabs.selectedTabViewItem?.identifier as? String)=="audio" else {return}
                    self.updateRadio()
                }
            }
            RunLoop.main.add(timer,forMode:.modalPanel)
            radioStatusTimer=timer
        } else {radioStatusTimer=nil}
        let result=box.runModal()
        radioStatusTimer?.invalidate()
        let slot=tabs.selectedTabViewItem.map {tabs.indexOfTabViewItem($0)}
        chosenPage=slot.flatMap {pages.indices.contains($0) ? pages[$0] : nil} ?? opening
        // Opening a second panel still commits the unrelated draft choices.
        // Conditions and layer controls already operated on the live scene.
        let action:Action
        if let localAction {action=localAction}
        else if let shareButton,let slot=box.buttons.firstIndex(where:{$0 === shareButton}),
                result.rawValue==NSApplication.ModalResponse.alertFirstButtonReturn.rawValue+slot {action = .share}
        else if result == .alertFirstButtonReturn {action = .resume}
        else {return nil}
        var next=original
        // The already-used live controls are not replayed on dismissal.
        next.flight.language=selectedLanguage
        return Result(settings:next,action:action)
    }
}
private extension Array {
    subscript(safe index:Int)->Element? {indices.contains(index) ? self[index] : nil}
}
#endif
