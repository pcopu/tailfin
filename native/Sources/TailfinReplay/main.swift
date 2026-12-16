import Foundation
import TailfinCore

let times: [Double] = [-1, 0, 0.001, 0.016, 0.2, 0.21, 1, 17, 90]
let phases: [Double] = [-3, 0, 0.25, 3.14, 1000]
let climbs: [Double] = [-300, -220, -1, 0, 1, 240, 400]
let values = times.map(Atmosphere.flightTimeStep)
    + times.flatMap { t in phases.map { Atmosphere.turbulence(seconds: t, phase: $0) } }
    + climbs.map(Atmosphere.climbThrottleOffset)
    + Weather.allCases.map(\.turbulenceScale)
if CommandLine.arguments.contains("--showcase-export-policy") {
    var policy=try ShowcaseExportPolicy(fps:60,frames:180,width:1920,height:1080)
    func rejecting(_ operation:() throws ->Void)throws {
        do {try operation()} catch {return}
        throw ShowcaseExportPolicy.Issue.sequence
    }
    try rejecting { _=try ShowcaseExportPolicy(fps:60,frames:180,width:1919,height:1080) }
    try rejecting {try policy.finish(verifiedFrames:180)}
    try rejecting {try policy.reserve(frame:1,width:1920,height:1080)}
    try rejecting {try policy.reserve(frame:0,width:1920,height:1079)}
    try rejecting {try policy.append(frame:0,bytes:policy.byteCount)}
    for i in 0..<180 {
        try policy.reserve(frame:i,width:1920,height:1080)
        try rejecting {try policy.reserve(frame:i,width:1920,height:1080)}
        try rejecting {try policy.append(frame:i,bytes:policy.byteCount-1)}
        try rejecting {try policy.append(frame:i+1,bytes:policy.byteCount)}
        try policy.append(frame:i,bytes:policy.byteCount)
        try rejecting {try policy.append(frame:i,bytes:policy.byteCount)}
    }
    try rejecting {try policy.finish(verifiedFrames:179)}
    try rejecting {try policy.finish(verifiedFrames:181)}
    try rejecting {try policy.reserve(frame:180,width:1920,height:1080)}
    try policy.finish(verifiedFrames:180)
    print("Showcase export policy: 180 frames admitted, all 728 missing/duplicate/truncation/format cases rejected.")
    exit(0)
}

if CommandLine.arguments.count==8 && CommandLine.arguments[1]=="--photo-collage-swap" {
    guard let index=Int(CommandLine.arguments[2]),let choice=UUID(uuidString:CommandLine.arguments[3])
    else {throw PhotoCollage.Issue.input}
    let selection=try CommandLine.arguments.dropFirst(4).map { raw in
        guard let id=UUID(uuidString:raw) else {throw PhotoCollage.Issue.input};return id
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(PhotoCollage.place(selection,index:index,choice:choice)))
    exit(0)
}

if CommandLine.arguments.count==4 && CommandLine.arguments[1]=="--photo-export-name" {
    guard let timestamp=Double(CommandLine.arguments[2]),["photo","collage"].contains(CommandLine.arguments[3])
    else {throw PhotoCollage.Issue.input}
    print(try PhotoCollage.suggestedName(milliseconds:timestamp,collage:CommandLine.arguments[3]=="collage"))
    exit(0)
}

if CommandLine.arguments.contains("--storm-thunder") {
    struct Report:Encodable {
        let flash:[FlightThunder.Flash]
        let centers:[[Double]]
        let peals:[[FlightThunder.Peal]]
        let noise:[Data]
        let strikes:[Int]
        let arrivals:[FlightThunder.Arrival]
        let render:[Double]
    }
    let flash=(0..<2100).map {FlightThunder.flash(Double($0)*0.041)}
    let centers=(0..<24).map { i -> [Double] in
        let f=FlightThunder.center(id:i,position:SIMD3(100,4500,-500),forward:SIMD2(sin(Double(i)), -cos(Double(i))),
                                   imc:i%2==1,base:2500,top:12600)
        return [f.x,f.y,f.z]
    }
    var peals=[[FlightThunder.Peal]]()
    for i in 0..<12 {
        let proximity=0.2+Double(i)*0.06
        let pan=Double(i)/5.0-1.0
        peals.append(FlightThunder.peals(proximity:proximity,pan:pan,cabin:i%2==0,seed:UInt32(57+i)))
    }
    let noise=[false,true].flatMap {
        let a=FlightThunder.noise(sampleRate:8000,seconds:0.25,brown:$0,seed:171)
        return [a.left.withUnsafeBytes {Data($0)},a.right.withUnsafeBytes {Data($0)}]
    }
    var clock=FlightThunder.Clock(),strike:[Int]=[],queue=FlightThunder.Queue()
    for n in 0..<4600 {
        let active=n<2300 || n>=2540
        if clock.step(elapsed:Double(n)/60,active:active,inside:n>=2540,position:SIMD3(1,5000,1),
                      velocity:SIMD3(0,0,-100),forward:SIMD2(0,-1),base:2500,top:12500) != nil {strike.append(n)}
    }
    let distances=[0.0,180,1200,2400,5000,7e4]
    let arrivals=distances.map {FlightThunder.Arrival(distance:$0,pan:0.5)}
    queue.add(FlightThunder.Arrival(distance:343,pan:0))
    guard queue.step(0).isEmpty,queue.step(0.75).isEmpty,queue.step(0.25).count==1 else {throw FlightHandling.Issue.invalid}
    queue.add(arrivals[3]);queue.clear()
    guard queue.step(2).isEmpty else {throw FlightHandling.Issue.invalid}
    let stereo=ThunderPCM.render(proximity:0.8,pan:-0.55,cabin:false,seed:441,rate:8000)
    let left=stereo.left.reduce(0){$0+Double($1)*Double($1)},right=stereo.right.reduce(0){$0+Double($1)*Double($1)}
    guard stereo.left.count==stereo.right.count,(40_000...60_000).contains(stereo.left.count),left.isFinite,right.isFinite,left>0,right>0
    else {throw FlightHandling.Issue.invalid}
    let render=[Double(stereo.left.count),left,right]
    FileHandle.standardOutput.write(try JSONEncoder().encode(Report(flash:flash,centers:centers,peals:peals,
        noise:noise,strikes:strike,arrivals:arrivals,render:render)))
    exit(0)
}

if CommandLine.arguments.contains("--flight-effects-mix") {
    var values=[Double]()
    let test:[Double]=[-1,0,0.32,0.68,0.91,1,2]
    for effects in test {
        for radio in test {
            for playing in [false,true] {
                for paused in [false,true] {
                    for muted in [false,true] {
                        values.append(FlightAudioMix.target(effects:effects,playingRadio:playing,radioVolume:radio,paused:paused,muted:muted))
                    }
                }
            }
        }
    }
    var mix=FlightAudioMix()
    _=mix.update(now:0,playingRadio:false,radioVolume:0,paused:false,muted:false)
    mix.setEffectsVolume(0)
    values.append(mix.update(now:0.032,playingRadio:false,radioVolume:0,paused:false,muted:false))
    mix.setEffectsVolume(1)
    values.append(mix.update(now:0.16,playingRadio:false,radioVolume:0,paused:false,muted:false))
    FileHandle.standardOutput.write(try JSONEncoder().encode(values));exit(0)
}

if CommandLine.arguments.contains("--lightning-channel") {
    struct Results:Encodable {
        let paths:[[[Double]]]
        let center,axis:[Double]
        let quads:[[[Float]]]
    }
    var runs=[Results]()
    for id in [0,1,2,7] {
        let imc=id%2==1
        let camera=SIMD3<Double>(230,5300,-140)
        let cell=LightningChannel.build(id:id,aircraft:SIMD3(230,5200,-110),forward:SIMD2(0,-1),
                                        imc:imc,base:2500,top:14600)
        let rows=cell.paths.map {path in path.map {p in [p.position.x,p.position.y,p.position.z,p.energy,p.progress,Double(p.depth)]}}
        let ages=[-0.044,0.0,0.152]
        let quads=ages.map {age in
            LightningChannel.project(cell,age:age,width:1283,height:779,camera:camera,imc:imc,
                clip:{ p in
                    let d=p-camera
                    return SIMD3(d.x/max(1,-d.z)*0.87,d.y/max(1,-d.z)*1.43,-d.z>0 ? 0.4 : 2)
                },sample:{ p in 0.22+abs(sin(p.x*0.002))*0.16 })
        }.map {$0.map {v in [v.corner.x,v.corner.y,v.corner.z,v.profile.x,v.profile.y,v.profile.z,v.profile.w]}}
        runs.append(Results(paths:rows,center:[cell.center.x,cell.center.y,cell.center.z],
                            axis:[cell.axis.x,cell.axis.y,cell.axis.z],quads:quads))
    }
    var gate=LiveHDRPolicy.PassCursor(cloudy:true,lightning:true)
    for stage in LiveHDRPolicy.stages(cloudy:true).dropLast() {guard gate.append(stage) else {throw FlightHandling.Issue.invalid}}
    guard !gate.append(.display),gate.append(.lightning),gate.append(.display),gate.complete,
          LightningChannel.size(width:7680,height:4320)==SIMD2(2560,1440) else {throw FlightHandling.Issue.invalid}
    FileHandle.standardOutput.write(try JSONEncoder().encode(runs));exit(0)
}

if CommandLine.arguments.contains("--lightning-visual-policy") {
    var rows=[[Double]]()
    for step in 0..<750 {
        let t=FlightThunder.flash(Double(step)/144+2)
        for active in [false,true] {
            for reduced in [false,true] {
                let v=LightningChannel.visual(t,enabled:active,reduced:reduced)
                rows.append([t.intensity,t.channel,t.soft,active ? 1 : 0,reduced ? 1 : 0,v.intensity,v.energy])
            }
        }
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.contains("--flight-hub-source") {
    struct View:Encodable {
        let tags,names,tabs,weather:[String]
        let strings:[String:[String:String]]
        let daylight:[String:[Double]]
        let surfaces:[[String]]
        let solar:[[Double]]
        let rates:[Double]
        let rateSteps:[[Double]]
    }
    let maps=Dictionary(uniqueKeysWithValues:FlightLanguage.tags.map { tag in
        let labels=Dictionary(uniqueKeysWithValues:FlightLanguage.keys.map {($0,FlightLanguage.text($0,locale:tag))})
        return (tag,labels)
    })
    var draft=FlightHubSettings(flight:.init(),autopilot:true,flaps:0,altitude:7000,camera:.chase,
        weather:.goldenCumulus,daylight:.midday,sun:SIMD2(12,318),coverage:0.51,hud:true,effects:0.68,music:0.55)
    var solar=[[Double]]()
    for x in [-100.0,-12,0,12,65,320] {for y in [-721.0,-360,-60,0,359,360,720.5] {
        draft.setSun(elevation:x,azimuth:y);solar.append([draft.sun.x,draft.sun.y])
    }}
    let steps=[0.0,0.001,0.016,0.049,0.05,0.075,0.1,0.12,0.25,1,300].flatMap { time in
        FlightPlaybackRate.options.flatMap { rate in
            [false,true].map { paused in [time,rate,paused ? 1.0 : 0.0,FlightPlaybackRate.delta(seconds:time,rate:rate,paused:paused)]}
        }
    }
    let report=View(tags:FlightLanguage.tags,names:FlightLanguage.names,tabs:FlightHubSettings.tabOrder,
       weather:FlightHubSettings.weather.map(\.rawValue),strings:maps,
       daylight:Dictionary(uniqueKeysWithValues:Daylight.allCases.map {($0.rawValue,[$0.anglesDegrees.x,$0.anglesDegrees.y])}),
       surfaces:[FlightHubSettings.visibleTabs(audio:false,album:false),FlightHubSettings.visibleTabs(audio:true,album:true)],solar:solar,rates:FlightPlaybackRate.options,rateSteps:steps)
    FileHandle.standardOutput.write(try JSONEncoder().encode(report));exit(0)
}

if CommandLine.arguments.count>=3 && CommandLine.arguments[1]=="--flight-hub-language" {
    let supplied=CommandLine.arguments[2]
    let chosen=FlightLanguage.choose(supplied=="auto" ? nil : supplied,preferred:Array(CommandLine.arguments.dropFirst(3)))
    print(chosen);exit(0)
}

if CommandLine.arguments.contains("--lightning-shutter-policy") {
    let marks=[0.0,0.359999,0.36,0.5,1.0,0.0]
    var reports=[[[Int]]]()
    for config in 0..<16 {
        var shutter=LightningShutter()
        if config != 1 {_=shutter.toggle(available:config != 2)}
        if config==3 {_=shutter.toggle(available:true)}
        var steps=[[Int]]()
        for (i,light) in marks.enumerated() {
            let visible = !(config==4 && i>=1)
            let paused=config==5 && (2...3).contains(i)
            let clean=config==6 && i==1
            let shown = !(config==7 && i<4) && !(config==9)
            let occupied=config==8 && i==2 || config==10
            if config==11 && i==4 {_=shutter.toggle(available:true)}
            if config==12 && i==1 {shutter.cancel()}
            let actual=shutter.present(intensity:light,available:visible,paused:paused,cleanCapture:clean,presented:shown,busy:occupied)
            steps.append([actual == .capture ? 1 : actual == .busy ? 2 : 0,shutter.armed ? 1 : 0])
        }
        reports.append(steps)
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(reports));exit(0)
}

if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--tile-cache-policy" {
    struct Report:Encodable {
        let checks:[Int?]
        let before,after:LocalTileDiskCache.Usage
        let cleared:Bool
    }
    let root=URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true)
    let namespace=String(repeating:"a",count:64)
    let cache=try LocalTileDiskCache(parent:root,namespace:namespace)
    func key(_ n:Int)->LocalTileDiskCache.Key {
        LocalTileDiskCache.Key(layer:n%2==0 ? .dem : .satNative,z:12,x:n,y:0)!
    }
    for n in 0..<2475 {await cache.put(key(n),data:Data(repeating:UInt8(n%251),count:1+n%4))}
    await cache.put(key(2470),data:Data([223,224,225,226,227]))
    let absent=await cache.get(key(0))
    guard absent==nil,let before=await cache.usage() else {throw LocalTileDiskCache.Issue.path}
    var checks=[Int?]()
    for n in [0,391,392,433,434,1240,2399,2400,2431,2432,2470,2474] {
        let data=await cache.get(key(n))
        checks.append(data?.first.map(Int.init))
    }
    let owned=root.appendingPathComponent("tailfin-earth-tiles-v1-"+namespace)
    let unrelated=owned.appendingPathComponent("9999.dem.12.58.0.tile")
    try Data([99,100,101]).write(to:unrelated,options:.withoutOverwriting)
    let cleared=await cache.clear()
    guard let after=await cache.usage(),try Data(contentsOf:unrelated)==Data([99,100,101]) else {throw LocalTileDiskCache.Issue.path}
    FileHandle.standardOutput.write(try JSONEncoder().encode(Report(checks:checks,before:before,after:after,cleared:cleared)))
    exit(0)
}

if CommandLine.arguments.count == 1 {
    FileHandle.standardOutput.write(try JSONEncoder().encode(values))
}

if CommandLine.arguments.contains("--lateral") {
    // A local handling file drives the same response and release values passed by FlightView.
    let local = CommandLine.arguments.count==3 ? try FlightHandling.load(URL(fileURLWithPath:CommandLine.arguments[2])) : nil
    var control = LateralControl()
    control.reset(trackYaw: 3.12)
    let tuning = LateralTuning(rate: 45, acceleration: 96, bank: 36, pedal: 7,
                              autopilot: 21, ramp: 0.8, gain: 3.4, lag: 0.3)
    var states = [[Double]]()
    for i in 0..<480 {
        let track = control.step(dt: i % 11 == 0 ? 0.033 : 1.0 / 60, speedMps: i < 160 ? 41 : 82,
            rollAxis: i < 100 ? 1 : (i < 200 ? -1 : 0), rudderAxis: i % 80 < 20 ? 1 : 0,
            gust: 0.013, autopilotBank: i >= 320 ? -0.15 : nil,
            tuning: tuning, responseScale: local?.turnResponse.scale ?? (i < 240 ? 1 : 1.25),
            autoLevel: local?.autoLevel ?? (i >= 280), level: i == 240)
        states.append([track, control.trackYaw, control.yaw, control.bankRight,
                       control.rollRate, control.aileron, control.rudder])
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(states))
}

if CommandLine.arguments.contains("--render-inputs") {
    struct Report: Encodable {
        var styles: [String:[Double]]
        var light: [String:[Double]]
        var noise: [UInt32]
    }
    let styles=Dictionary(uniqueKeysWithValues:Weather.allCases.map { key in
        (key.rawValue,Mirror(reflecting:key.style).children.map { $0.value as! Double })
    })
    let light=Dictionary(uniqueKeysWithValues:Daylight.allCases.map { key in
        (key.rawValue,[key.anglesDegrees.x,key.anglesDegrees.y])
    })
    let params: [(Int,Int,UInt32)] = [(8,1,0),(12,3,1234),(19,7,4294967295),(32,6,42)]
    let noise=params.flatMap { CloudNoise.worley(size:$0.0,period:$0.1,seed:$0.2) }.map(\.bitPattern)
    FileHandle.standardOutput.write(try JSONEncoder().encode(Report(styles:styles,light:light,noise:noise)))
}

