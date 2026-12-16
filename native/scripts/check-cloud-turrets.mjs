// Run the pinned original preset selector and blendWeatherStyleInPlace
// against the actual Swift live column. No generated cloudy image.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes as strip} from 'node:module';
import {mkdtempSync,rmSync,writeFileSync,readFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const read=path=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:'+path],{encoding:'utf8'});
const rig=read('src/atmosphere/atmosphere-rig.ts');
const air=read('src/atmosphere/atmosphere-system.ts');
const map=read('src/config/weather.presets.ts');
const volume=read('src/atmosphere/cloud-volume.ts');
const blend=rig.match(/export function blendWeatherStyleInPlace\([^]*?\n\}/)?.[0].replace('export ','');
const lift=air.match(/const highCovTurretLift\s*=\s*[^;]+;/)?.[0];
const dt=air.match(/const dt = Math.min\(Math.max\(input.dt, 0\), 0.1\);/)?.[0];
assert(blend&&lift&&dt);
const makeMap=map.slice(map.indexOf('export const SKY_CLEAR_STYLE:'),map.indexOf('export function isSkyClearWeather'));
const keys=['cloudBase','cloudTop','coverageBias','coverageScale','densityMultiplier','extinctionSigma','overcastMix',
 'stormDarkening','sunVisibility','cirrusStrength','aerialExtinction','rainIntensity','rainWetness','windSpeedX','windSpeedZ',
 'heroClearance','sunIntensityScale','hemiIntensityScale','imcCoreStrength'];
const factory=new Function('rows',[
 strip(makeMap).replaceAll('export ',''),
 'const THREE={MathUtils:{smoothstep:(x,a,b)=>{const t=Math.min(1,Math.max(0,(x-a)/(b-a)));return t*t*(3-2*t);}}};',
 strip(blend),
 'let currentStyle,last;',
 'return rows.map(([weatherKey,coverage,seconds])=>{',
 ' const input={cloudCoverage:coverage,dt:seconds}; ',
 ' const targetStyle=WEATHER_STYLES[weatherKey];',
 ' if(weatherKey!==last){currentStyle={...targetStyle};last=weatherKey;}',
 dt,lift,'blendWeatherStyleInPlace(currentStyle,targetStyle,targetStyle.cloudTop+highCovTurretLift,dt);',
 'return '+JSON.stringify(keys)+'.map(k=>currentStyle[k]);});',
].join('\n'));
const rows=[];
for(const weather of ['golden-cumulus','sky-clear','clear-alpine','thunderstorm','imc-storm','overcast-rain']){
 for(const raw of [.51,.72,.72001,.75,.82,.9,.95,1,.3,.94]){
  for(const dt of [0,.45,.45,.45,.45,.45,.45,1/60,-.2,.025]) rows.push([weather,raw,dt]);
 }
}
for(let cycle=0;cycle<20;cycle++){
 rows.push(['golden-cumulus',.95,0], ...Array(6).fill(['golden-cumulus',.95,.45]));
 rows.push(['golden-cumulus',.15,.016], ['sky-clear',.97,.1], ['imc-storm',.94,.012], ['golden-cumulus',.51,0]);
}
const plateauStart=rows.length;
rows.push(['clear-alpine',.51,0],['golden-cumulus',.95,0], ...Array(100).fill(['golden-cumulus',.95,.1]));
const scope=['native/Sources/TailfinMetal/CloudGraphInputs.swift','native/Sources/TailfinMetal/CloudScenePipeline.swift']
 .map(x=>readFileSync(x,'utf8'));
for(const s of scope){assert.match(s,/s=c\.style/);assert.match(s,/styleOverride:c\.styleOverride/);}
assert.match(scope[0],/weather:SIMD4\(Float\(s\.cloudBase\),Float\(s\.cloudTop\)/);
assert.match(scope[1],/Shape\(base:s\.cloudBase,top:s\.cloudTop/);
assert.match(volume,/Math\.abs\(lastLayerTop - u\.uCloudTop\.value\) > 105/);
assert.match(readFileSync('native/Sources/TailfinCore/CloudCacheSchedule.swift','utf8'),/abs\(old\.top-top\)>105/);
const temp=mkdtempSync(join(tmpdir(),'tailfin-turrets-'));
try {
 const m=join(temp,'main.swift'),exe=join(temp,'probe');
 writeFileSync(m,`
import Foundation
struct Row:Decodable {let weather:String;let raw,dt:Double}
let inRows=try JSONDecoder().decode([Row].self,from:FileHandle.standardInput.readDataToEndOfFile())
var live=LiveCloudTurrets()
let out=inRows.map { row->[Double] in
 let w=live.advance(weather:Weather(rawValue:row.weather)!,rawCoverage:row.raw,seconds:row.dt)
 return [w.cloudBase,w.cloudTop,w.coverageBias,w.coverageScale,w.densityMultiplier,w.extinctionSigma,
         w.overcastMix,w.stormDarkening,w.sunVisibility,w.cirrusStrength,w.aerialExtinction,w.rainIntensity,
         w.rainWetness,w.windX,w.windZ,w.heroClearance,w.sunIntensityScale,w.hemiIntensityScale,w.imcCoreStrength]
}
print(String(decoding:try JSONEncoder().encode(out),as:UTF8.self))
`);
 execFileSync(process.env.SWIFTC??'swiftc',['native/Sources/TailfinCore/Atmosphere.swift','native/Sources/TailfinCore/WeatherStyle.swift',m,'-o',exe]);
 const actual=JSON.parse(execFileSync(exe,[],{input:JSON.stringify(rows.map(([weather,raw,dt])=>({weather,raw,dt}))),maxBuffer:1_000_000}));
 const expected=factory(rows);
 let worst=0;
 for(let i=0;i<rows.length;i++){
   for(let j=0;j<keys.length;j++){worst=Math.max(worst,Math.abs(actual[i][j]-expected[i][j]));}
   assert(actual[i][1]>=actual[i][0]);
 }
 assert(worst<1e-9);
 const initial=actual[plateauStart+1][1],six=actual[plateauStart+7][1],stable=actual.at(-1)[1];
 assert(initial===8400&&Math.abs(six-(8400+3000*(1-Math.exp(-2.04))))<1e-8
        &&Math.abs(stable-11400)<1e-8);
 console.log(`${rows.length} pinned original cloud-column updates × ${keys.length} optical fields, max delta ${worst}; ${initial} m → ${six} m after six settles → ${stable} m. Shared >105 m cache threshold; no render.`);
} finally {rmSync(temp,{recursive:true,force:true});}
