// Camera exposure light response, not a Metal/PNG test. Reuses the actual
// production filter body with the original scoped atmosphere source.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const up=path=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:'+path],{encoding:'utf8'});
const air=up('src/atmosphere/atmosphere-system.ts'),rig=up('src/atmosphere/atmosphere-rig.ts');
const initial=air.match(/let localInCloudSmooth = ([^;]+);/)[1];
const dt=air.match(/const dt = Math.min\(Math.max\(input.dt, 0\), 0.1\);/)[0];
const shift=air.match(/if \(weatherChangedJump\) \{[^]*?(localInCloudSmooth = [^;]+;)/)[1];
const update=air.slice(air.indexOf('    if (cloudsActive) {\n      const rawLocalInCloud'),
  air.indexOf('    uniforms.uLocalInCloud.value = localInCloudSmooth;'));
assert.match(air,/input\.camera\.getWorldPosition\(_camPos\);/);
assert.match(update,/sampleCloudDensityCPU\(_camPos\.x, _camPos\.y, _camPos\.z, input\.elapsed\)/);
const reset=air.slice(air.indexOf('  const resetWeatherOrigin ='),air.indexOf('  const createVolumetricCloudCompositeNode'));
assert.match(reset,/localInCloudSmooth = 0;/);
assert.doesNotMatch(reset,/lastWeather\s*=/);
const observe=new Function('rows',`
  const initCloudsActive=false,initWeather='sky-clear',_camPos={x:1,y:2,z:3};
  let localInCloudSmooth=${initial},last=null;
  return rows.map(row=>{
    if(row.reset) localInCloudSmooth=0;
    const cloudsActive=row.enabled, isImcStorm=cloudsActive&&row.weather==='imc-storm';
    if(last!==row.weather) { ${shift} last=row.weather; }
    const input={dt:row.seconds,elapsed:0},sampleCloudDensityCPU=()=>row.measured;
    ${dt}
    ${update}
    return localInCloudSmooth;
  });
`);
const exposure=new Function('sun','localInCloud','skyCover','inside',`
  const input={sunElevation:sun},interior=inside;
  const THREE={MathUtils:{smoothstep:(v,a,b)=>{const t=Math.min(1,Math.max(0,(v-a)/(b-a)));return t*t*(3-2*t);}}};
  const ceilingCompensation=skyCover*THREE.MathUtils.smoothstep(sun,-5,11);
  return ${rig.match(/renderer\.toneMappingExposure =\s*([^;]+);/)[1]};
`);
const rows=[];
const regimes=['sky-clear','golden-cumulus','imc-storm','thunderstorm','overcast-rain','clear-alpine'];
for(let lane=0;lane<64;lane++){
 const weather=regimes[lane%regimes.length];
 for(let row=0;row<32;row++){
   const enabled=row%11!==2&&weather!=='sky-clear';
   const reset=row===0||row===12||row===27;
   const selected=row===12?regimes[(lane+2)%regimes.length]:weather;
   rows.push({weather:selected,enabled,reset,
     seconds:[0,.45,1/60,.1,-.3,.072][(lane+row)%6],
     measured:((lane*19+row*13)%101)/100,
     sun:[-25,-10,-5,0,8,11,14,66][(lane+row)%8],
     skyCover:((2*lane+row)%101)/100,cockpit:row%3===1});
 }
}
const core=readFileSync('native/Sources/TailfinCore/AircraftEnvironment.swift','utf8');
const filter=core.slice(core.indexOf('    public struct LocalCloud:Sendable {'),core.indexOf('    public static func lightDirection'));
const integration=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(integration,/liveCameraCloud\(eye:SIMD3<Double>\(eye\),dt:dt,cockpit:cockpit,solar:solarAngles.x(?:,style:style)?\)[^]*?hdrPolicy.begin\(\)/);
assert.match(integration,/field\.flightDensity\(at:eye\+SIMD3\(offset.x,0,offset.y\)/);
assert.match(integration,/else \{displayLocalCloud=liveCameraDensity\}/);
assert.match(integration,/displayStatus=liveSourceDisplay/);
const ap=mkdtempSync(join(tmpdir(),'tailfin-live-display-'));
try {
 const main=join(ap,'main.swift'), binary=join(ap,'probe');
 writeFileSync(main,`
import Foundation
enum Probe {
${filter}
}
struct Row:Decodable {
 let weather:String
 let enabled,reset,cockpit:Bool
 let seconds,measured,sun,skyCover:Double
}
let rows=try JSONDecoder().decode([Row].self,from:FileHandle.standardInput.readDataToEndOfFile())
var filter=Probe.LocalCloud()
let values=rows.map { row->[Double] in
 if row.reset {filter.resetGeographicPhase()}
 let local=filter.step(weather:Weather(rawValue:row.weather)!,enabled:row.enabled,seconds:row.seconds,measured:row.measured)
 return [local,FlightDisplayTransform.originalBrowser.exposure(sunElevation:row.sun,cameraInCloud:local,skyCover:row.skyCover,cockpit:row.cockpit)!]
}
let permissions=(0..<64).map { set in
 func b(_ i:Int)->Bool {set & (1<<i) != 0}
 return FlightDisplayTransform.admitsLive(output:b(0),bloom:b(1),hdr:b(2),originalClouds:b(3),localPair:b(4),geographicWeather:b(5))
}
struct ProbeResult:Encodable {let values:[[Double]];let permissions:[Bool]}
print(String(decoding:try JSONEncoder().encode(ProbeResult(values:values,permissions:permissions)),as:UTF8.self))
`);
 execFileSync(process.env.SWIFTC??'swiftc',['native/Sources/TailfinCore/Atmosphere.swift',
   'native/Sources/TailfinCore/FlightDisplayTransform.swift',main,'-o',binary]);
 const actual=JSON.parse(execFileSync(binary,[],{input:JSON.stringify(rows)}));
 const locals=observe(rows);
 let max=0;
 for(let i=0;i<rows.length;i++){
   const r=rows[i],original=[locals[i],exposure(r.sun,locals[i],r.skyCover,r.cockpit)];
   actual.values[i].forEach((x,j)=>{max=Math.max(max,Math.abs(x-original[j]));});
 }
 assert(max<1e-12);
 for(let i=0;i<64;i++)assert.equal(actual.permissions[i],i%4===0||i===61||i===63);
 console.log(`${rows.length} source camera filter/exposure frames (wet, clear, IMC, cropped time, geographic re-seed), maximum error ${max}; 64 gated launch combinations.`);
} finally {rmSync(ap,{recursive:true,force:true});}