if CommandLine.arguments.contains("--instruments") {
    let rows = (0..<96).map { i -> [Double] in
        let n = Double(i), x = n*13, z = -n*7, y = n*250-250, ground = n.truncatingRemainder(dividingBy:7)*500
        let yaw = (n-48)/3, pitch = (n-48)/160, roll = (48-n)/80
        let speed = 13+n*1.52, climb = n-48, throttle = n/96, rpm = 500+n*19
        let base = 0.8+n/70, load = base+0.02, flaps = Double(i%5)/4
        let d = FlightInstruments(positionY:y,groundY:ground,speedMPS:speed,climbMPS:climb,
            yaw:yaw,pitch:pitch,roll:roll,throttle:throttle,rpm:rpm,baseLoad:base,load:load,flaps:flaps)
        let peak = TerrainLookahead.peak(at:SIMD2(x,z),yaw:yaw,elevation:{ p in 100+0.07*p.x-0.11*p.y },
            regionalMax:{ _,_ in i%2 == 0 ? n*5 : .nan })
        return [d.indicatedKnots,d.tasKnots,d.altitudeFeet,d.heightFeet,d.verticalFeetPerMinute,
            d.headingDegrees,d.pitchDegrees,d.rollDegrees,d.throttle,d.rpm,d.angleOfAttackDegrees,
            d.load,d.flaps,d.stallWarning ? 1 : 0,d.airTemperatureCelsius,d.barometerInHg,peak]
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows.flatMap { $0 }))
}

if CommandLine.arguments.contains("--exterior") {
    var count=0
    func expect(_ a: SIMD3<Double>, _ b: SIMD3<Double>) {
        precondition(zip([a.x,a.y,a.z],[b.x,b.y,b.z]).allSatisfy { abs($0-$1)<1e-10 })
        count+=3
    }
    let origin=SIMD3<Double>(0,500,0)
    var input=CameraInput(), rig=ExteriorCamera()
    var view=rig.pose(input:input,heavy:false,position:origin,yaw:0,pitch:0,bank:0,elapsed:0,dt:0,elevation:{_ in 0})
    expect(view.eye,origin+SIMD3(-5.6,3.05,14.2))
    expect(view.target,origin+SIMD3(0.8,-0.55,-5.2))
    input.select(.wing)
    view=rig.pose(input:input,heavy:false,position:origin,yaw:.pi/2,pitch:0,bank:0,elapsed:0,dt:1/60,elevation:{_ in 0})
    expect(view.eye,origin+SIMD3(2.35,1.32,7.95))
    expect(view.target,origin+SIMD3(-3.6,-0.15,-0.9))
    view=rig.pose(input:input,heavy:true,position:origin,yaw:0,pitch:0,bank:0,elapsed:0,dt:0,elevation:{_ in 0})
    expect(view.eye,origin+SIMD3(-3.11,0.585,-15.2))
    expect(view.target,origin+SIMD3(-3.11-19*cos(0.72),-2.4,-15.2+19*sin(0.72)))
    precondition(view.fovDegrees==58)
    input.select(.airToAir)
    view=rig.pose(input:input,heavy:true,position:origin,yaw:0,pitch:0,bank:0,elapsed:0,dt:0,elevation:{_ in 0})
    expect(view.eye,origin+SIMD3(8.2,1.72+sin(1.1)*0.16,-10.86)*8.2)
    expect(view.target,origin+SIMD3(-0.12,0.06,0.25)*5.7)
    input.select(.valley)
    view=rig.pose(input:input,heavy:false,position:origin,yaw:0,pitch:0,bank:0,elapsed:0,dt:0,elevation:{_ in 550})
    expect(view.eye,SIMD3(11.2,556,20.6))
    expect(view.target,origin+SIMD3(-1.6,-4.6,-16.5))
    let next=rig.pose(input:input,heavy:false,position:origin,yaw:.pi/2,pitch:0,bank:0,elapsed:0.05,dt:0.05,elevation:{_ in 0})
    let a=1-exp(-6.5*1.4*0.05)
    expect(next.eye,origin+SIMD3(11.2+(20.6-11.2)*a,4.9,20.6+(-11.2-20.6)*a))
    expect(next.target,origin+SIMD3(-1.6+(-16.5+1.6)*a,-4.6,-16.5+(1.6+16.5)*a))
    print("Verified \(count) exterior camera position and target components.")
}

if CommandLine.arguments.contains("--fleet") {
    let trajectories = FlightAirframe.allCases.map { profile -> [Double] in
        var wing=FixedWing(tuning:profile.tuning,position:SIMD3(0,5000,0),yaw:0,altitude:5000,autopilot:false)
        for i in 0..<600 {
            wing.step(.init(dt:1/60,elapsed:Double(i)/60,weather:.skyClear,inCloud:0,throttle:1),
                      ground:{_,_ in 0},surroundingPeak:{_,_,_ in 0})
        }
        return [wing.instruments.tasKnots,wing.instruments.rpm,profile.cockpitPitchDegrees,Double(profile.cockpitFOV)]
    }
    precondition(trajectories[1][0]>trajectories[0][0] && trajectories[0][2 ... 3] == [-4.5,60]
        && trajectories[1][2 ... 3] == [-13,66])
    FileHandle.standardOutput.write(try JSONEncoder().encode(trajectories))
}

if CommandLine.arguments.contains("--preview-airframes") {
    for profile in FlightAirframe.allCases {
        let vertices = PreviewAirframe.make(profile)
        precondition(vertices.count == 420)
        precondition(vertices.allSatisfy { v in
            let n=v.normal
            return v.position.x.isFinite && v.position.y.isFinite && v.position.z.isFinite
                && abs(n.x*n.x+n.y*n.y+n.z*n.z-1)<1e-5
        })
        let extent=vertices.map { abs($0.position.x) }.max() ?? 0
        precondition(abs(extent-(profile == .heavy ? 36.4 : 5.85))<1e-5)
        print("\(profile.rawValue): \(vertices.count/3) preview triangles; half-span \(extent) m")
    }
}

if CommandLine.arguments.contains("--cockpit") {
    var input=CameraInput(), rig=CockpitCamera()
    input.select(.cockpit,cockpitPitchDegrees:-4.5)
    let origin=SIMD3<Double>(35,5000,-85)
    func pose(_ dt:Double,_ load:Double = 1,_ throttle:Double = 0.78) -> CockpitCameraPose {
        rig.step(dt:dt,elapsed:0,turbulence:0,inCloud:0,load:load,throttle:throttle,
                 position:origin,yaw:0,pitch:0,bank:0,input:input)
    }
    let start=pose(0), p = -4.5 * Double.pi/180
    precondition(abs(start.forward.y-sin(p))<1e-14)
    precondition(abs(start.eye.y-5000.08)<1e-10)
    input.drag(horizontal:20,vertical:10)
    let dt=1.0/60, amount=1-exp(-14*dt), h=1-exp(-10*dt)
    let moved=pose(dt,2.4,1)
    precondition(abs(moved.forward.x-sin(0.084*amount)*cos(p-0.036*amount))<1e-14)
    precondition(abs(moved.forward.y-sin(p-0.036*amount))<1e-14)
    precondition(abs(moved.eye.y-(5000.08-0.022*h))<1e-10)
    precondition(abs(moved.eye.z-(origin.z-0.03+(1-0.78)*0.008*h))<1e-12)
    print("Verified cockpit look sign, dome basis, head inertia and two damping rates.")
}

if CommandLine.arguments.contains("--terrain-peak") {
    let grid = GroundMesh(count:129,spacing:50,origin:SIMD2(-3200,-3200)) {
        let i=Int(($0.x+3200)/50),j=Int(($0.y+3200)/50)
        return Double((i*643+j*577)%1931)-200
    }!
    let cases:[Double?]=(0..<160).map { i in
        let x:Double=Double((i*313)%13000-6500)
        let z:Double=Double((i*113)%9800-4900)
        let center=SIMD2<Double>(x,z)
        let radius:Double=Double((i*103)%4120)
        return grid.maximum(near:center,radius:radius)
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(cases))
}

if CommandLine.arguments.contains("--flight-parity") {
    let ground:(Double,Double)->Double={ x,z in 2990+0.008*x-0.013*z }
    let terrainPeak:(Double,Double,Double)->Double={x,z,yaw in
        TerrainLookahead.peak(at:SIMD2(x,z),yaw:yaw,elevation:{p in ground(p.x,p.y)})
    }
    var rows=[[Double]]()
    for craft in FlightAirframe.allCases {
        var wing=FixedWing(tuning:craft.tuning,position:SIMD3(0,5000,0),yaw:-1.1,altitude:5000,autopilot:true)
        for i in 0..<720 {
            let n=Double(i)
            if i==170 { wing.setFlaps(1) }
            if i==460 { wing.setFlaps(0) }
            if i==332 { wing.setAutopilot(true) }
            if i==355 { wing.selectAltitude(6000) }
            let weather:Weather=i<360 ? .skyClear : .thunderstorm
            wing.step(.init(dt:i%53==0 ? 0 : (i%31==0 ? 0.12 : 1/60),elapsed:n/60,weather:weather,
                            inCloud:i<360 ? 0 : 0.8,roll:(120..<200).contains(i) ? 0.3 : 0,
                            rudder:(235..<275).contains(i) ? -0.5 : 0,
                            throttle:(200..<320).contains(i) ? 0.21 : 0, level:i==300),
                      ground:ground,surroundingPeak:terrainPeak)
            let d=wing.instruments
            rows.append([wing.position.x,wing.position.y,wing.position.z,wing.velocity.x,wing.velocity.y,
                wing.velocity.z,wing.yaw,wing.pitch,wing.bank,wing.elevator,d.load,d.flaps,d.rpm,
                d.throttle,d.indicatedKnots,wing.effectiveAltitude])
        }
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows.flatMap { $0 }))
}

