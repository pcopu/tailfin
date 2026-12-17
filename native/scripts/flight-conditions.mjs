/* Exercise the pinned browser's actual Conditions and M/T actions against Swift. */
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const upstream=p=>execFileSync('git',['show',pin+':src/'+p],{encoding:'utf8'});
const director=upstream('app/scene-director.ts');
const app=upstream('ui/menu/FlightOptions.tsx');
const section=app.slice(app.indexOf('export function Conditions'),app.indexOf('function isLayer'));
assert.match(section,/if \(next\) h\.setWeather\(next\)/);
assert.match(section,/onChange=\{h\.setAtlasWeather\}/);
assert.match(section,/onValue=\{\(e\) => h\.setTimeOfDay\(e\)\}/);
assert.match(section,/onValue=\{\(a\) => h\.setTimeOfDay\(p\.sunElevation, a\)\}/);
assert.match(section,/step=\{0.5\}[\s\S]+step=\{1\}[\s\S]+step=\{0.01\}/);
assert.match(section,/disabled=\{p\.weather === 'sky-clear'\}[\s\S]+onValue=\{h\.setCloudCoverage\}/);
assert.match(upstream('ui/menu/FlightMenu.tsx'),/onCancel=\{[\s\S]+?\)\s*close\(\)/);
const source=stripTypeScriptTypes(upstream('config/weather.presets.ts')).replaceAll('export ','');
const presets=Function(source+'\nreturn { WEATHER_OPTIONS,TIME_OF_DAY_PRESETS,SOLAR_MIN_DEG,SOLAR_MAX_DEG };')();
const all=Object.keys(presets),args=all.map(k=>presets[k]);
const slice=(a,b)=>director.slice(director.indexOf('  const '+a+' ='),director.indexOf('  const '+b+' ='));
const setters=stripTypeScriptTypes(slice('settleWeather','teleportToLocation')+
  slice('setTimeOfDay','setAutopilot')+slice('cycleWeather','cycleRadio'));
