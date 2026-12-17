import {withoutVerifiedStormCue} from './strict-cloud-storm-source.mjs';
import {withoutVerifiedTurretReader} from './strict-survey-projection-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';

const baseline='99b424ad9d9d566c4271555bc8e352e809b42eb3',pin='522c6550e0181cd64bef41434d4a724f6037a105';
const dir='native/Sources/TailfinMetal/';
const core='native/Sources/TailfinCore/';
const git=(ref,p)=>execFileSync('git',['show',ref+':'+p]);
const original=(p,sha)=>{
 const b=git(pin,p);
 assert.equal(createHash('sha1').update('blob '+b.length+'\0').update(b).digest('hex'),sha);
 return b.toString();
};
const constants=original('src/config/constants.ts','43d1963bb37aabc86366c916a0845836026f3051');
const director=original('src/app/scene-director.ts','940770ecec08a9c1415e108f6a8909ec05e9331c');
const opening=original('src/app/create-flight.ts','3d2fa3594add7e66d06d62d47c62f106ea21c616');
const stock=constants.match(/export const DEFAULT_FLIGHT_SETTINGS[^=]*= \{([^]*?)\n\};/)[1];
const solar=[Number(stock.match(/sunElevation: (\d+),/)[1]),Number(stock.match(/sunAzimuth: (\d+),/)[1])];
assert.deepEqual(solar,[12,318]);
assert.match(stock,/weather: 'golden-cumulus'/);assert.match(stock,/cloudCoverage: 0.51,/);
assert.match(director,/const reset = \(\) => \{[\s\S]*?syncParams\(\{\s*\.\.\.DEFAULT_FLIGHT_SETTINGS,\s*aircraft: params\.aircraft,[\s\S]*?atmosphere\.resetWeatherOrigin\(flightDynamics\.aircraftPosition, 46\.58, 7\.98\);\s*settleWeather\(\);/);
assert.match(opening,/atmosphere.update\(\{[\s\S]*?sunElevation: params.sunElevation,\s*sunAzimuth: params.sunAzimuth,\s*cloudCoverage: params.cloudCoverage,/);
assert.match(opening,/stepSimulation\(1 \/ 60, 0\);\s*callbacks/);

const hostPath=dir+'main.swift',host=readFileSync(hostPath,'utf8'),old=git(baseline,hostPath).toString();
const helper=readFileSync(dir+'StrictOfflineSolarDefaults.swift','utf8');
assert.match(helper,/guard strict,!prepared,current==nil else \{return nil\}\s*return SIMD2\(12,318\)/);
const start=/        offlineRenderer=renderer\n        seedStrictOfflineSolarDefault\(\)\n        restartStrictRenderCloudPhase\(anchor:openingFlyby\?\.anchor \?\? surfaceViewAnchor,/;
const seed=/    private func seedStrictOfflineSolarDefault\(\) \{\n        if let sun=StrictOfflineSolarDefaults\.missingSun\(strict:offlineRenderer == \.strictHDR,\n            prepared:openingFlyby != nil \|\| sourceAlpineEntry != nil,current:flybySun\) \{flybySun=sun\}\n    \}\n\n/;
const reset=/        else \{\n            if offlineRenderer == \.strictHDR \{seedStrictOfflineSolarDefault\(\)\}\n            restartLiveCloudCoordinates\(anchor:surfaceViewAnchor,arrival:\.geographicOnly,strictArrival:\.restoredWeather\)\n        \}\n    \}\n    private func cutCamera/;
function exactOutside(text){
 for(const r of [start,seed,reset])assert.match(text,r);
 return text.replace(start,'        offlineRenderer=renderer\n        restartStrictRenderCloudPhase(anchor:openingFlyby?.anchor ?? surfaceViewAnchor,')
  .replace(seed,'')
  .replace(reset,'        else {restartLiveCloudCoordinates(anchor:surfaceViewAnchor,arrival:.geographicOnly,strictArrival:.restoredWeather)}\n    }\n    private func cutCamera')===old;
}
assert(exactOutside(withoutVerifiedStormCue(host,'host')));
assert.match(host,/guard renderer.admits\(paired:[\s\S]*?offlineRenderer=renderer\s*seedStrictOfflineSolarDefault\(\)\s*restartStrictRenderCloudPhase/);
assert.match(host,/clearFlightInput\(\);flybySun=nil;flybyCoverage=nil[\s\S]{0,260}if let openingFlyby \{applyFlyby\(openingFlyby,cloudArrival:openingWeatherArrival,strictArrival:\.restoredWeather\)\}\s*else if sourceAlpineEntry != nil \{activateSourceAlpine\(reset:true\)\}\s*else \{\s*if offlineRenderer == \.strictHDR \{seedStrictOfflineSolarDefault\(\)\}/);
assert.match(host,/weather=flyby.weather;flybyCoverage=flyby.coverage;flybySun=flyby.sun/);
assert.match(host,/let solarAngles=flybySun \?\? daylight.anglesDegrees/);
assert.match(host,/let light=flybySun.map\(Daylight.direction\(for:\)\) \?\? daylight.direction/);
assert.match(host,/Conditions\(weather:weather,daylight:daylight,solarOverride:flybySun,/);
assert.match(host,/var current=FlightConditions\(weather:weather,sun:flybySun \?\? daylight.anglesDegrees,[\s\S]*?case \.sun:[\s\S]{0,500}flybySun=current.sun/);
for(const p of [dir+'SourceAlpineEntry.swift',dir+'CloudScenePipeline.swift',core+'OfflineFlightLibrary.swift',
 core+'FlightConditions.swift',core+'WeatherStyle.swift',dir+'SceneryCapture.swift']){
 const actual=readFileSync(p);
 assert.deepEqual(p.endsWith('CloudScenePipeline.swift')?Buffer.from(withoutVerifiedTurretReader(actual.toString())):actual,
  git(baseline,p));
}
for(const [from,to] of [
 ['prepared:openingFlyby != nil || sourceAlpineEntry != nil','prepared:false'],
 ['current:flybySun) {flybySun=sun}','current:nil) {flybySun=sun}'],
 ['if offlineRenderer == .strictHDR {seedStrictOfflineSolarDefault()}','if offlineRenderer != .strictHDR {seedStrictOfflineSolarDefault()}'],
]){
 assert(host.includes(from));
 assert.throws(()=>exactOutside(host.replace(from,to)));
}
assert.equal(exactOutside(host.replace('        let solarAngles=flybySun ?? daylight.anglesDegrees',
 '        let solarAngles=daylight.anglesDegrees')),false);
const shaderDefaults=helper.match(/guard ([^\n]+) else \{return nil\}\s*return SIMD2\((\d+),(\d+)\)/);
const selector=new Function('strict','prepared','current','if(!('+shaderDefaults[1].replaceAll(',', '&&').replace('nil','null')+
 '))return null;return ['+shaderDefaults[2]+','+shaderDefaults[3]+'];');
let states=0,admitted=0;
for(const strict of [false,true])for(const atlas of [false,true])for(const alpine of [false,true])
for(const selected of [null,[0,0],[52,180],[-12,278]]){
 const got=selector(strict,atlas||alpine,selected),should=strict&&!atlas&&!alpine&&!selected;
 assert.deepEqual(got,should?solar:null);if(got)admitted++;states++;
}
const up=x=>Math.sin(x*Math.PI/180);
console.log(JSON.stringify({pinnedSun:solar,oldMidday:[52,180],sourceDirectUp:up(12),legacyDirectUp:up(52),
 states,admitted,sourceMutationsRefused:4,exactOutside:true,rendered:false}));

if(process.argv.includes('--linked')){
 const build=resolve(process.env.TAILFIN_BUILD??'native/.build/debug'),objects=join(build,'TailfinCore.build');
 const tmp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-offline-solar-')));
 try {
  const app=join(tmp,'fixture');
  execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I','native/Sources/CZlib',
   '-o',app,dir+'StrictOfflineSolarDefaults.swift','native/scripts/strict-offline-solar-default-fixture.swift',
    ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
  const report=JSON.parse(execFileSync(app,{encoding:'utf8',timeout:15000}));
  assert.deepEqual([report.states,report.sourceDefault,report.preservedSelections,report.resetControls,report.rendered],
   [32,1,24,8,false]);
  assert(Math.abs(report.sourceDirectUp-up(12))<1e-15&&Math.abs(report.legacyDirectUp-up(52))<1e-15);
  console.log(JSON.stringify(report));
 }finally{rmSync(tmp,{recursive:true,force:true});}
}