if CommandLine.arguments.contains("--regions") {
    let rows=FlightRegion.allCases.map { r in
        [r.reference.x,r.reference.y,r.origin.x,r.origin.y,r.spawn.x,r.spawn.y,r.yaw]
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
}

if CommandLine.arguments.contains("--survey-camera") {
    let p=SIMD3<Double>(100,6000,3000)
    let point=SIMD2<Double>(600,-5000), d=point-SIMD2(p.x,p.z)
    let target=SIMD3(point.x,2300-(d.x*d.x+d.y*d.y)/12742000,point.y)
    let subject=SurveyCamera.Subject(point:point,elevation:2300)
    var state=SurveyCamera(), input=CameraInput()
    func dot(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Double { a.x*b.x+a.y*b.y+a.z*b.z }
    input.select(.survey)
    let a=state.pose(position:p,yaw:0,dt:0,aspect:1.6,input:input,subject:subject,wingspan:11.68,elevation:{_ in 0})
    let line=target-p
    precondition(abs(dot(a.forward,line)-sqrt(dot(line,line)))<1e-9 && a.eye==p)
    input.select(.formation)
    let b=state.pose(position:p,yaw:0,dt:0,aspect:1.6,input:input,subject:subject,wingspan:11.68,elevation:{_ in 0})
    let height=tan(26*Double.pi/360), width=height*1.6
    func projection(_ x:SIMD3<Double>) -> SIMD2<Double> {
        let v=x-b.eye, z=dot(v,b.forward)
        return SIMD2(dot(v,b.right)/z/width,dot(v,b.up)/z/height)
    }
    let plane=projection(p), landmark=projection(target)
    precondition(abs(plane.x+0.435)<1e-10 && abs(plane.y+0.23)<1e-10)
    precondition(abs(landmark.x+0.61*plane.x)<1e-10 && abs(landmark.y+0.58*plane.y)<1e-10)
    input.select(.survey)
    let c=state.pose(position:p,yaw:0,dt:0,aspect:1.6,input:input,subject:nil,wingspan:11.68,elevation:{_ in 800})
    precondition(c.eye==p && c.fov==26 && abs(c.forward.y+sin(atan(0.77)))<1e-10)
    // A directly-below target and a released camera produce finite basis and focus.
    let nadir=SurveyCamera.Subject(point:SIMD2(p.x,p.z),elevation:1000)
    let e=state.pose(position:p,yaw:0.3,dt:0,aspect:1.6,input:input,subject:nadir,wingspan:11.68,elevation:{_ in 0})
    precondition(abs(e.forward.y+1)<1e-10 && e.focus.isFinite)
    print("Verified survey target, free-view release, nadir and exact two-subject screen placement.")
}

if CommandLine.arguments.contains("--cloud-texture-bytes") {
    FileHandle.standardOutput.write(Data(CloudTextures.baseRGBA()))
    FileHandle.standardOutput.write(Data(CloudTextures.weatherRGBA()))
    FileHandle.standardOutput.write(Data(CloudTextures.detailRGBA()))
}

if CommandLine.arguments.contains("--cloud-field") {
    let field=CloudField()
    let values=Weather.allCases.flatMap { weather in
        (0..<48).flatMap { i -> [Double] in
            let n=Double(i)
            let p=SIMD3(n*1919-34100,1700+Double(i*937%14900),n*(-1711)+27800)
            let result=field.sample(p,style:weather.style,coverage:0.05+0.88*Double(i%13)/12,hero:SIMD2(1000,-700))
            return [result.x,result.y,result.z,result.w]
        }
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(values))
}

if CommandLine.arguments.contains("--cloud-sampling") {
    let tile=CloudSampling.rankRGBA().map(Int.init)
    let shifts=CloudSampling.subpixel.map { [$0.x,$0.y] }
    print(String(decoding:try JSONEncoder().encode([tile.map(Double.init),shifts.flatMap{$0}]),as:UTF8.self))
}

if CommandLine.arguments.contains("--cloud-layer") {
    var rows=[Double]()
    for y in [-40.0,100,2400,3200,6500,10000,15000] {
        for dy in [-1.0,-0.93,-0.15,-0.013,-0.000001,0,0.000001,0.013,0.15,0.93,1] {
            let pair=CloudRayGeometry.intersect(y:y,vertical:dy,bottom:2400,top:6500)
            rows.append(pair.x);rows.append(pair.y)
        }
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
}

if CommandLine.arguments.contains("--cloud-cache-geometry") {
    var rows=[Double]()
    for l:CloudCascade.Layout in [.near,.far] {
        for i in 0..<91 {
            let f=Double(i)
            let c=CloudCascade(layout:l,focus:SIMD2(f*1021-52200,54200-f*2231),cloudBase:2500,cloudTop:8600)
            let voxel=c.voxel(SIMD3(Int32(i*11%l.side),Int32(i*29%l.side),Int32(i*5%l.layers)))
            let p=c.position(voxel), uv=c.coordinate(p)
            let t=c.transmittance(at:voxel,light:SIMD3(0.61,f/95-0.47,-0.63),sigma:0.027) {
                (sin($0.x*1.9+1.3)+cos($0.y*4.8-1.1)+sin($0.z*3.4+0.7)+3)/6
            }
            rows += [c.center.x,c.center.y,p.x,p.y,p.z,uv.x,uv.y,uv.z,t.x,t.y,t.z,t.w]
        }
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
}

if CommandLine.arguments.contains("--cloud-moisture") {
    let moisture=CloudMoisture()
    let lod=[-1.0,0,5,16,23,30,76,95]
    let values=Weather.allCases.flatMap { w in
        (0..<128).map { i in
            let p=SIMD3(Double(i*127-4000),Double(i*149%16000+500),Double(3100-i*173))
            let field=SIMD4(Double(i%41)/40,0.45,Double(i%57)/56,0.7)
            return moisture.density(at:p,footprint:lod[i%8],field:field,weather:w.style)
        }
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(values))
}

if CommandLine.arguments.contains("--terrain-stream") {
    actor Source {
        var calls=[TerrainStream.Address]()
        var fail=false
        func fetch(_ a:TerrainStream.Address)->TerrariumTile? {
            calls.append(a)
            if fail { return nil }
            let offset=(a.x*33+a.y*9)%256
            var values=[UInt8]()
            values.reserveCapacity(256*256*3)
            for y in 0..<256 {
                for x in 0..<256 {
                    values.append(132);values.append(UInt8((offset+x+y)%256));values.append(0)
                }
            }
            return TerrariumTile(rgb:values,stride:3)
        }
        func stop(){ fail=true }
    }
    let source=Source()
    let anchor=GeoAnchor(latitude:0,longitude:179.999)!
    let stream=try TerrainStream(anchor:anchor,zoom:10,count:65,spacing:125,capacity:8,
                                 provider:{ await source.fetch($0) })
    let first=try await stream.update(around:.zero)
    let repeatWindow=try await stream.update(around:SIMD2(90,0))
    precondition(first.generation==repeatWindow.generation)
    precondition(Set(first.addresses.map(\.x))==[0,1023])
    let before=await source.calls.count
    let moved=try await stream.update(around:SIMD2(2000,0))
    precondition(moved.generation>first.generation)
    precondition(moved.mesh.height(at:.zero)==first.mesh.height(at:.zero))
    let after=await source.calls.count
    precondition(before==after && after==first.addresses.count)
    await source.stop()
    do {
        _=try await stream.update(around:SIMD2(280000,0))
        fatalError("Missing tile replaced the active window")
    } catch TerrainStream.Issue.missing(_) {
        let current=await stream.current
        precondition(current?.generation==moved.generation)
    }
    actor Gate {
        let tile=TerrariumTile(rgb:Array(repeating:UInt8(130),count:256*256*3),stride:3)!
        var waiting:CheckedContinuation<Void,Never>?
        var hasHeld=false
        func delayed() async ->TerrariumTile {
            if !hasHeld {
                hasHeld=true
                await withCheckedContinuation { waiting=$0 }
            }
            return tile
        }
        func ready()->Bool { waiting != nil }
        func release() { waiting?.resume();waiting=nil }
    }
    let gate=Gate()
    let rapid=try TerrainStream(anchor:anchor,zoom:10,count:65,spacing:125,capacity:8,
                                provider:{ _ in await gate.delayed() })
    let slow=Task { try await rapid.update(around:.zero) }
    while !(await gate.ready()) { await Task.yield() }
    let newest=try await rapid.update(around:SIMD2(21000,0))
    await gate.release()
    do { _=try await slow.value; fatalError("Stale request committed") }
    catch TerrainStream.Issue.superseded {
        let active=await rapid.current
        precondition(active?.generation==newest.generation)
    }
    do {
        _=try TerrainStream.addresses(anchor:anchor,zoom:10,min:SIMD2(-4000,-4000),max:SIMD2(4000,4000),limit:1)
        fatalError("Exceeded tile budget")
    } catch TerrainStream.Issue.configuration {}
    print("Terrain stream verified antimeridian seams, overlapping-height identity, cache reuse, missing/stale rejection and hard tile budget.")
}

if CommandLine.arguments.contains("--temporal-cloud") {
    var out=[Double](), accepted=0
    for i in 0..<160 {
        let n=Double(i), uv=SIMD2(0.05+Double(i*11%89)/100,0.07+Double(i*17%84)/100)
        let depth=[18.0,42,720,4200,18000,115000][i%6]
        let raw=SIMD2<Double>(97,61), full=SIMD2<Double>(131,91)
        let shift=CloudSampling.subpixel[i%8], motion=Double(i%10)/10
        let u=CloudTemporal.Input(uv:uv,rawResolution:raw,resolveResolution:full,subpixel:shift,
                                  sceneDistance:depth,historyValid:i%4 != 0,motion:motion,
                                  lightning:i%7==0 ? 0.6 : 0,strobe:i%9==0 ? 0.9 : 0,inCloud:Double(i%3)/3)
        let expectedDepth=log2(depth+1)
        let rawTap:(SIMD2<Double>)->CloudTemporal.Tap = { p in
            let delta=n*0.07+p.x*9.1-p.y*4.3
            let values=SIMD4(0.34+sin(delta)*0.18,0.52+sin(delta+0.4)*0.20,
                             0.46+cos(delta+0.7)*0.20,0.55+cos(delta*0.81)*0.25)
            let d=expectedDepth+(i%5==0 ? sin(p.x*103-p.y*83+n)*0.75 : 0.02)
            return CloudTemporal.Tap(cloud:values,hitKilometres:6.2+1.4*sin(delta*0.42),logDepth:d)
        }
        let sampleHistory:(SIMD2<Double>)->SIMD4<Double> = { p in
            accepted+=1
            return SIMD4(0.52+p.x*0.31,0.31+p.y*0.37,0.48+0.2*p.x*p.y,0.29+0.42*p.x)
        }
        let project:(Double)->SIMD4<Double> = { distance in
            SIMD4((i%8==1 ? 1.05 : -0.4)+distance*0.000083,0.41-distance*0.000038,0,i%13==0 ? -0.7 : 1)
        }
        let v=CloudTemporal.resolve(u,raw:rawTap,history:sampleHistory,reproject:project)
        out.append(contentsOf:[v.x,v.y,v.z,v.w])
    }
    precondition(accepted>250 && accepted<700)
    FileHandle.standardOutput.write(try JSONEncoder().encode(out))
}

if CommandLine.arguments.contains("--cloud-history") {
    var h=CloudHistory()
    let a=CloudHistory.Transform(SIMD4(2,0,0,0),SIMD4(0,3,0,0),SIMD4(0,0,4,0),SIMD4(2,7,11,1))
    let identity=SIMD4<Double>(0,0,0,1)
    h.advect(x:3,z:4)
    let cold=h.begin(position:SIMD3(5,100,7),rotation:identity,viewProjection:a)
    precondition(!cold.valid && cold.wind == .zero && cold.sample==1)
    h.advect(x:0.5,z:7);h.advect(x:2,z:-3);h.rebase(x:1000,z:-200)
    let b=h.begin(position:SIMD3(-995,100,207),rotation:SIMD4(0,sin(0.0225),0,cos(0.0225)),viewProjection:.identity)
    precondition(b.valid && abs(b.motion-0.5)<1e-12 && b.wind==SIMD2(2.5,4))
    precondition(b.previous.map(SIMD4(2,3,4,1))==a.map(SIMD4(1002,3,-196,1)))
    let c=h.begin(position:SIMD3(-995,100,207),rotation:SIMD4(0,sin(0.3),0,cos(0.3)),viewProjection:a)
    precondition(!c.valid && c.previous.c0==a.c0)
    let d=h.begin(position:SIMD3(-874,100,207),rotation:SIMD4(0,sin(0.3),0,cos(0.3)),viewProjection:a)
    precondition(!d.valid && d.sample==4)
    h.reset()
    for i in 5...4096 {
        let step=h.begin(position:.zero,rotation:identity,viewProjection:.identity)
        precondition(step.valid == (i != 5) && step.sample==i%4096)
    }
    print("Verified wind carry, origin rebase, move/turn invalidation, explicit reset and 4096-frame phase wrap.")
}

if CommandLine.arguments.contains("--cloud-march") {
    var rows=[Double](), misses=0, refinements=0
    for i in 0..<144 {
        let n=Double(i),depth=200+Double(i*3117%110000),start=Double(i*997%7000),end=3500+Double(i*6577%111000)
        let u=CloudMarch.Input(start:start,end:end,sceneDistance:depth,pixelAngle:0.00083,sigma:0.83,sky:i%3==0,
            ranks:SIMD4(Double(i%13)/13,Double(i%17)/17,Double(i%19)/19,Double(i%23)/23))
        let result=CloudMarch.run(u,field:{x in
            let v=sin(x*0.007+n*0.2)
            return SIMD4(i%17==0 ? 0.07 : 0.32+0.31*v,0.33,0.52,0.52)
        },moisture:{ x,_,_ in
            let v=sin(x*0.00093+n*0.15)
            return v>0.2 ? 0.128 : 0.0
        },lighting:{ x,lod,jitter,density,_ in
            return SIMD3(0.7+jitter*0.15,0.44+lod/4700,0.3+density*0.65+x/300000)
        })
        let c=result.cloud,d=result.metadata
        rows += [c.x,c.y,c.z,c.w,d.x,d.y,d.z,d.w,Double(result.sampleCount),Double(result.skipped),Double(result.refinements)]
        misses+=result.skipped;refinements+=result.refinements
    }
    precondition(misses>0 && refinements>0)
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
}

if CommandLine.arguments.contains("--cloud-light") {
    var rows=[Double]()
    for i in 0..<144 {
        let t=Double(i)/143
        let phase=CloudLight.phase(cosine:t*2-1)
        let f=SIMD4(0.63,Double(i%17)/16,Double(i%23)/22,0.72)
        let sun=SIMD3(0.5,t-0.7,-0.4),direct=SIMD3(1.05,0.92,0.76)
        let broad=SIMD4(0.41,0.62,0.77,0.94)
        let d=Double(i%43)/980
        let p=SIMD3(Double(i)*51,5800,Double(i)*(-73))
        let light=CloudLight.local(position:p,sun:sun,jitter:Double(i%19)/18,density:d,field:f,
                                   sigma:1.22,baseDensity:0.023,broad:broad,sample:{ q in
            SIMD4(0.7+sin(q.x*0.014)*0.12,0.53,0.51,0.61+cos(q.y*0.007)*0.27)
        },moisture:{q,n in n.x*0.02+sin(q.z*0.03)*0.002})
        let palette=CloudLight.Palette(bottom:SIMD3(0.31,0.35,0.42),top:SIMD3(0.72,0.78,0.85),bounce:SIMD3(0.33,0.39,0.27),
            storm:Double(i%11)/10,skyCover:0.64,sunHeight:sun.y)
        let col=CloudLight.radiance(phase:phase,light:light,field:f,directSun:direct,density:d,palette:palette)
        rows += [phase.x,phase.y,phase.z,light.x,light.y,light.z,light.w,col.x,col.y,col.z]
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
}

if CommandLine.arguments.contains("--cloud-air") {
    var out=[Double]()
    for i in 0..<144 {
        let n=Double(i),sun=SIMD3(0.48,n/143-0.4,-0.63)
        let u=CloudAtmosphericPasses.Air(camera:SIMD3(n*17,1800,700),sun:sun,sunColor:SIMD3(1,0.83,0.64),
            midSky:SIMD3(0.2,0.35,0.68),horizon:SIMD3(0.41,0.57,0.8),cloudBaseColor:SIMD3(0.25,0.31,0.46),
            cloudTopColor:SIMD3(0.71,0.78,0.91),cloudBase:2400,cloudTop:5800,
            rainColumn:i%4==0 ? 0 : n/143,aerialExtinction:0.000013,lightning:Double(i%13)/38)
        let ray=SIMD3(0.38,Double(i%19)/81-0.22,-0.84)
        let air=CloudAtmosphericPasses.shafts(u,ray:ray,start:Double(i%6)*30,end:210+Double(i*519%41000),
            phase:Double(i%17)/17,toWeather:{p in p+SIMD3(120,vDistance(p,u.camera),-36)},
            sunlight:{p in 0.51+cos(p.x*0.004+p.z*0.002)*0.33},
            water:{p in 0.65+sin(p.x*0.009-p.z*0.0023)*0.28},
            streak:{p in SIMD2(0.54+sin(p.x*9+p.y*3)*0.41,0.42+cos(p.x*3-p.y*7)*0.24)})
        let scene=SIMD3(0.25,0.44,0.68)
        let cloud=SIMD4(-0.01,0.24,0.39,0.61)
        let composite=CloudAtmosphericPasses.composite(scene:scene,cloud:cloud,
            sceneDistance:[1.0,2,3,4,5,7,257,295,375,115000][i%10],cloudsEnabled:i%5 != 0)
        out += [air.x,air.y,air.z,air.w,composite.x,composite.y,composite.z,composite.w]
    }
    func vDistance(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Double {
        let q=a-b
        return (q.x*q.x+q.z*q.z)*CloudRayGeometry.curvature
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(out))
}

if CommandLine.arguments.contains("--cloud-near") {
    var rows=[Double]()
    for i in 0..<144 {
        let n=Double(i),imc=[0.0,0.07,0.36,1.0][i%4]
        let u=CloudNear.Input(camera:SIMD3(n*9,3600,700),ray:SIMD3(0.36,n/520-0.16,-0.82),top:SIMD3(0.68,0.74,0.87),
            base:SIMD3(0.32,0.38,0.49),directSun:SIMD3(0.62,0.54,0.45),port:SIMD3(n*9-4,3600,692),
            starboard:SIMD3(n*9+4,3601,692),sceneDistance:Double(i*79%260+2),nearStart:Double(i%14),
            localCloud:Double(i%13)/12,imc:imc,jitter:Double(i%19)/18,sunVisibility:0.8,
            strobe:Double(i%5)/6,wingLights:i%3==0 ? 1 : 0)
        let v=CloudNear.run(u,toWeather:{p in p+SIMD3(413,1.9,-75)},noise:{p in
            SIMD4(0.48+sin(p.x*4-p.z*7)*0.39,0.57+cos(p.z*5+p.y*3)*0.4,0.53,0.65)
        },detail:{p in
            SIMD4(0.52+cos(p.x*4-p.z*7)*0.4,0.44+sin(p.z*2+p.y*5)*0.35,0.62,0.54+cos(p.z*0.8)*0.38)
        },lightning:{p in SIMD3(0.31,0.43,0.54)*(0.05+0.04*cos(p.z*0.1))})
        rows += [v.radiance.x,v.radiance.y,v.radiance.z,v.transmittance,v.hitSum,v.hitWeight]
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
}

if CommandLine.arguments.contains("--sky-radiance") {
    func normalized(_ x:SIMD3<Double>)->SIMD3<Double> {x/sqrt(x.x*x.x+x.y*x.y+x.z*x.z)}
    let moon=normalized(SIMD3(-0.53,0.29,-0.795))
    var result=[Double]()
    for i in 0..<192 {
        let n=Double(i), y=Double(i%23)/22*1.5-0.65
        let sun=normalized(SIMD3(0.51,Double(i%33)/32-0.57,-0.64))
        let ray=i%13==0 ? sun : i%11==0 ? moon : normalized(SIMD3(0.6,y,-0.7))
        let u=SkyRadiance.Input(camera:SIMD3(n*17,1800+Double(i*911%12000),n*(-43)),sun:sun,sunColor:SIMD3(1,0.76,0.45),
            zenith:SIMD3(0.17,0.37,0.78),mid:SIMD3(0.31,0.53,0.79),horizon:SIMD3(0.57,0.72,0.84),
            warm:SIMD3(0.91,0.61,0.38),cloudTop:SIMD3(0.56,0.66,0.82),cloudBase:SIMD3(0.25,0.34,0.47),
            elapsed:n*1.27,dip:Double(i%29)/800,cover:Double(i%11)/12,storm:Double(i%7)/8,visibility:Double(i%19)/18,
            cirrus:Double(i%17)/16,aerial:0.000013,wind:SIMD2(n*73,n*(-17)))
        let c=SkyRadiance.evaluate(u,ray:ray,disc:i%4 != 1,cirrus:i%5 != 2,weather:{p in
            SIMD4(0.55+sin(p.x*17-p.y*31)*0.37,0.47+cos(p.y*20)*0.35,0.63+sin(p.x*53)*0.28,0.59)
        },detail:{p in
            SIMD4(0.55+cos(p.x*17-p.z*20)*0.37,0.47+sin(p.y*26)*0.35,0.57+cos(p.x*30)*0.34,0.59+sin(p.z*7)*0.34)
        })
        let p=SIMD3(n*812-13000,Double(i*717%3200),n*(-1021)+40000)
        let a=SkyRadiance.aerial(u,surface:SIMD3(0.32,0.41,0.52),at:p)
        result += [c.x,c.y,c.z,a.x,a.y,a.z]
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(result))
}

if CommandLine.arguments.contains("--cloud-quality") {
    var sizes=[Int](),states=[[Double]]()
    for level in FlightQuality.allCases {
        for i in 0..<96 {
            let size=level.sizes(pixelWidth:i*94%5500,pixelHeight:i*77%7100)
            sizes += [Int(size.raw.x),Int(size.raw.y),Int(size.resolve.x),Int(size.resolve.y)]
        }
    }
    var c=FlightQuality.Controller()
    for i in 0..<9700 {
        if i==4800 { c.select(.balanced) }
        if i==5100 { c.select(nil) }
        let ms=i%128==0 ? 240.0 : i<950 ? 51 : i<2400 ? 39 : i<6900 ? 10 : 12
        if c.observe(ms) { states.append([Double(i),Double(FlightQuality.allCases.firstIndex(of:c.level)!),c.measured!]) }
    }
    struct QualityResults:Encodable { let sizes:[Int],states:[[Double]];let initial:[String:String] }
    let options:[FlightQuality.Preference?]=[nil]+FlightQuality.Preference.allCases.map(Optional.some)
    let initial=Dictionary(uniqueKeysWithValues:options.map {($0?.rawValue ?? "default",FlightQuality.Preference.controller($0).level.rawValue)})
    FileHandle.standardOutput.write(try JSONEncoder().encode(QualityResults(sizes:sizes,states:states,initial:initial)))
}

if CommandLine.arguments.contains("--cloud-frame-schedule") {
    var q=CloudFrameSchedule(),h=CloudHistory()
    let orientation=SIMD4<Double>(0,0,0,1)
    func start(_ enabled:Bool=true,_ width:Int=1280)->CloudFrameSchedule.Work? {
        let frame=h.begin(position:.zero,rotation:orientation,viewProjection:.identity)
        return q.begin(width:width,height:720,quality:.high,enabled:enabled,history:frame)
    }
    let first=start()!
    precondition(first.allocate && !first.historyValid && first.readSlot != first.writeSlot)
    precondition(start()==nil)
    precondition(!q.finish(serial:first.serial+1,succeeded:true))
    precondition(q.finish(serial:first.serial,succeeded:true))
    let warm=start()!
    precondition(warm.historyValid && warm.readSlot==first.writeSlot)
    precondition(!q.finish(serial:warm.serial,succeeded:false))
    let afterFailure=start()!
    precondition(!afterFailure.historyValid && afterFailure.readSlot==warm.readSlot)
    q.reset()
    precondition(q.finish(serial:afterFailure.serial,succeeded:true))
    let afterCut=start()!
    precondition(!afterCut.historyValid)
    precondition(q.finish(serial:afterCut.serial,succeeded:true))
    let clear=start(false)!
    precondition(clear.kind == .clear && !clear.historyValid)
    precondition(q.finish(serial:clear.serial,succeeded:true))
    precondition(start(false)==nil)
    let resize=start(false,1680)!
    precondition(resize.kind == .clear && resize.allocate)
    precondition(q.finish(serial:resize.serial,succeeded:true))
    let enabled=start(true,1680)!
    precondition(!enabled.allocate && !enabled.historyValid)
    print("Frame schedule verified single flight, stale fence, error/reset invalidation, and clear-once/resize.")
}

if CommandLine.arguments.contains("--scene-distance") {
    var maximum=0.0
    for i in 1...1536 {
        let n=Double(i),z=0.08+n*47.3,lens=SIMD2(0.61+n/1000,1.17+n/1300)
        let ndc=SIMD2(Double(i*37%113)/56-1,Double(i*47%199)/99-1)
        let x=z*ndc.x/lens.x,y=z*ndc.y/lens.y
        let gpuDepth=0.08/z,uv=SIMD2(ndc.x*0.5+0.5,0.5-ndc.y*0.5)
        let expect=min(SceneDistance.sky,sqrt(x*x+y*y+z*z))
        let actual=SceneDistance.fromReverseDepth(gpuDepth,uv:uv,lens:lens)
        maximum=max(maximum,abs(expect-actual))
    }
    precondition(maximum<5e-11)
    precondition(SceneDistance.fromReverseDepth(0,uv:SIMD2(0.3,0.7),lens:SIMD2(1,1))==SceneDistance.sky)
    print("1536 projected ray distances and zero-depth sky verified; max metre delta \(maximum).")
}

if CommandLine.arguments.contains("--cloud-cache-schedule") {
    var state=CloudCacheSchedule()
    let light=SIMD3<Double>(0,0.8,-0.6)
    func shape(_ coverage:Double=0.61,_ top:Double=7900)->CloudCacheSchedule.Shape {
        .init(base:2400,top:top,coverage:coverage,overcast:0.2,storm:0.54,clearance:0.3,imc:0,hero:SIMD2(120,0))
    }
    let warm=state.begin(focus:.zero,shape:shape(),light:light,sigma:0.02)!
    precondition(warm.near.field && warm.far.field && warm.near.light && warm.far.light)
    precondition(!state.finish(serial:warm.serial+8,succeeded:true))
    precondition(state.finish(serial:warm.serial,succeeded:true))
    precondition(state.begin(focus:SIMD2(200,15),shape:shape(0.61001,8000),light:light,sigma:0.02)==nil)
    let move=state.begin(focus:SIMD2(1400,0),shape:shape(),light:light,sigma:0.02)!
    precondition(move.near.field && move.near.light && !move.far.field && !move.far.light)
    precondition(state.finish(serial:move.serial,succeeded:true))
    let dawn=state.begin(focus:SIMD2(1400,0),shape:shape(),light:SIMD3(0,0.81,-0.59),sigma:0.02)!
    precondition(!dawn.near.field && dawn.near.light && !dawn.far.field && dawn.far.light)
    precondition(!state.finish(serial:dawn.serial,succeeded:false))
    let retry=state.begin(focus:SIMD2(1400,0),shape:shape(),light:light,sigma:0.02)!
    precondition(retry.near.field && retry.far.field)
    print("Verified cold bake, quantized movement, near-only update, light-only update and full invalidation after GPU failure.")
}

if CommandLine.arguments.contains("--sky-lighting") {
    var rows=[Double]()
    for i in 0..<192 {
        let n=Double(i)
        let palette=SkyLighting(elevation:n*0.48-13,altitude:Double(i*1241%15300)-200,
                                overcast:Double(i%23)/22,storm:Double(i%19)/18,sunScale:0.45+n/190,hemiScale:0.52+n/230)
        for c in [palette.sun,palette.zenith,palette.mid,palette.horizon,palette.warm,palette.cloudTop,palette.cloudBase,palette.ground] {
            rows += [c.x,c.y,c.z]
        }
        rows += [palette.sunIntensity,palette.hemiIntensity]
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
}

if CommandLine.arguments.contains("--cloud-camera-matrix") {
    var maxProjection=0.0,maxReconstruction=0.0
    for i in 0..<576 {
        let n=Double(i),yaw=n*0.008-1.5,pitch=n*0.002-0.48
        let forward=SIMD3(-sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))
        let right=SIMD3(cos(yaw),0,-sin(yaw))
        let up=SIMD3(sin(yaw)*sin(pitch),cos(pitch),cos(yaw)*sin(pitch))
        let camera=NativeCloudCamera(eye:SIMD3(n*43,4800+n*11,n*(-68)),right:right,up:up,forward:forward,
                                     lens:SIMD2(0.71+n/1700,1.57+n/1900))
        let x=Double(i*433%1743)-740,y=Double(i*373%1879)-530,z=230+n*25.43
        let world=camera.world.map(SIMD4(x,y,-z,1))
        let clip=camera.viewProjection.map(world)
        let expect=SIMD4(x*camera.lens.x,y*camera.lens.y,camera.near,z)
        let err=clip-expect
        maxProjection=max(maxProjection,abs(err.x),abs(err.y),abs(err.z),abs(err.w))
        let back=camera.inverseProjection.map(clip)
        maxReconstruction=max(maxReconstruction,abs(back.x-x),abs(back.y-y),abs(back.z+z),abs(back.w-1))
        let q=camera.rotation
        precondition(abs(q.x*q.x+q.y*q.y+q.z*q.z+q.w*q.w-1)<1e-12)
    }
    precondition(maxProjection<2e-11 && maxReconstruction<2e-11)
    print("576 camera bases and reverse-Z projection round trips: max delta \(max(maxProjection,maxReconstruction)).")
}

if CommandLine.arguments.contains("--flight-atmosphere") {
    var out=[Double]()
    for w in Weather.allCases {
        for i in 0..<34 {
            let e=FlightAtmosphere(weather:w,cloudsVisible:i%5 != 0,weatherEffects:i%7 != 0,cockpit:i%3==0,
                rawCoverage:Double(i%13)/12,altitude:Double(i*923%19500)-10,sunElevation:Double(i)-10)
            out += [e.enabled ? 1 : 0,e.exposure,e.coverage,e.heroClearance,e.sunVisibility,e.skyCover,e.imc,e.nearStart,e.rain,
                    e.density,e.sigma,e.horizonDip,e.palette.sunIntensity,e.palette.hemiIntensity]
        }
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(out))
}

if CommandLine.arguments.contains("--tour-workflow") {
    let region=FlightRegion.swissAlps
    var flight=FixedWing(tuning:FlightAirframe.light.tuning,position:SIMD3(region.spawn.x,5000,region.spawn.y),yaw:region.yaw,altitude:5000)
    flight.setRoute(region.route,startIndex:0)
    var trace=[[Double]]()
    for i in 0..<24000 {
        if i==2400 {flight.setAutopilot(false)}
        if i==2500 {flight.setAutopilot(true)}
        flight.step(.init(dt:0.05,elapsed:Double(i)/20,weather:.skyClear,roll:i>=2400 && i<2500 ? 0.2 : 0),
                    ground:{_,_ in 2500},surroundingPeak:{_,_,_ in 2500})
        if i%20==0 {let p=flight.position;trace.append([p.x,p.y,p.z,Double(flight.route?.index ?? -1),flight.autopilot ? 1 : 0])}
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(trace))
}

if CommandLine.arguments.contains("--keyboard-workflow") {
    let keys=["KeyA","ArrowLeft","KeyD","ArrowRight","KeyW","ArrowUp","ShiftLeft","ShiftRight","KeyS","ArrowDown","ControlLeft","ControlRight","KeyQ","KeyE","KeyL"]
    let rows=(0..<(1<<keys.count)).map { mask -> [Int] in
        let a=FlightKeyboard.axes(Set(keys.enumerated().compactMap { (mask & (1 << $0.offset)) != 0 ? $0.element : nil }))
        return [Int(a.roll),Int(a.throttle),Int(a.rudder),a.level ? 1 : 0]
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
}

if CommandLine.arguments.contains("--regional-departures") {
    var result=[[Double]]()
    for profile in FlightAirframe.allCases {
        for region in FlightRegion.allCases {
            for high in [false,true] {
                let elevation: (SIMD2<Double>)->Double = { point in
                    (high ? 5820 : 2720)+0.01*point.x-0.008*point.y
                }
                let flight=FixedWing.departure(tuning:profile.tuning,point:region.spawn,yaw:region.yaw,
                                               altitude:5000,waypoints:region.route,elevation:elevation,regionalMax:{_,_ in nil})
                let p=flight.position,v=flight.velocity
                result.append([p.x,p.y,p.z,v.x,v.y,v.z,flight.effectiveAltitude,flight.instruments.heightFeet])
            }
        }
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(result))
}

if CommandLine.arguments.contains("--retina-scene-sizing") {
    let drawables=[SIMD2(1000,650),SIMD2(2000,1300),SIMD2(1300,2000),SIMD2(1,1),SIMD2(0,1),
                   SIMD2(-1,5),SIMD2(Int.max,Int.max),SIMD2(Int.max,1),SIMD2(1,Int.max)]
    let rows=FlightQuality.allCases.map { quality in
        drawables.map { size -> [Int]? in
            guard let fit=quality.sceneSize(drawableWidth:size.x,drawableHeight:size.y) else {return nil}
            // Portable portion of both staged branches: a clear scene uses
            // just the fitted base, while clouds add a bounded schedule.
            if size==SIMD2(2000,1300) {
                for visible in [false,true] {
                    let env=FlightAtmosphere(weather:.goldenCumulus,cloudsVisible:visible,weatherEffects:true,
                                             cockpit:false,rawCoverage:0.7,altitude:4200,sunElevation:35)
                    precondition(env.enabled==visible)
                    if env.enabled {
                        var schedule=CloudFrameSchedule(),history=CloudHistory()
                        let work=schedule.begin(width:fit.x,height:fit.y,quality:quality,enabled:env.enabled,
                                                history:history.begin(position:.zero,rotation:SIMD4(0,0,0,1),viewProjection:.identity))
                        precondition(work.map { $0.size.raw.x<=quality.budget.raw && $0.size.raw.y<=quality.budget.raw &&
                            $0.size.resolved.x<=quality.budget.resolve && $0.size.resolved.y<=quality.budget.resolve } ?? false)
                    }
                }
            }
            return [fit.x,fit.y]
        }
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
}

if CommandLine.arguments.contains("--photo-album") {
    let dir=FileManager.default.temporaryDirectory.appendingPathComponent("tailfin-album-"+UUID().uuidString,isDirectory:true)
    defer {try? FileManager.default.removeItem(at:dir)}
    let album=try FlightAlbum(directory:dir)
    let pixel=Data(base64Encoded:"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=")!
    for mode in FlightCameraMode.allCases {
        var camera=CameraInput(),restored=CameraInput()
        camera.select(mode,cockpitPitchDegrees:6)
        camera.drag(horizontal:64,vertical:-82)
        camera.scroll(120)
        let bytes=try JSONEncoder().encode(camera.saved)
        let view=try JSONDecoder().decode(CameraInput.Saved.self,from:bytes)
        precondition(restored.restore(view,mode:mode) && restored.saved==camera.saved && restored.mode==mode)
    }
    let garbage=try JSONDecoder().decode(CameraInput.Saved.self,from:Data("{\"yaw\":0,\"pitch\":0,\"zoom\":99}".utf8))
    var badCamera=CameraInput()
    precondition(!badCamera.restore(garbage,mode:.chase))
    var camera=CameraInput()
    camera.select(.formation)
    camera.drag(horizontal:50,vertical:-30)
    let frame=FlightAlbum.Frame(location:SIMD2(46.58,7.98),altM:6000,headingDeg:335,
                                aircraft:.light,weather:.goldenCumulus,daylight:.midday,shot:.formation,orbit:camera.saved,
                                conditions:.init(sun:SIMD2(14,238),coverage:0.51,
                                                 subject:.init(location:SIMD2(46.58,7.98),fov:32,elevation:2000)))
    let a=try album.save(original:pixel,thumbnail:pixel,frame:frame,captured:Date(timeIntervalSince1970:100))
    let b=try album.save(original:pixel,thumbnail:pixel,frame:frame,captured:Date(timeIntervalSince1970:200))
    let anchor=GeoAnchor(latitude:46.58,longitude:7.98)!
    let mesh=GroundMesh(count:3,spacing:125,origin:SIMD2(-125,-125),sample:{_ in 7000})!
    let selected=try album.photo(a.id)
    let plan=try FlightAlbum.revisit(selected,anchor:anchor,mesh:mesh)
    precondition(plan.position==SIMD3(0,7065,0) && plan.aircraft == .light && plan.orbit==camera.saved && plan.conditions==frame.conditions)
    precondition(plan.subject?.point == .zero && plan.subject?.elevation==2000 && plan.subject?.fov==32)
    do {_=try FlightAlbum.revisit(selected,anchor:anchor,mesh:mesh,aircraft:.heavy);preconditionFailure("wrong aircraft accepted")}
    catch FlightAlbum.Issue.badFrame {}
    do {_=try FlightAlbum.revisit(selected,anchor:GeoAnchor(latitude:47,longitude:7)!,mesh:mesh);preconditionFailure("uncovered position accepted")}
    catch FlightAlbum.Issue.badFrame {}

    let pending=dir.appendingPathComponent(".pending-interrupted")
    try FileManager.default.createDirectory(at:pending,withIntermediateDirectories:false)
    let ordered=try FlightAlbum(directory:dir).list()
    let sameOriginal=(try album.image(a.id))==pixel
    let sameThumbnail=(try album.image(a.id,thumbnail:true))==pixel
    precondition(ordered==[b,a] && sameOriginal && sameThumbnail)
    do { _=try album.save(original:Data(),thumbnail:pixel,frame:frame); preconditionFailure("bad image accepted") }
    catch FlightAlbum.Issue.badImage {}
    let fake=UUID()
    try FileManager.default.createSymbolicLink(at:dir.appendingPathComponent(fake.uuidString),
                                               withDestinationURL:dir.appendingPathComponent(a.id.uuidString))
    do {_=try album.photo(fake);preconditionFailure("symlink accepted")} catch FlightAlbum.Issue.unsafeFolder {}
    let unexpected=dir.appendingPathComponent(b.id.uuidString).appendingPathComponent("keep.txt")
    try Data([7]).write(to:unexpected)
    do {try album.remove(b.id);preconditionFailure("a non-album file would be removed")} catch FlightAlbum.Issue.unsafeFolder {}
    let preserved=try Data(contentsOf:unexpected)
    precondition(preserved==Data([7]))
    try FileManager.default.removeItem(at:unexpected)
    try album.remove(b.id)
    let remainder=try album.list()
    precondition(remainder==[a])
    print("Photo album: save/reopen, newest-first, original+thumbnail bytes, incomplete record, unsafe symlink, invalid image, remove and seven camera control roundtrips verified.")
}

if CommandLine.arguments.contains("--framed-flyby") {
    let codes=Array(CommandLine.arguments.dropFirst(2))
    let frames=codes.map(FlightPlaceCode.decodeFrame)
    FileHandle.standardOutput.write(try JSONEncoder().encode(frames))
}

if CommandLine.arguments.contains("--flight-soundscape") {
    struct Snapshot:Encodable {
        let phase:Double
        let gap:Double?
        let target,transition:FlightSoundscape.Targets?
    }
    struct Replay:Encodable {
        let rows:[Snapshot],noise:[Data],tones:[Data]
    }
    var rows=[Snapshot](),clock=FlightSoundscape.Clock(),state:FlightSoundscape.Targets?
    let aircraft:[FlightAirframe?]=[nil,.light,.heavy,nil]
    for (kind,vehicle) in aircraft.enumerated() {
        for mode in FlightCameraMode.allCases {
            for i in 0..<19 {
                let n=Double(i),weather:[Weather]=[.skyClear,.thunderstorm,.imcStorm]
                let conditions=weather[(i/2)%3],dt=i%5==0 ? 0.0 : 1.0/60.0
                let gap=clock.advance(now:Double(rows.count)/60,dt:dt,aircraft:vehicle)
                var target:FlightSoundscape.Targets?
                if let gap {
                    let t=FlightAudio.targets(aircraft:vehicle,mode:mode,ias:n*24,rpm:n*225,throttle:n/14,
                        bank:n*5-30,inCloud:n/14,weather:conditions,rain:(n-2)/12,front:Double(kind)/4)
                    let goal=FlightSoundscape.targets(t,aircraft:vehicle,mode:mode,weather:conditions,altitudeFeet:n*2200,
                                                     inCloud:n/14,stall:i%3 != 1,phase:clock.phase)
                    if state==nil {state=goal} else {state?.approach(goal,dt:gap)}
                    target=goal
                }
                rows.append(.init(phase:clock.phase,gap:gap,target:target,transition:state))
            }
        }
    }
    let noise:[Data]=[FlightThunder.Color.pink,.brown,.white].flatMap { color -> [Data] in
        let n=FlightThunder.noise(sampleRate:8000,seconds:0.25,color:color,seed:100)
        return [n.left,n.right].map {$0.withUnsafeBytes {Data($0)}}
    }
    let tones=FlightSoundscape.Tone.allCases.map {FlightSoundscape.tone($0).withUnsafeBytes {Data($0)}}
    FileHandle.standardOutput.write(try JSONEncoder().encode(Replay(rows:rows,noise:noise,tones:tones)))
    exit(0)
}

if CommandLine.arguments.contains("--flight-audio-controls") || CommandLine.arguments.contains("--flight-air-motion") {
    var rows=[FlightAudio.Targets]()
    let aircraft:[FlightAirframe?]=[nil,.light,.heavy]
    for (kind,vehicle) in aircraft.enumerated() {
        for mode in FlightCameraMode.allCases {
            for i in 0..<12 {
                let n=Double(i),weather:Weather=i%2==0 ? .imcStorm : .skyClear
                rows.append(FlightAudio.targets(aircraft:vehicle,mode:mode,ias:n*32,rpm:n*290,throttle:n/9,
                    bank:n*7-20,inCloud:n/16,weather:weather,rain:(n-2)/8,front:Double(kind+i%3)/4))
            }
        }
    }
    if CommandLine.arguments.contains("--flight-air-motion") {
        struct Snapshot:Encodable {
            let state:FlightAirMotion
            let pitch:[Double]
            let target:FlightSlipstream.Target
        }
        struct Report:Encodable {let snapshots:[Snapshot],channels:[Data]}
        let brown=FlightThunder.noise(sampleRate:48000,color:.brown,seed:875)
        let wind=SlipstreamChannel(FlightSlipstream(brown:brown,sampleRate:48000)!)
        var snapshots=[Snapshot](),motion=FlightAirMotion(),left=Data(),right=Data()
        for (i,t) in rows.enumerated() {
            let target=FlightSlipstream.Target(t,aircraft:aircraft[i/84])
            wind.publish(target)
            let count=[2400,2880,3840][i%3]
            var l=[Float](repeating:0,count:count),r=l
            wind.render(count:count,left:&l,right:&r)
            l.withUnsafeBytes {left.append(contentsOf:$0)}
            r.withUnsafeBytes {right.append(contentsOf:$0)}
            motion.advance(toward:t,seconds:Double(count)/48000)
            snapshots.append(.init(state:motion,pitch:[motion.detunedHz(0),motion.detunedHz(1)],target:target))
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(Report(snapshots:snapshots,channels:[left,right])))
    } else { FileHandle.standardOutput.write(try JSONEncoder().encode(rows)) }
}

if CommandLine.arguments.contains("--flight-audio-loops") {
    let reports=[(0,8000.0,0.59),(31,44100,0.59),(519,48000,1.12),(51_200,48000,0.59),(123_456,44100,1.12)]
        .map { n,rate,seconds in
            FlightAudio.overlapLoop((0..<n).map {Float(($0*61)%1021-510)/512},sampleRate:rate,seconds:seconds)
                .map { $0.bitPattern }
        }
    FileHandle.standardOutput.write(try JSONEncoder().encode(reports))
}

if CommandLine.arguments.contains("--cabin-radio") {
    struct Entry:Encodable {
        let stationId,state:String
        let volume,duck,gain:Double
    }
    var radio=CabinRadio(),states=[Entry]()
    func state() {
        states.append(Entry(stationId:radio.station.rawValue,state:radio.phase.rawValue,volume:radio.volume,
                            duck:radio.duck,gain:radio.gain(muted:false)))
    }
    state()
    let first=radio.advance()!
    state()
    radio.setVolume(2)
    state()
    let second=radio.advance()!
    state()
    radio.report(.playing,ticket:first)
    state()
    radio.report(.playing,ticket:second)
    state()
    radio.setVolume(0.37)
    precondition(radio.gain(muted:true)==0)
    state()
    precondition(radio.select(.saltAir)==nil)
    state()
    let third=radio.advance()!
    radio.report(.error,ticket:third)
    state()
    _=radio.select(.off)
    radio.report(.playing,ticket:third)
    state()
    radio.dispose()
    state()
    let catalog=CabinRadio.Station.allCases.map { [$0.rawValue,$0.metadata.label,$0.metadata.callsign,$0.metadata.frequency] }
    let streams=CabinRadio.Station.allCases.map {$0.streamURL(enabled:true)?.absoluteString}
    let offline=CabinRadio.Station.allCases.map {$0.streamURL(enabled:false)?.absoluteString}
    var waiting=CabinRadio.StreamClock(started:0),network=CabinRadio(),observed=[Entry]()
    let request=network.select(.swissJazz)!
    for (time,playing) in [(0.0,false),(9,true),(10,false),(11,false),(23.9,false),(24,false),(25,true)] {
        network.report(waiting.observe(now:time,playing:playing,unavailable:false),ticket:request)
        observed.append(Entry(stationId:network.station.rawValue,state:network.phase.rawValue,volume:network.volume,
            duck:network.duck,gain:network.gain(muted:false)))
    }
    struct Report:Encodable {let catalog:[[String]],states:[Entry],streams,offline:[String?],observed:[Entry]}
    FileHandle.standardOutput.write(try JSONEncoder().encode(Report(catalog:catalog,states:states,streams:streams,
                                                                    offline:offline,observed:observed)))
}

if CommandLine.arguments.contains("--flight-rain-texture") {
    let pcm=FlightAudio.droplets(sampleRate:8000)
    FileHandle.standardOutput.write(try JSONEncoder().encode([pcm.left,pcm.right]))
}

if CommandLine.arguments.contains("--flap-audio") {
    var motor=FlightAudio.FlapMotor()
    let frames:[(FlightAirframe?,FlightCameraMode,Double)]=[
        (.light,.cockpit,0),(.light,.cockpit,1),(.heavy,.cockpit,1),(.heavy,.cockpit,1),
        (.heavy,.wing,0.5),(.heavy,.cockpit,0),(.heavy,.chase,1),(.heavy,.chase,1),
        (nil,.chase,0),(.heavy,.survey,0),(.heavy,.survey,0.5),
    ]
    let report=frames.map { vehicle,mode,flaps -> Double in
        switch motor.update(aircraft:vehicle,mode:mode,selectedFlaps:flaps) {
        case .silent: 0
        case .stop: -1
        case .play(let gain): gain
        }
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(report))
}

if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--airframe-optics-effect-values" {
    let model=try AirframeMesh.read(file:URL(fileURLWithPath:CommandLine.arguments[2]),optics:true)
    var controls=AirframeControls(),samples=[[[Float]]]()
    for i in 0..<96 {
        let weather=[Weather.skyClear,.imcStorm,.overcastRain,.thunderstorm][i%4]
        let controlsInput=AirframeControls.Input(dt:1.0/60,elapsed:Double(i)*0.019,rpm:Double(i*167%3100),
            throttle:0.54,flaps:Double(i%7)/6,aileron:0,elevator:0,rudder:0,weather:weather,camera:i%2==0 ? .cockpit : .wing)
        let optics=controls.step(controlsInput)
        samples.append(model.surfaces.map {s in [s.optics.opacity(optics),s.optics.intensity(optics)]})
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(samples));exit(0)
}

if CommandLine.arguments.contains("--wing-light-source") {
    struct Row:Encodable {
        let aircraft:String?,position:SIMD3<Double>,rotation:SIMD4<Double>,elapsed:Double,light:WingLighting
    }
    let phases=[-1.36,-1.35,-0.09,-0.01,0,0.02,0.0449,0.04501,0.06,0.0899,0.09001,1.3499,1.35,2.701]
    var rows=[Row]()
    for i in 0..<120 {
        let yaw=Double(i)*0.16,pitch=Double(i%17)*0.11-0.8,roll=Double(i%23)*0.13-1.4
        let f=SIMD3(-sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))
        let r=SIMD3(cos(yaw),0,-sin(yaw)),u=SIMD3(r.y*f.z-r.z*f.y,r.z*f.x-r.x*f.z,r.x*f.y-r.y*f.x)
        let right=r*cos(roll)-u*sin(roll),up=u*cos(roll)+r*sin(roll)
        let position=SIMD3(Double(i)*9.2,Double(i)*120,Double(i)*(-37.1))
        let rotation=NativeCloudCamera(eye:position,right:right,up:up,forward:f,lens:SIMD2(1,1)).rotation
        for aircraft in ([nil,.light,.heavy] as [FlightAirframe?]) {
            for elapsed in phases {
                let light=WingLighting.sample(aircraft:aircraft,position:position,right:right,up:up,forward:f,elapsed:elapsed)
                rows.append(Row(aircraft:aircraft.map(HangarFinishes.id),position:position,rotation:rotation,elapsed:elapsed,light:light))
            }
        }
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.contains("--windshield-source") {
    struct Row:Encodable {
        let ray,normal,scene,base,ambient,refracted,display:SIMD3<Double>
        let uv:SIMD2<Double>;let cloud:SIMD4<Double>;let cloudy:Bool
        let distance,beadHeight,coverage,film,river,ring:Double
        let hit:WindshieldOptics.Projection
    }
    var rows=[Row]()
    for i in 0..<576 {
        let t=Double(i)
        let ray=SIMD3(sin(t*0.45),cos(t*0.44)*0.67,-1.0),normal=SIMD3(cos(t*0.79),sin(t*1.7),0.62)
        let distance=Double(i%31)*0.22,uv=SIMD2(Double(i%21)/20,Double(i%37)/36)
        let film=Double(i%67)/66,bead=Double(i%51)/50,coverage=Double(i%33)/32,river=Double(i%47)/46,ring=Double(i%11)/10
        let scene=SIMD3(0.4,0.24,0.35),base=SIMD3(0.88,0.51,0.37),ambient=SIMD3(0.2,0.3,0.5)
        let cloud=SIMD4(0.41,-0.12,0.35,Double(i%37)*0.051-0.25),cloudy=i%19 != 0
        let hit=WindshieldOptics.projection(ray:ray,distance:distance,uv:uv,normal:normal,beadHeight:bead,coverage:coverage,film:film,river:river)
        let refracted=WindshieldOptics.refract(scene:scene,cloud:cloud,clouds:cloudy)
        let display=WindshieldOptics.blend(base:base,refracted:refracted,cloudAmbient:ambient,film:film,river:river,ring:ring,mask:hit.mask)
        rows.append(Row(ray:ray,normal:normal,scene:scene,base:base,ambient:ambient,refracted:refracted,
                        display:display,uv:uv,cloud:cloud,cloudy:cloudy,distance:distance,beadHeight:bead,
                        coverage:coverage,film:film,river:river,ring:ring,hit:hit))
    }
    for cloudy in [false,true] {for flash in [false,true] {for reflection in [false,true] {
        var cursor=LiveHDRPolicy.PassCursor(cloudy:cloudy,lightning:flash,waterReflection:reflection,windshield:true)
        let stages=LiveHDRPolicy.stages(cloudy:cloudy,lightning:flash,waterReflection:reflection,windshield:true)
        precondition(!cursor.append(.windshield))
        precondition(stages.contains(.depth) && stages.suffix(2)==[.windshield,.display])
        precondition((stages.firstIndex(of:.resolve) != nil)==cloudy)
        for stage in stages {precondition(cursor.append(stage))}
        precondition(cursor.complete)
    }}}
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.contains("--precipitation-source") {
    struct Row:Encodable {
        let dt,local,rain,fov,height:Double
        let velocity:SIMD3<Double>;let wind:SIMD2<Double>
        let clouds,imc,effects,cockpit,jump:Bool
        let frame:FlightPrecipitation.Frame
    }
    var model=FlightPrecipitation(initialRain:0.2),rows=[Row]()
    for i in 0..<800 {
        let dt=i%7==1 ? 0 : Double(i%5+1)*0.037,velocity=SIMD3(Double(i%99)-59,-Double(i%23),Double(i%231)-116)
        let wind=SIMD2(Double(i%19)-8,Double(i%47)-18)
        let local=Double(i%21)/20,rain=Double(i%113)/112
        let clouds=i%3 != 0,imc=clouds && i%4==0,effects=i%83>=5,cockpit=i%7 != 2,jump=i%27==0
        let fov=Float(22+i%88),height=Double(i%2==0 ? 720 : 1440)
        let frame=model.step(seconds:dt,velocity:velocity,wind:wind,localCloud:local,rain:rain,clouds:clouds,imc:imc,
            effects:effects,cockpit:cockpit,weatherJump:jump,fov:Double(fov),height:height)
        rows.append(Row(dt:dt,local:local,rain:rain,fov:Double(fov),height:height,velocity:velocity,wind:wind,clouds:clouds,
            imc:imc,effects:effects,cockpit:cockpit,jump:jump,frame:frame))
    }
    struct Result:Encodable {let rows:[Row];let seeds:[SIMD4<Float>];let shreds:[FlightPrecipitation.Shred];let noise:[[Double]]}
    let seeds=(0..<FlightPrecipitation.streaks).map(FlightPrecipitation.seeds)
    let shreds=(0..<FlightPrecipitation.shreds).map(FlightPrecipitation.shred)
    let noise=(0..<1024).map { i -> [Double] in
        let x=Double(i%43)*0.834-14.78,y=Double(i%69)*(-0.43)+16.1,z=Double(i%197)*0.137-17.9
        return [x,y,z,FlightPrecipitation.materialX(SIMD3(x,y,z))]
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(Result(rows:rows,seeds:seeds,shreds:shreds,noise:noise)));exit(0)
}

if CommandLine.arguments.contains("--harbor-camera-source") {
    struct CameraRow:Encodable {
        let eye,right,up,forward:SIMD3<Double>
        let rotation,point,clip:SIMD4<Double>
        let lens:SIMD2<Double>;let near:Double
    }
    var rows=[CameraRow]()
    for i in 0..<128 {
        let yaw=Double(i)*0.1,pitch=Double(i%14)*0.08-0.52,bank=Double(i%27)*0.09-1.2
        let f=SIMD3(-sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))
        let r=SIMD3(cos(yaw),0,-sin(yaw))
        let u=SIMD3(r.y*f.z-r.z*f.y,r.z*f.x-r.x*f.z,r.x*f.y-r.y*f.x)
        let camera=NativeCloudCamera(eye:SIMD3(1230,350+Double(i)*32,-400),
            right:r*cos(bank)-u*sin(bank),up:u*cos(bank)+r*sin(bank),forward:f,lens:SIMD2(0.9,1.7))
        let point=SIMD4(500-Double(i)*11,0,-1100+Double(i)*20,1)
        rows.append(CameraRow(eye:camera.eye,right:camera.right,up:camera.up,forward:f,rotation:camera.rotation,
            point:point,clip:LocalHarbor.mirror(camera).viewProjection.map(point),lens:camera.lens,near:camera.near))
    }
    var timing=LocalHarbor.Timing(),events=[[Double]]()
    for i in 0..<500 {
        let elapsed=Double(i%144)/120,heading=i%13==0 ? 46.0 : 45,aspect=i%35==0 ? 1.5:1.45
        let high=i%33==0 ? 9600.0 : 8600,visible=i%43 != 0
        let success=i%73 != 0
        let plan=timing.plan(elapsed:elapsed,height:high,fov:heading,aspect:aspect,visible:visible,geometry:true)
        if plan {if success {timing.commit(elapsed:elapsed,fov:heading,aspect:aspect)} else {timing.invalidate()}}
        events.append([elapsed,high,heading,aspect,visible ? 1 : 0,success ? 1 : 0,plan ? 1 : 0])
    }
    struct Report:Encodable {let rows:[CameraRow];let events:[[Double]]}
    FileHandle.standardOutput.write(try JSONEncoder().encode(Report(rows:rows,events:events)));exit(0)
}

if CommandLine.arguments.contains("--water-reflection-source") {
    struct Row:Encodable {
        let origin,ray,camera,clear,tint,lightColor,light,sky,normal:SIMD3<Double>
        let wind,placement,uv:SIMD2<Double>
        let enabled:Bool
        let sigma,density,base,top,span,shore,weight:Double
        let bands:[WaterReflection.Band];let fields:[Double];let lights:[SIMD4<Double>]
        let screen,reflectance,shift:SIMD4<Double>
        let harbor:SIMD3<Double>
    }
    var rows=[Row]()
    for i in 0..<256 {
        let x=Double(i),base=1100+x*3.0,top=base+2600
        let origin=SIMD3(x*1920-230900,Double(i%47)-9,x*(-750)+50300)
        let ray=WaterReflection.direction(view:SIMD3(0.33,Double(i%55)*0.013-0.034,-0.86),normal:SIMD3(0,1,0))
        let camera=SIMD3(-3000.0+x*550,1700,-2200+x*140)
        let wind=SIMD2(x*78,-x*146)
        let far=CloudCascade(layout:.far,focus:SIMD2(camera.x,camera.z)+wind,cloudBase:base,cloudTop:top)
        let enabled=i%7 != 0,density=0.3+Double(i%13)*0.11,sigma=0.02+Double(i%9)*0.023
        let fields=[0.2+x*0.002,0.48,0.9],lights=[SIMD4(0.46,0.95,0.74,0.86),SIMD4(0.22,0.52,0.13,0.62),SIMD4(0.79,0.92,0.47,0.32)]
        let bands=WaterReflection.bands(origin:origin,direction:ray,camera:camera,wind:wind,base:base,top:top,far:far,enabled:enabled)
        let clear=SIMD3(0.12,0.25,0.45),tint=SIMD3(0.24,0.29,0.46)
        let color=SIMD3(1.0,0.62,0.21),light=SIMD3(-0.31,0.85,-0.49)
        let sky=WaterReflection.combine(clear:clear,tint:tint,lightColor:color,direction:ray,lightDirection:light,
            bands:bands,density:density,sigma:sigma,fields:Array(fields.prefix(bands.count)),lights:Array(lights.prefix(bands.count)))
        let screen=SIMD4(Double(i%41)*0.064-1.25,Double(i%15)*0.15-1.1,0.0,Double(i%23)*0.1)
        let reflectance=SIMD4(0.14,0.08,0.05,Double(i%9)/8)
        let projection=WaterReflection.harborProjection(screen:screen,height:origin.y,active:enabled)
        let normal=SIMD3(-0.07,0.99,0.12),shore=x*1.8
        let shift=WaterReflection.harborCoordinates(position:origin,normal:normal,shore:shore)
        let harbor=WaterReflection.harborBlend(sky:sky,premultiplied:reflectance,weight:projection.weight)
        rows.append(Row(origin:origin,ray:ray,camera:camera,clear:clear,tint:tint,lightColor:color,light:light,
            sky:sky,normal:normal,wind:wind,placement:far.center,uv:projection.uv,enabled:enabled,
            sigma:sigma,density:density,base:base,top:top,span:far.layout.span,shore:shore,weight:projection.weight,
            bands:bands,fields:fields,lights:lights,screen:screen,reflectance:reflectance,shift:shift,harbor:harbor))
    }
    precondition(LiveHDRPolicy.stages(cloudy:true,waterReflection:true).prefix(2)==[.bake,.scene])
    precondition(LiveHDRPolicy.stages(cloudy:false,waterReflection:true)==[.scene,.display])
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.contains("--ocean-reef-source") {
    struct Row:Encodable {
        let inputs:[Double],tropical,wind,state,sun:Double
        let profile:OceanReef.Profile
    }
    var rows=[Row]()
    for i in 0..<512 {
        func channel(_ shift:Int)->Double {Double((i*shift+shift*13)%997)/996}
        let imagery=SIMD3(channel(107),channel(151),channel(337))
        let ref=SIMD3(channel(39),channel(25),channel(441)),near=SIMD3(channel(417),channel(71),channel(313))
        let survey=SIMD3(channel(269),channel(771),channel(321))
        let lat=Double(i%169)-84,wx=Double(i%151)-75,wz=Double(i%123)-61
        let patch=channel(99),lake=channel(101),foam=channel(97)
        let tropical=OceanReef.tropical(latitude:lat),wind=OceanReef.wind(SIMD2(wx,wz))
        let profile=OceanReef.profile(imagery:imagery,reference:ref,near:near,survey:survey,patch:patch,tropical:tropical,foamNoise:foam)
        let values=[imagery.x,imagery.y,imagery.z,ref.x,ref.y,ref.z,near.x,near.y,near.z,survey.x,survey.y,survey.z]
        rows.append(Row(inputs:values+[lat,wx,wz,patch,lake,foam],tropical:tropical,wind:wind,
            state:OceanReef.state(wind:wind,patch:patch,lake:lake),
            sun:OceanReef.sunScale(elevation:lat,styleScale:patch+0.5),profile:profile))
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.dropFirst().first=="--cloud-launch-phases" {
    struct Row:Encodable {
        let weather:String
        let latitude,longitude:Double
        let aircraft:SIMD2<Double>
        let phase:CloudLaunchPhase
    }
    let places:[SIMD2<Double>]=[.init(67.98178,12.90236),.init(46.58,7.98),.init(-47.5,-167.75),
        .init(0,180),.init(0,-180),.init(85.05,179.8),.init(-88,-178),.init(37.82,-122.47),.init(30.7,31.1)]
    var rows=[Row]()
    for (i,point) in places.enumerated() {
        let aircraft:SIMD2<Double>=i%2==0 ? .zero : SIMD2(125.75,-484.125)
        for weather in Weather.allCases {
            let s=weather.style
            let phase=CloudLaunchPhase.originalFlyby(latitude:point.x,longitude:point.y,aircraft:aircraft,
                                                      windMetresPerSecond:SIMD2(s.windX,s.windZ))!
            rows.append(Row(weather:weather.rawValue,latitude:point.x,longitude:point.y,aircraft:aircraft,phase:phase))
        }
    }
    precondition(CloudLaunchPhase.originalFlyby(latitude:91,longitude:0,aircraft:.zero,windMetresPerSecond:.zero)==nil)
    precondition(CloudLaunchPhase.originalFlyby(latitude:0,longitude:181,aircraft:.zero,windMetresPerSecond:.zero)==nil)
    precondition(CloudLaunchPhase.originalFlyby(latitude:0,longitude:0,aircraft:SIMD2(.infinity,0),windMetresPerSecond:.zero)==nil)
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.contains("--ocean-horizon-plan") {
    struct Sample:Encodable {let raw:Double,offset:[Double],y:Double}
    struct Result:Encodable {
        let bed,radius,earth:Double
        let rings:Int,areas:[Double],inner:Double,vertices:Int
        let sample:[Sample]
        let admitted,cropped,raised,missing:[UInt16]
    }
    let n=128,inner=28800.0,rings=OceanHorizon.rings
    var areas=[Double]()
    for ring in 0..<rings {
        var a=0.0
        let begin=ring*n*4*6
        for j in stride(from:begin,to:begin+n*4*6,by:3) {
            let p=OceanHorizon.coordinates(vertex:j,cells:n,inner:inner)
            let q=OceanHorizon.coordinates(vertex:j+1,cells:n,inner:inner)-p
            let r=OceanHorizon.coordinates(vertex:j+2,cells:n,inner:inner)-p
            let area=abs(q.x*r.y-q.y*r.x)*0.5
            precondition(area>0);a+=area
        }
        let lo=OceanHorizon.halfExtent(inner:inner,ring:ring),hi=OceanHorizon.halfExtent(inner:inner,ring:ring+1)
        precondition(abs(a-4*(hi*hi-lo*lo))<a*2e-13)
        areas.append(a)
    }
    let cases=(0..<128).map {i in
        let offset=SIMD2(Double(i)*123-111900,Double(i)*982-72000),h=Double(i)*1.12-64
        return Sample(raw:h,offset:[offset.x,offset.y],y:OceanHorizon.projectedHeight(h,offset:offset))
    }
    let side=33,spacing=100.0
    let mesh=GroundMesh(count:side,spacing:spacing,origin:.zero) {p in
        (p.x>=2700 && (p.y==1700 || p.y==1800)) ? 4:0.25
    }!
    var mask=[UInt8](repeating:255,count:side*side*4)
    // A thick classified seam connects to the east edge, with an elevated
    // interruption and two wet marks too short to open a new sector.
    for j in Array(3...29)+[0,1] {for i in 26..<side {
        mask[(j*side+i)*4+3]=0
    }}
    for i in 20...24 {mask[(32*side+i)*4+3]=0} // One wet edge row is insufficient.
    let admitted=OceanHorizon.classifiedSegments(mesh,rgba:mask)
    let raised=GroundMesh(count:side,spacing:spacing,origin:.zero){_ in 6}!
    for j in 20..<side {mask[(j*side+29)*4+3]=255}
    let cropped=OceanHorizon.classifiedSegments(mesh,rgba:mask)
    let result=Result(bed:OceanHorizon.bed,radius:OceanHorizon.minimumRadius,earth:OceanHorizon.earthRadius,
        rings:rings,areas:areas,inner:inner,vertices:n*4*6*rings,sample:cases,
        admitted:admitted,cropped:cropped,raised:OceanHorizon.classifiedSegments(raised,rgba:mask),
        missing:OceanHorizon.classifiedSegments(mesh,rgba:[]))
    FileHandle.standardOutput.write(try JSONEncoder().encode(result));exit(0)
}

if CommandLine.arguments.contains("--wet-surface-source") {
    var result=[[Double]]()
    for i in 0..<384 {
        let h=Double(i%140)-20,terrain=Double(i%25)/24,photo=SIMD3(Double(i*97%451),Double(i*269%477),Double(i*461%481))/951
        let sea=Double(i%61)/60,evidence=Double(i%19)/18,snow=Double(i%59)/58,
            mid=Double(i%97)/96,tropical=Double(i%17)/16,survey=Double(i%31)/30,trust=Double(i%29)/28,bridge=Double(i%13)/12
        let part=OceanSurface.partition(sea:sea,evidence:evidence,height:h,slopeUp:terrain,
            photo:photo,snow:snow,mid:mid,tropical:tropical,surveyed:survey,trust:trust,bridge:bridge)
        let input:[Double]=[h,terrain,photo.x,photo.y,photo.z,sea,evidence,snow]
        let detail:[Double]=[mid,tropical,survey,trust,bridge,part.x,part.y,part.z]
        result.append(input+detail)
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(result));exit(0)
}

if CommandLine.arguments.contains("--ocean-source") {
    var rows=[[Double]]()
    for i in 0..<256 {
        let h=Double(i%64)*3-28,land=Double(i%23)/22,cover=Double(i%3)/2,tropical=Double(i%11)/10
        let photo=SIMD3(Double(i*211%241),Double(i*173%199),Double(i*331%263))/409.0
        let ref=SIMD3(Double(i*107%201),Double(i*269%261),Double(i*241%279))/481.0
        let m=OceanSurface.classify(height:h,land:land,photo:photo,reference:ref,imagery:cover,tropical:tropical)
        let position=SIMD2(Double(i)*25-1687,Double(i)*(-78)+3001),time=Double(i)*0.41,footprint=Double(i%107)*1.72
        let slope=OceanSurface.swell(at:position,seconds:time,footprint:footprint)
        let ndv=Double(i%47)/46
        let toggles=[false,true].flatMap {land in [false,true].map {ocean in
            OceanSurface.visible(mask:m.x,land:land,ocean:ocean) ? 1.0 : 0.0
        }}
        let inputs=[h,land,cover,tropical,photo.x,photo.y,photo.z,ref.x,ref.y,ref.z]
        let wave=[position.x,position.y,time,footprint,ndv,slope.x,slope.y]
        rows.append(inputs+[m.x,m.y]+wave+[OceanSurface.fresnel(cosine:ndv)]+toggles)
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.contains("--flight-layers-source") {
    struct Row:Encodable {
        let weather:String,coverage:Double,mask:Int,plan:FlightLayers.Plan
        let hdr:[String],audioRain:Double
    }
    var rows=[Row]()
    for weather in FlightHubSettings.weather {for coverage in [0.0,0.005,0.005001,0.51] {for mask in 0..<32 {
        var layers=FlightLayers()
        layers.aircraft=mask&1 != 0;layers.clouds=mask&2 != 0;layers.terrain=mask&4 != 0;layers.weatherEffects=mask&8 != 0
        let plan=layers.plan(weather:weather,coverage:coverage,reduceFlashes:mask&16 != 0,rain:0.7)
        let mix=FlightAudio.targets(aircraft:.light,mode:.cockpit,ias:120,rpm:1400,throttle:0.8,
            bank:0,inCloud:0,weather:weather,rain:plan.rainInput,front:0)
        let hdr=LiveHDRPolicy.stages(cloudy:plan.clouds,lightning:plan.electric && mask&16 == 0).map(\.rawValue)
        rows.append(Row(weather:weather.rawValue,coverage:coverage,mask:mask,plan:plan,hdr:hdr,audioRain:mix.rain))
    }}}
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.contains("--live-hdr-plan") {
    precondition(LiveHDRPolicy.wantsExperimental(nil)==false)
    precondition(LiveHDRPolicy.wantsExperimental("legacy")==false)
    precondition(LiveHDRPolicy.wantsExperimental("experimental-hdr")==true)
    precondition(LiveHDRPolicy.wantsExperimental("invalid")==nil)
    var normal=LiveHDRPolicy(requested:false,available:true)
    var unavailable=LiveHDRPolicy(requested:true,available:false)
    precondition(normal.begin() == .legacy && unavailable.begin() == .legacy)
    var work=LiveHDRPolicy(requested:true,available:true)
    guard case .experimental(let first)=work.begin() else {preconditionFailure()}
    precondition(work.begin() == .hold && work.inFlight)
    work.finish(first+1,succeeded:false)
    precondition(work.inFlight && work.enabled)
    work.finish(first,succeeded:true)
    guard case .experimental(let next)=work.begin() else {preconditionFailure()}
    precondition(next != first)
    work.finish(next,succeeded:false)
    precondition(work.begin() == .legacy && !work.inFlight && !work.enabled)
    let cloudy:[LiveHDRPolicy.Stage]=[.scene,.bake,.depth,.raw,.resolve,.composite,.display]
    let clear:[LiveHDRPolicy.Stage]=[.scene,.display]
    let lightning:[LiveHDRPolicy.Stage]=[.scene,.depth,.lightning,.display]
    for (enabled,flash,stages) in [(true,false,cloudy),(false,false,clear),
        (true,true,Array(cloudy.dropLast())+[.lightning,.display]),(false,true,lightning)] {
        var cursor=LiveHDRPolicy.PassCursor(cloudy:enabled,lightning:flash)
        precondition(!cursor.append(.display))
        for stage in stages {precondition(cursor.append(stage))}
        precondition(cursor.complete && !cursor.append(.display))
    }
    print("HDR: legacy by default, explicit opt-in, unavailable fallback, one frame in flight, stale completion ignored, failure fallback, ordered clear and cloudy passes.")
}

if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--airframe-vertices" {
    let model=try AirframeMesh.read(file:URL(fileURLWithPath:CommandLine.arguments[2]))
    let vertices=model.vertices.map {
        [$0.position.x,$0.position.y,$0.position.z,$0.normal.x,$0.normal.y,$0.normal.z,
         $0.color.x,$0.color.y,$0.color.z,$0.color.w]
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(vertices))
}

if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--airframe-materials" {
    let model=try AirframeMesh.read(file:URL(fileURLWithPath:CommandLine.arguments[2]))
    struct Texture:Encodable {
        let bytes:Data
        let mime:String
        let sampling:[Int]
    }
    struct Surface:Encodable {
        let start,count:Int
        let paint:Int?
        let cutoff:Float?
        let decal:Bool?
    }
    struct Manifest:Encodable {
        let textures:[Texture]
        let surfaces:[Surface]
        let uv:[[Float]]
        let pilotEye:[Double]?
    }
    let report=Manifest(textures:model.paints.map {Texture(bytes:$0.bytes,mime:$0.mime,
                                                          sampling:[$0.sampler.mag,$0.sampler.min,$0.sampler.wrapS,$0.sampler.wrapT])},
                        surfaces:model.surfaces.map {Surface(start:$0.start,count:$0.count,paint:$0.paint,cutoff:$0.cutoff,decal:$0.decal ? true : nil)},
                        uv:model.vertices.map {[$0.uv.x,$0.uv.y]},
                        pilotEye:model.pilotEye.map {[$0.x,$0.y,$0.z]})
    FileHandle.standardOutput.write(try JSONEncoder().encode(report))
}

if CommandLine.arguments.count==5 && CommandLine.arguments[1]=="--airframe-animation" {
    let model=try AirframeMesh.read(file:URL(fileURLWithPath:CommandLine.arguments[2]))
    guard let time=Double(CommandLine.arguments[4]),let pose=model.pose(clip:CommandLine.arguments[3],seconds:time)
    else {throw AirframeMesh.Issue.geometry}
    let transformed=model.surfaces.enumerated().map { i,surface in
        model.vertices[surface.start..<surface.start+surface.count].map { v in
            let p=pose[i].point(SIMD3<Double>(v.position))
            return [p.x,p.y,p.z]
        }
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(transformed))
}

if CommandLine.arguments.contains("--live-airframe-control-values") {
    let cirrus=["Prop_Hub","Prop_BlurDisk","Aileron_L","Aileron_R","Elevator","Rudder","Flap_L","Flap_R","Yoke_L","Yoke_R","Throttle_Lever"]
    let airbus:[(String,SIMD3<Double>)]=[("JetFlapL1",SIMD3(-2,0.3,0.4)),("JetFlapR1",SIMD3(2,0.3,0.4)),
        ("JetRollR3",SIMD3(1,0.2,0.7)),("JetPitchL",SIMD3(-1,0.135,0.63)),("JetPitchR",SIMD3(1,0.135,0.63)),
        ("JetYaw",SIMD3(0,1,0.478))]
    var state=AirframeControls(),rows=[[Double]]()
    for i in 0..<240 {
        let n=Double(i),dt=i%9==0 ? 0 : i%7==0 ? 0.04 : 1.0/60
        let next=AirframeControls.Input(dt:dt,elapsed:n*0.017,rpm:Double((i*173)%3200),throttle:Double(i%27)/26,
            flaps:Double(i%7)/6,aileron:sin(n*0.25),elevator:cos(n*0.414),rudder:sin(n*0.52),
            weather:i%3==0 ? .imcStorm : i%3==1 ? .thunderstorm : .skyClear,camera:i%2==0 ? .cockpit : .wing)
        let effects=state.step(next)
        var row=[state.shaft,effects.bladeOpacity,effects.blurOpacity,effects.tail,effects.nav,effects.landing]
        for name in cirrus {let e=state.cirrus(name,rest:SIMD3(0.06,-0.02,0.14),input:next)!;row += [e.x,e.y,e.z]}
        for (name,axis) in airbus {let q=state.airbus(name,axis:axis,input:next)!;row += [q.x,q.y,q.z,q.w]}
        rows.append(row)
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
}

if CommandLine.arguments.count==4 && CommandLine.arguments[1]=="--airframe-control-pose" {
    let model=try AirframeMesh.read(file:URL(fileURLWithPath:CommandLine.arguments[2]))
    guard let aircraft=FlightAirframe(rawValue:CommandLine.arguments[3]) else {throw AirframeMesh.Issue.geometry}
    var state=AirframeControls()
    let u=AirframeControls.Input(dt:0.01,elapsed:0,rpm:2100,throttle:0.8,flaps:1,
                                aileron:0.4,elevator:0.2,rudder:-0.13,weather:.goldenCumulus,camera:.chase)
    _=state.step(u)
    guard let matrices=model.controlledPose(profile:aircraft,input:u,state:state) else {throw AirframeMesh.Issue.geometry}
    let result=matrices.map {m in
        [m.x.x,m.x.y,m.x.z,m.y.x,m.y.y,m.y.z,m.z.x,m.z.y,m.z.z,m.origin.x,m.origin.y,m.origin.z]
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(result))
}

if CommandLine.arguments.count==3 && CommandLine.arguments[1]=="--atlas-preference-replay" {
    let file=URL(fileURLWithPath:CommandLine.arguments[2])
    var state=try AtlasPreferences.load(file)
    for i in 0..<93 {
        let id="place-"+String((i*37)%29)
        if i%4 != 0 {state.remember(id)}
        if i%6 == 0 {state.toggle(id)}
        if i%11 == 0 {
            try state.write(file)
            state=try AtlasPreferences.load(file)
        }
    }
    try state.write(file)
    let reread=try AtlasPreferences.load(file)
    FileHandle.standardOutput.write(try JSONEncoder().encode(reread))
}

if CommandLine.arguments==[CommandLine.arguments[0],"--check-vector-shore-distance"] {
    struct Fixture:Decodable {let red:[UInt8];let size:Int;let meters:Double}
    do {
        let limit=8*1024*1024
        var data=Data()
        while let chunk=try FileHandle.standardInput.read(upToCount:min(65_536,limit+1-data.count)),!chunk.isEmpty {
            data.append(chunk)
            guard data.count<=limit else {throw VectorSurfaceTile.Issue.invalid}
        }
        let batch=try JSONDecoder().decode([Fixture].self,from:data)
        guard batch.count<=128 else {throw VectorSurfaceTile.Issue.invalid}
        let output=try batch.map {try VectorShoreDistance.encode(red:$0.red,size:$0.size,meters:$0.meters)}
        FileHandle.standardOutput.write(try JSONEncoder().encode(output));exit(0)
    } catch {FileHandle.standardError.write(Data("Invalid shoreline fixture.\n".utf8));exit(1)}
}

if CommandLine.arguments.dropFirst()==["--check-city-shadows"] {
    struct Input:Decodable {let focus,sun,point,depths:[Double];let visible,caster:Bool}
    do {
        let bytes=try FileHandle.standardInput.readToEnd() ?? Data()
        guard bytes.count<=128*1024 else {exit(1)}
        let samples=try JSONDecoder().decode([Input].self,from:bytes).map { p -> [Double] in
            guard p.focus.count==3,p.sun.count==3,p.point.count==3,p.depths.count==4,
                  let projection=CityShadowProjection(focus:SIMD3(p.focus[0],p.focus[1],p.focus[2]),
                    sun:SIMD3(p.sun[0],p.sun[1],p.sun[2]),terrainVisible:p.visible,hasCaster:p.caster)
            else {return []}
            let pt=SIMD3(p.point[0],p.point[1],p.point[2]),uv=projection.uv(pt)
            let depths=SIMD4(p.depths[0],p.depths[1],p.depths[2],p.depths[3])
            return [projection.origin.x,projection.origin.y,projection.origin.z,projection.incline.x,projection.incline.y,
                uv.x,uv.y,projection.visibility(uv:uv,height:pt.y,depths:depths),projection.active ? 1:0]
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(samples));exit(0)
    } catch {exit(1)}
}
if CommandLine.arguments.contains("--surface-detail-profiles") {
    let altitudes=[1000.0,4500,4500.01,6500,6500.01,15000]
    let widths=[0.0,520,520.01,1070,1070.01,2120,2120.01,3970,3970.01,1e9]
    let profiles=altitudes.flatMap {h in widths.map {w in
        let p=SurfaceDetail.profile(altitude:h,frameWidth:w)
        return [p.window,p.bias,p.recenter,p.zoom]
    }}
    FileHandle.standardOutput.write(try JSONEncoder().encode(profiles))
}

if CommandLine.arguments.contains("--world-surface-streaming") {
    actor Fixture {
        var requests=[SurfaceStream.Key]()
        var missing=Set<SurfaceStream.Layer>()
        var slow=false
        func configure(missing:Set<SurfaceStream.Layer>,slow:Bool=false) {self.missing=missing;self.slow=slow}
        func count()->Int {requests.count}
        func tile(_ key:SurfaceStream.Key)async throws -> Data? {
            requests.append(key)
            if slow {try await Task.sleep(nanoseconds:60_000_000)}
            if key.address.zoom>0,missing.contains(key.layer) {return nil}
            let rgb:[UInt8]
            if key.layer == .imagery {rgb=key.address.zoom==0 ? [80,150,30] : [180,90,210]}
            else {rgb=key.address.zoom==0 ? [132,0,0] : [136,0,0]}
            return Data((0..<256*256).flatMap {_ in rgb})
        }
    }
    let f=Fixture(),anchor=GeoAnchor(latitude:2,longitude:179.999)!
    let base=SurfaceStream.Level(dem:0,color:0),detail=SurfaceStream.Level(dem:1,color:1)
    let stream=try SurfaceStream(anchor:anchor,spacing:800,count:17,budget:12,source:{try await f.tile($0)})
    await f.configure(missing:[.imagery])
    let low=try await stream.request(at:.zero,base:base,detail:detail)
    precondition(low.status == .base && low.surface.mesh.height(at:.zero)==1024 && low.surface.rgba.prefix(4).elementsEqual([80,150,30,255]))
    await f.configure(missing:[])
    let high=try await stream.request(at:.zero,base:base,detail:detail)
    precondition(high.status == .detail && high.surface.mesh.height(at:.zero)==2048 && high.surface.rgba.prefix(4).elementsEqual([180,90,210,255]))
    let interpolation=SurfaceTransition(from:low.surface,to:high.surface)!
    precondition(interpolation.height(at:.zero,elapsed:0)==1024)
    precondition(interpolation.height(at:.zero,elapsed:0.225)==1536)
    precondition(interpolation.height(at:.zero,elapsed:1)==2048)
    let before=await f.count()
    _=try await stream.request(at:.zero,base:base,detail:detail)
    let after=await f.count()
    precondition(before==after)
    let shifted=try await stream.request(at:SIMD2(3200,0),base:base,detail:detail).surface
    let reprojected=SurfaceTransition.reproject(from:low.surface,to:shifted)!
    precondition(shifted.mesh.origin != low.surface.mesh.origin)
    precondition(reprojected.height(at:SIMD2(3200,0),elapsed:0)==1024)
    precondition(reprojected.height(at:SIMD2(3200,0),elapsed:0.225)==1536)
    precondition(reprojected.height(at:SIMD2(3200,0),elapsed:0.45)==2048)
    let exposed=shifted.mesh.origin+SIMD2(repeating:Double(shifted.mesh.count-1)*shifted.mesh.spacing)
    precondition(low.surface.mesh.height(at:exposed)==nil && reprojected.height(at:exposed,elapsed:0)==2048)
    precondition(reprojected.from.rgba.prefix(4).elementsEqual([80,150,30,255]))
    precondition(reprojected.from.rgba.suffix(4).elementsEqual([180,90,210,255]))
    let delayed=Fixture();await delayed.configure(missing:[],slow:true)
    let interrupted=try SurfaceStream(anchor:anchor,spacing:100,count:17,budget:8,source:{try await delayed.tile($0)})
    let remote=Task {try await interrupted.request(at:.zero,base:base,detail:detail)}
    while await delayed.count()==0 {await Task.yield()}
    await interrupted.cancelPending()
    let newest=try await interrupted.request(at:SIMD2(1200,0),base:base)
    do {_=try await remote.value;preconditionFailure("stale generation published")}
    catch SurfaceStream.Issue.stale {}
    let active=await interrupted.current
    precondition(active?.generation==newest.surface.generation)
    print("Injected paired surfaces: missing imagery falls back to real base, detail replaces only on complete coverage, smooth 0/50/100% handoff, repeated request cached, cancelled generation cannot publish.")
}

if CommandLine.arguments.contains("--cirrus-canopy-source") {
    let wetness=[0.0,0.01,0.2,0.6,0.999,1]
    let heights=[-0.1,0.59,0.60,0.65,0.69,0.78,0.79,1.2]
    let incidence=[-1.3,-1,-0.8,-0.2,0,0.001,0.3,0.9,1.2]
    var rows=[[Double]]()
    for inside in [false,true] {for wet in wetness {for y in heights {for dot in incidence {
        let look=AirframeOptics.canopyLook(inside:inside,wetness:wet)
        rows.append([look.opacity,look.roughness,look.environment,look.alpha(localY:y,incidence:dot)])
    }}}}
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.contains("--cirrus-avionics-oracle") {
    var state=CirrusAvionics(),rows=[[Double]]()
    let steps=[-0.01,0.0,0.0125,0.016,0.05,0.28,1.25]
    for i in 0..<500 {
        let inside=i%37<26, roll=Double((i/3)%121-60),pitch=Double((i/9)%91-45)
        let station=(i%41<20) ? "cash" : "jazz",radio=(i%79<50) ? "playing" : "paused"
        if i%111==0 {state.invalidateMap()}
        let mode=state.update(dt:steps[i%7],cockpit:inside,roll:roll,pitch:pitch,station:station,radio:radio)
        let p=CirrusAvionics.horizon(roll:roll,pitch:pitch)
        let l=CirrusAvionics.light(sun:Double(i%91-45),wetness:Double(i%19)/18)
        rows.append([mode.pfd ? 1 : 0,mode.mfd ? 1 : 0,p.scaleY,p.rotation,p.pitchOffset,l.display,l.panelBounce,l.mapLight,l.backlight])
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--cirrus-pfd-rgba" {
    let variant=CommandLine.arguments[2]
    guard ["level","turn","ocean"].contains(variant) else {exit(2)}
    let flat=variant != "turn"
    let f=FlightInstruments(positionY:flat ? 2000 : 5678,groundY:0,speedMPS:flat ? 42 : 35,climbMPS:flat ? 0 : 10,
        yaw:0,pitch:flat ? 0 : 0.2,roll:flat ? 0 : -0.52,throttle:0.8,rpm:2000,baseLoad:1,load:1,flaps:0)
    guard let rgba=CirrusPFD.render(.init(f,ocean:variant=="ocean")) else {exit(2)}
    FileHandle.standardOutput.write(Data(rgba));exit(0)
}

if CommandLine.arguments.contains("--cirrus-mfd-source") {
    var rows=[[Double]]()
    for i in 0..<256 {
        let rpm=Double(i)*14,throttle=Double(i%131-10)/100,altFeet=i%2==0 ? 19_999.9 : 20_000
        let engine=CirrusMFD.Engine(rpm:rpm,throttle:throttle,altFeet:altFeet)
        let map=CirrusMFD.Map(position:SIMD2(Double(i)*432,-Double(i)*104),heading:Double(i)*1.77)
        let point=SIMD2(24_000.0-Double(i)*132,8000.0-Double(i)*784)
        let uv=map.pixel(world:point),roundtrip=map.world(pixel:uv)
        rows.append([engine.rpmFraction,engine.manifoldIn,engine.manifoldFraction,engine.power,
            engine.fuelFlow,engine.tit,engine.oilPressure,engine.oilTemp,uv.x,uv.y,roundtrip.x,roundtrip.y])
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--cirrus-mfd-rgba" {
    let arg=CommandLine.arguments[2]
    let topo=arg=="fixture"
    let satellite:CirrusMFD.Satellite?
    let heading:Double
    if arg.hasPrefix("sat-") {
        let parts=arg.split(separator:"-")
        guard (2...3).contains(parts.count), let a=Double(parts[1]), (0..<360).contains(a) else {exit(2)}
        heading=a
        let mesh=GroundMesh(count:13,spacing:1_000,origin:SIMD2(-6_000,-6_000)){_ in 100}!
        var rgba=[UInt8]()
        for y in 0..<13 {for x in 0..<13 {
            rgba += [UInt8(x*15+18),UInt8(y*17+21),UInt8(x*3+y*8+5),UInt8(parts.last=="opaque" || (x+y)%2==0 ? 255 : 0)]
        }}
        if parts.last=="bad" {_=rgba.popLast()}
        satellite=CirrusMFD.Satellite(.init(mesh:mesh,rgba:rgba,level:.init(dem:0,color:0),generation:1))
    } else {
        guard arg=="missing" || topo else {exit(2)}
        heading=0;satellite=nil
    }
    let f=FlightInstruments(positionY:1750,groundY:0,speedMPS:52,climbMPS:1,
        yaw:heading*Double.pi/180,pitch:0,roll:0,throttle:0.76,rpm:2300,baseLoad:1,load:1,flaps:0)
    guard let rgba=CirrusMFD.render(f,map:.init(position:.zero,heading:heading),satellite:satellite,elevation:{ p in
        topo || satellite != nil ? (abs(p.x)<15_000 && abs(p.y)<24_000 ? 300+0.1*abs(p.x) : nil) : nil
    }) else {exit(2)}
    FileHandle.standardOutput.write(Data(rgba));exit(0)
}

if CommandLine.arguments.contains("--cirrus-radar-source") {
    var r=CirrusRadar(),rows=[Data?]()
    for i in 0..<84 {
        let weather:Weather=i>=60 ? .skyClear : i>=23 ? .thunderstorm : .overcastRain
        let elapsed=i<49 ? Double(i)*0.07 : Double(i-49)*0.08
        let center=SIMD2(Double(i)*56,Double(i)*(-15))
        let sample: (SIMD3<Double>)->Double = { p in
            let x=sin(p.x*0.00019+p.y*0.00043), z=cos(p.z*0.00027)
            return 0.62+0.54*x*z
        }
        let result=r.step(position:center,elapsed:elapsed,weather:weather,location:i<40 ? "a" : "b",
            density:i==35 ? nil : sample)
        rows.append(result.map {Data($0.pixels)})
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.contains("--airbus-readout-source") {
    struct Row:Encodable {let values:[String];let refresh:Bool;let gain:Double}
    var cadence=AirbusReadout(),rows=[Row]()
    for i in 0..<160 {
        let time=Double(i<80 ? i : i-80)*0.019
        let heading=(Double(i)*3.141).truncatingRemainder(dividingBy:360)
        let v=AirbusReadout.values(heading:heading,ias:Double(i)*2.7,selectedMeters:Double(i)*66.2,verticalFeet:Double(i)*88.8-6500)!
        rows.append(Row(values:v,refresh:cadence.shouldRefresh(time),gain:AirbusReadout.gain(sun:Double(i%70-40))))
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}
if CommandLine.arguments.contains("--airbus-readout-rgba") {
    let v=AirbusReadout.values(heading:275,ias:214,selectedMeters:10_000,verticalFeet:1100)!
    FileHandle.standardOutput.write(Data(AirbusReadout.render(values:v,autopilot:true)!));exit(0)
}

if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--airbus-panes-rgba" {
    let mode=CommandLine.arguments[2]
    func data(_ roll:Double)->AirbusPanes.Frame {
        let f=FlightInstruments(positionY:5900,groundY:0,speedMPS:132,climbMPS:5,
            yaw:-1.23,pitch:0.08,roll:roll,throttle:0.83,rpm:2100,baseLoad:1,load:1,flaps:0)
        return .init(flight:f,selectedMeters:6500,autopilot:true,location:mode=="route" ? "LOFOTEN" : nil,
                     tag:mode=="route" ? "ENLK" : nil,waypoint:mode=="route" ? "LOCAL FIX" : nil,
                     coordinates:mode=="route" ? SIMD2(68.20,14.20) : nil)
    }
    var atlas=AirbusPanes()
    let first=atlas.update(elapsed:1,data(0))!
    if mode=="turn" {
        guard atlas.update(elapsed:1.01,data(0))==nil else {exit(2)}
        FileHandle.standardOutput.write(Data(atlas.update(elapsed:1.02,data(0.23))!))
    } else {FileHandle.standardOutput.write(Data(first))}
    exit(0)
}

if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--cirrus-vision-rgba" {
    let mode=CommandLine.arguments[2]
    let position=SIMD2(2200.0,-4300.0),altitude=3100.0,heading=147.0
    let f=FlightInstruments(positionY:altitude,groundY:1080,speedMPS:62,climbMPS:0,
        yaw:-heading*Double.pi/180,pitch:0,roll:0,throttle:0.8,rpm:2000,baseLoad:1,load:1,flaps:0)
    var vision=CirrusTerrainVision()
    let chart=vision.update(position:position,altitude:altitude,aglFeet:f.heightFeet,
        heading:heading,elapsed:0,revision:mode=="none" ? nil : "fixture"){ p in
        if mode=="empty" {return nil}
        return 2200+1250*sin(p.x*0.00014)+650*cos(p.y*0.00023)
    }
    if mode=="composite" || mode=="plain" {
        let out=CirrusPFD.render(.init(f,ocean:false),vision:mode=="plain" ? nil : chart)!
        FileHandle.standardOutput.write(Data(out))
    } else if let chart {FileHandle.standardOutput.write(Data(chart.rgba()))}
    exit(0)
}

if CommandLine.arguments.contains("--cirrus-overlay-source") {
    struct Frame:Encodable {
        let heading,bearing:Double;let distance:Double?;let label,weather,target:String;let alert:CirrusNavigation.Alert?
        let vector:SIMD2<Double>;let flash:Bool
        enum CodingKeys:String,CodingKey {case heading,bearing,distance,label,weather,target,alert,vector,flash}
        func encode(to e:Encoder)throws {
            var c=e.container(keyedBy:CodingKeys.self)
            try c.encode(heading,forKey:.heading);try c.encode(bearing,forKey:.bearing);try c.encode(distance,forKey:.distance)
            try c.encode(label,forKey:.label);try c.encode(weather,forKey:.weather);try c.encode(target,forKey:.target)
            try c.encode(alert?.rawValue,forKey:.alert);try c.encode(vector,forKey:.vector);try c.encode(flash,forKey:.flash)
        }
    }
    var rows=[Frame]()
    for i in 0..<144 {
        let coords=SIMD2(Double(i)*111.3,Double(i)*89-2000)
        let route=i%3==0 ? nil : ScenicRoute(waypoints:ScenicRoute.alpine,at:coords,yaw:0,startIndex:i%8)
        let weather=Weather.allCases[i%Weather.allCases.count]
        let f=FlightInstruments(positionY:1800,groundY:i%4<2 ? 1700 : 650,speedMPS:i%7<2 ? 24 : 70,climbMPS:0,
            yaw:-Double(i)*0.05,pitch:0,roll:0,throttle:0.8,rpm:2000,baseLoad:1,load:1,flaps:0)
        let nav=CirrusNavigation.Nav(position:coords,heading:f.headingDegrees,route:route,location:"LOCAL TEST")
        let overlay=CirrusNavigation.Display(nav:nav,flight:f,elapsed:Double(i)*0.07,weather:weather,
               knownGround:i%5 != 0,onGround:i%13==0,reducedFlashes:i%11==0,autopilot:true,selection:4000,target:Double(4000+i*31),altMode:.climb)
        rows.append(.init(heading:f.headingDegrees,bearing:nav.bearing,distance:nav.distanceNM,label:nav.name,
            weather:weather.rawValue,target:overlay.target,alert:overlay.alert,
            vector:CirrusNavigation.point(degrees:nav.bearing-f.headingDegrees,radius:44),flash:overlay.flash))
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.contains("--cirrus-overlay-rgba") {
    let f=FlightInstruments(positionY:1200,groundY:0,speedMPS:24,climbMPS:0,
        yaw:0,pitch:0,roll:0,throttle:0.8,rpm:2000,baseLoad:1,load:1,flaps:0)
    let nav=CirrusNavigation.Nav(position:.zero,heading:f.headingDegrees,route:nil,location:nil)
    let state=CirrusNavigation.Display(nav:nav,flight:f,elapsed:0,weather:.skyClear,knownGround:false,onGround:false,
        reducedFlashes:false,autopilot:true,selection:4000,target:4000,altMode:.climb)
    FileHandle.standardOutput.write(Data(CirrusPFD.render(.init(f,ocean:false),display:state)!));exit(0)
}

if CommandLine.arguments.contains("--cirrus-map-route-source") {
    struct Row:Encodable {let points:[SIMD2<Double>],active:Int,clipped:[[SIMD2<Double>]]}
    var rows=[Row]()
    for i in 0..<48 {
        let point=SIMD2(Double(i)*928-9500,1800-Double(i)*940)
        let r=ScenicRoute(waypoints:ScenicRoute.alpine,at:point,yaw:0,startIndex:i%8)!
        let tour=CirrusMapRoute(route:r,map:.init(position:point,heading:Double(i)*17.3))!
        let q=tour.fixes.map(\.point)
        let clipped=q.indices.map { j -> [SIMD2<Double>] in
            guard let (a,b)=CirrusMapRoute.clip(from:q[j],to:q[(j+1)%q.count]) else {return []}
            return [a,b]
        }
        rows.append(.init(points:q,active:tour.fixes.firstIndex(where:{$0.active})!,clipped:clipped))
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}
if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--cirrus-map-route-rgba" {
    let active=CommandLine.arguments[2]=="route"
    let f=FlightInstruments(positionY:2000,groundY:1500,speedMPS:70,climbMPS:0,
        yaw:0,pitch:0,roll:0,throttle:0.7,rpm:2250,baseLoad:1,load:1,flaps:0)
    let route=active ? ScenicRoute(waypoints:ScenicRoute.alpine,at:.zero,yaw:0,startIndex:2) : nil
    let nav=CirrusNavigation.Nav(position:.zero,heading:0,route:route,location:nil)
    let pixels=CirrusMFD.render(f,map:.init(position:.zero,heading:0),navigation:nav,route:route){_ in nil}!
    FileHandle.standardOutput.write(Data(pixels));exit(0)
}

if CommandLine.arguments.contains("--cirrus-com-position-source") {
    struct Row:Encodable {let station,phase,text:String;let color:Int;let opacity:Double;let indicator:Bool;let coordinate:String?}
    let stations=CabinRadio.Station.allCases
    let phases:[CabinRadio.Phase]=[.off,.connecting,.playing,.error]
    let coords:[SIMD2<Double>?]=[nil,SIMD2(89.999,-179.999),SIMD2(5.005,10.125),SIMD2(-7.005,-8.125),
        SIMD2(-0.0,0.0),SIMD2(-0.0049,0.005),SIMD2(90.01,0),SIMD2(68.2,14.2),SIMD2(5,180.1)]
    var rows=[Row]()
    for i in 0..<360 {
        let sta=stations[(i/4)%stations.count],phase=phases[i%4]
        let r=CirrusComPosition.com(station:sta,phase:phase,elapsed:Double(i)*0.017)
        rows.append(.init(station:sta.rawValue,phase:phase.rawValue,text:r.text,color:r.color,opacity:r.opacity,indicator:r.indicator,
                          coordinate:CirrusComPosition.position(coords[i%coords.count])))
    }
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.contains("--terrain-source-cascade") {
    enum Fixture:Error {case failed}
    actor Attempts {
        var events=[Double]()
        func add(_ x:Double) {events.append(x)}
    }
    struct Row:Encodable {let origin:String?,issue:String?,calls:[Double]}
    let keys=[SurfaceStream.Layer.elevation,.imagery]
    var rows=[Row]()
    for layer in keys {for zoom in [0,14,15,19] {for spent in [0.0,1799.0,1800,1801,3100] {for variant in 0...5 {
        let attempts=Attempts()
        let key=SurfaceStream.Key(address:.init(zoom:zoom,x:0,y:0),layer:layer)
        let payload=Data(repeating:0x65,count:TerrainSourceCascade.rgbBytes)
        do {
            // Deterministic injected time, no sleep or service.
            let start=100.0
            let r=try await TerrainSourceCascade.read(key,clock:variant==1 || variant==2 ?
                ClockOnce.make(start:start,after:start+spent) : {start},
                primary:{_,budget in
                    await attempts.add(budget)
                    if variant==0 {return payload}
                    if variant==2 {throw Fixture.failed}
                    if variant==3 {return Data([1])}
                    if variant==4 {throw CancellationError()}
                    return nil
                },alternate:{_,budget in await attempts.add(budget);return payload})
            rows.append(.init(origin:r?.origin.rawValue,issue:nil,calls:await attempts.events))
        } catch {
            rows.append(.init(origin:nil,issue:error is CancellationError ? "cancelled" : "malformed",calls:await attempts.events))
        }
    }}}}
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

private final class ClockOnce: @unchecked Sendable {
    private let lock=NSLock()
    let start,after:Double
    private var used=false
    init(start:Double,after:Double) {self.start=start;self.after=after}
    func next()->Double {
        lock.lock();defer {lock.unlock()}
        if used {return after};used=true;return start
    }
    static func make(start:Double,after:Double)->TerrainSourceCascade.Clock {
        let clock=ClockOnce(start:start,after:after)
        return {clock.next()}
    }
}

if CommandLine.arguments.contains("--terrain-cascade-weights") {
    var values=[[Double]]()
    for opacity in [0.0,0.2,1] {for y in stride(from:-0.08,through:1.08,by:0.02) {for x in stride(from:-0.08,through:1.08,by:0.02) {
        values.append([x,y,opacity,TerrainCascade.weight(uv:SIMD2(x,y),opacity:opacity)])
    }}}
    FileHandle.standardOutput.write(try JSONEncoder().encode(values));exit(0)
}

if CommandLine.arguments.contains("--terrain-clipmap-source") {
    struct Report:Encodable {let grid,meta,indices:String;let vertexCount,indexCount:Int;let samples:[[[Double]]]}
    let m=TerrainClipmap()
    func digest<T>(_ a:[T])->String {a.withUnsafeBytes {LocalDigest.sha256(Data($0))}}
    var samples=[[[Double]]]()
    for j in 0..<648 {
        let i=j*733 % m.grid.count, g=SIMD2<Double>(m.grid[i]),meta=SIMD4<Double>(m.meta[i])
        let focus=SIMD2(Double(j*739%49_000-24_500)+0.1,Double(j*1031%49_000-24_500)-0.25)
        let p=TerrainClipmap.position(grid:g,cell:meta.x,morph:meta.y,trim:Int(meta.z),level:Int(meta.w),focus:focus)
        samples.append([[g.x,g.y],[meta.x,meta.y,meta.z,meta.w],[focus.x,focus.y],[p.x,p.y]])
    }
    // Explicit trim, outer skirt and negative snapping witnesses.
    for level in 0..<8 {for trim in 0...2 {for focus in [SIMD2(-23.1,22.99),SIMD2(11.5,23),SIMD2(-271.5,-542.75)] {
        let cell=11.5*Double(1<<level),morph=level<7 && trim==0 ? 1.0 : 0
        let g=SIMD2(107.0,-108),p=TerrainClipmap.position(grid:g,cell:cell,morph:morph,trim:trim,level:level,focus:focus)
        samples.append([[g.x,g.y],[cell,morph,Double(trim),Double(level)],[focus.x,focus.y],[p.x,p.y]])
    }}}
    let result=Report(grid:digest(m.grid),meta:digest(m.meta),indices:digest(m.indices),vertexCount:m.grid.count,indexCount:m.indices.count,samples:samples)
    FileHandle.standardOutput.write(try JSONEncoder().encode(result));exit(0)
}

if CommandLine.arguments.count==3,CommandLine.arguments[1]=="--decode-mapzen-fixture" {
    do {
        let png=try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[2]))
        let rgb=try TerrariumPNG.decode(png)
        FileHandle.standardOutput.write(rgb);exit(0)
    } catch {FileHandle.standardError.write(Data("Invalid Terrarium PNG\n".utf8));exit(2)}
}

if CommandLine.arguments.contains("--nasa-night-source") {
    struct Row:Encodable {let coord:SIMD2<Double>;let zoom,left,top:Int;let uv:SIMD2<Double>;let scale:Double;let urls:[String]}
    var rows=[Row]()
    for i in 0..<128 {
        let p=SIMD2(Double(i*293%17000)/100-85,i==127 ? 180 : Double(i*827%36000)/100-180)
        let o=NightLightMosaic(latitude:p.x,longitude:p.y)!
        rows.append(.init(coord:p,zoom:o.zoom,left:o.left,top:o.top,uv:o.uv,scale:o.scale,urls:o.tiles.map {$0.url.absoluteString}))
    }
    let plan=NightLightMosaic(latitude:46.58,longitude:7.98)!
    let bytes=try await plan.load { tile in Data(repeating:UInt8(1+tile.x+tile.y*3),count:65536) }
    for y in 0..<3 {for x in 0..<3 {
        precondition(bytes[(y*256+100)*768+x*256+155]==UInt8(1+x+y*3))
    }}
    do {
        _=try await plan.load {tile in Data(repeating:0,count:tile.x==1 ? 1 : 65536)}
        exit(2)
    } catch {}
    FileHandle.standardOutput.write(try JSONEncoder().encode(rows));exit(0)
}

if CommandLine.arguments.contains("--aircraft-environment-source") {
    struct Probe:Encodable {
        let ray,light,constant,ground,clearSky,radiance:SIMD3<Double>
        let level:Int
        let taps:Int
    }
    struct Event:Encodable {
        let stamp:AircraftEnvironment.Stamp
        let began,success:Bool
    }
    struct Result:Encodable {
        let levels:[AircraftEnvironment.Level];let probes:[Probe];let events:[Event]
        let staleRefused:Bool;let transmission,positions:[Double]
    }
    let probes=(0..<216).map { i -> Probe in
        let level=AircraftEnvironment.levels[i%6]
        let weather=Weather.allCases[(i/6)%6]
        let ray=SIMD3(cos(Double(i)*0.81),Double(i%37)/18-1,sin(Double(i)*0.81))
        let state=AircraftEnvironment.Radiance(weather:weather,enabled:i%11 != 0,effects:true,cockpit:i%3==0,
            coverage:0.62,camera:SIMD3(Double(i*70),Double(i*911%15000),Double(i*(-26))),elevation:Double(i%44)-16,
            azimuth:Double(i*19%360),elapsed:Double(i)*1.65,wind:SIMD2(620,-370))
        let w:(SIMD2<Double>)->SIMD4<Double>={p in SIMD4(0.52+0.43*sin(p.x*43+p.y*30),0.34+0.25*cos(p.y*31),0.65,0.4)}
        let t:(SIMD3<Double>)->SIMD4<Double>={p in SIMD4(0.7+0.27*sin(p.x*55-p.z*11),0.4,0.65,0.5)}
        var taps=0
        let light=AircraftEnvironment.filtered(level,ray:ray) { q,lod in
            taps+=1
            return SIMD3(q.x*q.x+0.11*lod,q.y*q.y+0.07*lod,q.z*q.z+0.031*lod)
        }
        let constant=AircraftEnvironment.filtered(level,ray:ray) { _,_ in SIMD3(0.19,0.7,1.3) }
        let clearSky=SkyRadiance.evaluate(state.sky,ray:ray,disc:false,cirrus:true,weather:w,detail:t)
        let radiance=state.sample(ray,weather:w,detail:t)
        return Probe(ray:ray,light:light,constant:constant,ground:state.ground,clearSky:clearSky,radiance:radiance,level:level.index,taps:taps)
    }
    var cadence=AircraftEnvironment.Cadence()
    let events=(0..<541).map { i -> Event in
        let stamp=AircraftEnvironment.Stamp(weather:Weather.allCases[(i/97)%6].rawValue,
            elevation:7.85+sin(Double(i)*0.17)*2+Double((i%17==0) ? 7:0),azimuth:Double(i%19)*2,
            elapsed:i==131 ? 0 : Double(i)*0.026)
        let ticket=cadence.begin(stamp),ok=i%13 != 0
        if let ticket {cadence.finish(ticket,succeeded:ok)}
        return Event(stamp:stamp,began:ticket != nil,success:ok)
    }
    let new=AircraftEnvironment.Stamp(weather:"test",elevation:1,azimuth:31,elapsed:0)
    let old=cadence.begin(new)!
    cadence.invalidate()
    let replacement=cadence.begin(new)!
    let stale = !cadence.finish(old,succeeded:true) && cadence.committed == nil &&
                cadence.finish(replacement,succeeded:true) && cadence.committed == new
    var positions=[Double]()
    let values=(0..<120).map { i -> Double in
        let key=Daylight.direction(for:SIMD2(Double(i%53)-18,Double(i*59%360)))
        return AircraftEnvironment.transmission(origin:SIMD3(Double(i*11),Double(i*213%6800),Double(i*(-29))),
                                                key:key,top:3500) { p in
            positions += [p.x,p.y,p.z]
            return (sin(p.y*0.0005)+1)*0.019+abs(cos(p.x*0.00073))*0.032
        }
    }
    let result=Result(levels:AircraftEnvironment.levels,probes:probes,events:events,
                      staleRefused:stale,transmission:values,positions:positions)
    print(String(decoding:try JSONEncoder().encode(result),as:UTF8.self));exit(0)
}

if CommandLine.arguments.contains("--aircraft-ibl-source") {
    struct Probe:Encodable {
        let n,v,color,ray,specular,diffuse:SIMD3<Double>
        let material:SIMD4<Double>
        let ao:Double
        let dfg:SIMD2<Double>
    }
    var rows=[Probe]()
    for i in 0..<384 {
        let x=Double(i)
        let a=x*0.19, b=x*0.67, c=x*0.11
        let n=SIMD3<Double>(cos(a)*cos(b),sin(a),cos(a)*sin(b))
        let v=SIMD3<Double>(cos(c)*cos(b+0.71),sin(c),cos(c)*sin(b+0.71))
        let color=SIMD3<Double>(0.18+0.65*abs(cos(b)),0.1+0.75*abs(sin(c)),0.045+0.75*abs(sin(a+b)))
        let t=(1.49-1.0)/(1.49+1.0),f0=i%2==0 ? 0.04:t*t
        let m=SIMD4<Double>(Double(i%38)/37.0,Double(i%15)/14.0,f0,0.82)
        let ao=Double(i%27)/26.0
        func tex(_ p:SIMD3<Double>,_ l:Double)->SIMD3<Double> {
            let a=0.19+p.x*p.x+0.07*l, b=0.33+p.y*p.y+0.011*l, c=0.57+p.z*p.z+0.03*l
            return SIMD3(a,b,c)
        }
        let r=AircraftIBL.solve(view:v,normal:n,color:color,roughness:m.x,metalness:m.y,f0:m.z,intensity:m.w,ao:ao,sample:tex)
        rows.append(Probe(n:n,v:v,color:color,ray:r.ray,specular:r.specular,diffuse:r.diffuse,material:m,ao:ao,dfg:r.dfg))
    }
    print(String(decoding:try JSONEncoder().encode(rows),as:UTF8.self));exit(0)
}

if CommandLine.arguments.contains("--aircraft-density-source") {
    struct Probe:Encodable {
        let values:[Double]
        let density:Double
    }
    let field=CloudField(),detail=CloudMoisture()
    var rows=[Probe]()
    for weather in Weather.allCases {
        let s=weather.style
        let wind=SIMD2(1700.0,-2380.0),hero=SIMD2(1300.0,-1680.0)
        for i in 0..<160 {
            let x=Double(i*171%16000)-8000,z=Double(i*569%20000)-10000
            let y=s.cloudBase-430+Double(i%129)*(s.cloudTop-s.cloudBase+650)/128
            let p=SIMD3(x,y,z),q=p+SIMD3(wind.x,0,wind.y)
            let enabled=i%11 != 0,coverage=0.08+0.9*Double(i%29)/28
            let clear=s.heroClearance*Double(i%13)/12
            let density=field.flightDensity(at:q,enabled:enabled,style:s,coverage:coverage,hero:hero,heroStrength:clear,moisture:detail)
            rows.append(Probe(values:[x,y,z,wind.x,wind.y,hero.x,hero.y,enabled ? 1:0,s.cloudBase,s.cloudTop,
                s.stormDarkening,s.overcastMix,s.imcCoreStrength,coverage,clear],density:density))
        }
    }
    print(String(decoding:try JSONEncoder().encode(rows),as:UTF8.self));exit(0)
}

if CommandLine.arguments.contains("--aircraft-clearcoat-source") {
    struct Probe:Encodable {
        let n,v,l,base,key,got:SIMD3<Double>
        let wet,ao,intensity,roughness:Double
        let isCoated:Bool
    }
    var rows=[Probe]()
    for i in 0..<320 {
        let x=Double(i)
        let a=x*0.13,b=x*0.31
        let n=SIMD3<Double>(0,1,0)
        let v=SIMD3<Double>(sin(a)*0.7,sqrt(1-0.49*sin(a)*sin(a)),0)
        let l=SIMD3<Double>(cos(b)*0.8,0.6,sin(b)*0.8)
        let wet=Double(i%11)/10,ao=Double(i%19)/18,intensity=0.2+Double(i%17)/20
        let r=AircraftIBL.cirrusCoatRoughness(wet:wet),enabled=i%4 != 0
        let base=SIMD3<Double>(0.12+x/1500,0.4,0.22),key=SIMD3<Double>(2.1,1.9,1.1)
        func sample(_ p:SIMD3<Double>,_ lod:Double)->SIMD3<Double> {
            let r=p.x*p.x+0.33*lod+0.09,g=p.y*p.y+0.14*lod+0.09,b=p.z*p.z+0.01*lod+0.09
            return SIMD3(r,g,b)
        }
        let got=AircraftIBL.clearcoat(outgoing:base,normal:n,view:v,light:l,lightColor:key,roughness:r,
                                        amount:enabled ? 0.8:0,ao:ao,intensity:intensity,sample:sample)
        rows.append(Probe(n:n,v:v,l:l,base:base,key:key,got:got,wet:wet,ao:ao,intensity:intensity,roughness:r,isCoated:enabled))
    }
    print(String(decoding:try JSONEncoder().encode(rows),as:UTF8.self));exit(0)
}