const arrivalCode=director.match(/setAtlasWeather: \(atlasWeather\) => ([^\n]+),/)[1];
const make=Function(...all,'params',`
  let effect=0, settle=0, reset=0, updates=0, steps=0;
  const THREE={MathUtils:{clamp:(x,a,b)=>Math.max(a,Math.min(b,x))}};
  const syncParams=patch=>{Object.assign(params,patch);};
  const camera={},flightDynamics={},state={lastElapsed:3},callbacks=undefined;
  const atmosphere={resetTemporalHistory:()=>{reset++;},update:({dt,elapsed})=>{
    if(dt!==0.45||elapsed!==3) throw Error('Changed reference settle schedule');
    updates++;
  }};
  const stepSimulation=(dt,elapsed)=> {
    if(dt!==0||elapsed!==3)throw Error('Expected held source simulation');
    steps++;
  };
  ${setters};
  const weather=()=>{effect=1;settle++;};
  return {row([action,value]) {
    const before=steps;
    switch(action) {
      case 'W':setWeather(value);weather();break;
      case 'P':{const p=TIME_OF_DAY_PRESETS.find(p=>p.id===value);setTimeOfDay(p.sunElevation,p.sunAzimuth);effect=2;break;}
      case 'M':cycleWeather();weather();break;
      case 'T':cycleTimeOfDay();effect=2;break;
      case 'E':setTimeOfDay(Math.round((THREE.MathUtils.clamp(value,SOLAR_MIN_DEG,SOLAR_MAX_DEG)-SOLAR_MIN_DEG)*2)/2+SOLAR_MIN_DEG);effect=2;break;
      case 'D':setTimeOfDay(params.sunElevation,Math.round(THREE.MathUtils.clamp(value,0,359)));effect=2;break;
      case 'C':
        if(params.weather!=='sky-clear') {setCloudCoverage(Math.round(THREE.MathUtils.clamp(value,0.05,0.95)*100)/100);effect=3;}
        else effect=0;
        break;
      case 'A':{const atlasWeather=!!value;${arrivalCode};effect=4;break;}
      case 'X':effect=0;break; // Dismiss/reopen the menu: no reverse setter in original.
      default:throw Error(action);
    }
    const day=TIME_OF_DAY_PRESETS.find(p=>p.sunElevation===params.sunElevation&&p.sunAzimuth===params.sunAzimuth);
    if(settle!==reset||updates!==settle*6||steps-before!==(effect>0&&effect<4 ? 1 : 0))
      throw Error('Changed reference phase advancement or held update count');
    return [effect,params.weather,params.sunElevation,params.sunAzimuth,params.cloudCoverage,+params.atlasWeather,day?.id??'custom',settle];
  }};
`);
const sequences=[];
for(const w of presets.WEATHER_OPTIONS)for(const p of presets.TIME_OF_DAY_PRESETS) {
  sequences.push([w.id,p.sunElevation,p.sunAzimuth,0.51,true,[
    ['C',.937],['D',359.7],['E',-3.25],['X',0],['A',1],['M',0],['X',0],['T',0],['T',0],
    ['A',1],['W','sky-clear'],['C',.8],['M',0],['P',p.id],['E',100],['D',-1],['C',1],['A',1],['X',0],
  ]]);
}
for(let i=0;i<270;i++)sequences.push(['golden-cumulus',-12+(i*71%308)/4,(i*139%3600)/10,.93,false,[
    ['T',0],['A',1],['D',i%360],['X',0],['E',-12+(i*17%308)/4],['T',0],['C',.05],['M',0],
]]);
const wanted=sequences.map(([weather,sunElevation,sunAzimuth,cloudCoverage,atlasWeather,events])=>{
  const state=make(...args,{weather,sunElevation,sunAzimuth,cloudCoverage,atlasWeather});
  return events.map(row=>state.row(row));
});
const temp=mkdtempSync(join(tmpdir(),'tailfin-conditions-'));
try {
  const runner=join(temp,'main.swift'),exe=join(temp,'conditions');
  writeFileSync(runner,`
import Foundation
var lines:[[[Any]]]=[]
while let raw=readLine() {
    let f=try! JSONSerialization.jsonObject(with:Data(raw.utf8)) as! [Any]
    var current=FlightConditions(weather:Weather(rawValue:f[0] as! String)!,
        sun:SIMD2(f[1] as! Double,f[2] as! Double),coverage:f[3] as! Double,automatic:f[4] as! Bool)
    var out:[[Any]]=[],settle=0
    for row in f[5] as! [[Any]] {
        let event:FlightConditions.Action?
        switch row[0] as! String {
        case "W":event = .weather(Weather(rawValue:row[1] as! String)!)
        case "P":event = .preset(Daylight(rawValue:row[1] as! String)!)
        case "M":event = .nextWeather
        case "T":event = .nextTime
        case "E":event = .elevation(row[1] as! Double)
        case "D":event = .direction(row[1] as! Double)
        case "C":event = .coverage(row[1] as! Double)
        case "A":event = .automaticallyOnArrival(row[1] as! Int != 0)
        default:event=nil
        }
        var effect=0
        switch event.flatMap({current.apply($0)}) {
        case .settleWeather?:effect=1;settle+=1
        case .sun?:effect=2
        case .coverage?:effect=3
        case .arrivalOnly?:effect=4
        case nil:break
        }
        out.append([effect,current.weather.rawValue,current.sun.x,current.sun.y,current.coverage,current.automatic ? 1 : 0,
                    current.selectedPreset?.rawValue ?? "custom",settle])
    }
    lines.append(out)
}
let original=FlightConditions(weather:.goldenCumulus,sun:SIMD2(13,235),coverage:0.81,automatic:true)
var invalid=original
for event:FlightConditions.Action in [.elevation(.nan),.direction(.infinity),.coverage(-.infinity)] {
    precondition(invalid.apply(event)==nil && invalid.sun==original.sun && invalid.coverage==original.coverage && invalid.automatic)
}
print(String(decoding:try! JSONSerialization.data(withJSONObject:lines),as:UTF8.self))
`);
  const core='native/Sources/TailfinCore/';
  execFileSync('swiftc',[runner,...['Atmosphere','WeatherStyle','FlightConditions'].map(n=>core+n+'.swift'),'-o',exe]);
  const got=JSON.parse(execFileSync(exe,{input:sequences.map(r=>JSON.stringify(r)).join('\n')}));
  assert.deepEqual(got,wanted);
  const metal='native/Sources/TailfinMetal/';
  const main=readFileSync(metal+'main.swift','utf8');
  const view=readFileSync(metal+'NativeFlightHub.swift','utf8');
  const modal=view.slice(view.indexOf('let result=box.runModal()'));
  assert.match(view,/displayConditions\(onConditions\(action\)\)/);
  assert.match(view,/\[elevation,azimuth,coverage\] \{slider\.isContinuous=true\}/);
  assert.ok(/onConditions:changeFlightConditions(?:,|\))/.test(main),"Conditions must reach the live scene");
  assert.match(main,/case \.daylight: changeFlightConditions\(\.nextTime\)/);
  assert.match(main,/case \.weather: changeFlightConditions\(\.nextWeather\)/);
  assert.match(main,/case \.settleWeather:\s+weather=current\.weather\s+settleLiveCloudWeather\(\)/);
  assert.doesNotMatch(modal,/changeConditions\(|onConditions\(|next\.(weather|sun|coverage|atlasWeather|daylight)/);
  console.log(`${sequences.length} pinned original menu/shortcut journeys, ${got.flat().length} exact rows; settled once per weather event, never on close.`);
} finally {rmSync(temp,{recursive:true,force:true});}
