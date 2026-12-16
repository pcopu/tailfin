// Execute the exact pinned original history invalidations and compare the
// native admission + CloudHistory's previous exposure, wind and sequence.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

const root=fileURLToPath(new URL('../../',import.meta.url));
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/atmosphere/atmosphere-system.ts'],{cwd:root,encoding:'utf8'});
const start=source.indexOf('    if (\n      Math.abs(lastSunEl'), end=source.indexOf('    uniforms.uHeroClearPos',start);
assert(start>0&&end>start);
const original=new Function('old','key',`
 let {aircraft:lastAircraft,weather:lastWeather,cameraMode:lastCameraMode,region:lastRegion,
      cloudsActive:lastCloudsActive,sunElevation:lastSunEl,sunAzimuth:lastSunAz}=old;
 const input=key,weatherKey=input.weather,cloudsActive=input.cloudsActive,isImcStorm=weatherKey==='imc-storm';
 const weatherChangedJump=weatherKey!==lastWeather,regionChanged=input.region!==lastRegion;
 const currentStyle={},resolveWeatherStyle=()=>({});let localInCloudSmooth=0,resets=0;
 const resetTemporalHistory=()=>resets++;
 `+source.slice(start,end)+`
 return [resets-(discreteJump?1:0)>0,discreteJump,resets>0];
`);
const tmp=mkdtempSync(join(tmpdir(),'tailfin-original-live-history-'));
try{
 const sample=join(tmp,'main.swift'),app=join(tmp,'check');
 writeFileSync(sample,`
import Foundation
struct Row:Decodable {
    let aircraft,weather:String
    let cameraMode:Int,region:String?
    let cloudsActive:Bool
    let sunElevation,sunAzimuth:Double
    var key:LiveCloudHistoryConditions.Key {
        .init(aircraft:aircraft,weather:weather,camera:cameraMode,region:region,
              cloudActive:cloudsActive,solar:SIMD2(sunElevation,sunAzimuth))
    }
}
var key=LiveCloudHistoryConditions(),texture=CloudHistory()
var output=[[Int]]()
var n=0
for row in try JSONDecoder().decode([Row].self,from:FileHandle.standardInput.readDataToEndOfFile()) {
    let change=key.accept(row.key)!
    if change.resets {texture.reset()}
    texture.advect(x:7,z:-3)
    let frame=texture.begin(position:.zero,rotation:SIMD4(0,0,0,1),viewProjection:.identity)
    output.append([change.sun ? 1:0,change.discrete ? 1:0,change.resets ? 1:0,
        frame.valid ? 1:0,frame.sample,Int(frame.wind.x),Int(frame.wind.y)])
    n+=1
}
let impossible=LiveCloudHistoryConditions.Key(aircraft:"bad",weather:"bad",camera:0,region:nil,
    cloudActive:false,solar:SIMD2(.nan,0))
precondition(key.accept(impossible)==nil)
for h in [false,true] {for c in [false,true] {for i in [false,true] {
  precondition(LiveCloudHistoryConditions.admits(hdr:h,sourceClouds:c,interactive:i)==(h && c && i))
}}}
FileHandle.standardOutput.write(try JSONEncoder().encode(output))
`);
 const core=join(root,'native/Sources/TailfinCore');
 execFileSync('swiftc',[join(core,'CloudHistory.swift'),join(core,'LiveCloudHistoryConditions.swift'),sample,'-o',app]);
 const initial={aircraft:'heavy',weather:'golden-cumulus',cameraMode:0,region:'fjords',cloudsActive:true,sunElevation:14,sunAzimuth:238};
 let current={...initial},cases=[{...current}];
 for(const d of [{sunElevation:14.999},{sunElevation:15.999},{sunAzimuth:240},{sunAzimuth:242.001},
     {cameraMode:1},{cameraMode:1},{weather:'imc-storm'},{cloudsActive:false},{cloudsActive:true},
     {region:null},{region:'fjords'},{aircraft:'light'},{aircraft:'heavy',sunElevation:14,sunAzimuth:359},
     {sunAzimuth:1},{sunAzimuth:1.999},{sunAzimuth:3.999},{}]){
   current={...current,...d};cases.push(current);
 }
 let n=257;
 const rand=()=>((n=Math.imul(n,1664525)+1013904223|0)>>>0)/4294967296;
 for(let j=0;j<8200;j++){
   const toggle=rand(),a=rand(),b=rand();
   let e={...current};
   if(toggle<.17)e.sunElevation+=Math.floor(a*7-2)/2;
   else if(toggle<.33)e.sunAzimuth=(e.sunAzimuth+Math.floor(b*12-4)/2+360)%360;
   else if(toggle<.43)e.cameraMode=Math.floor(a*7);
   else if(toggle<.49)e.cloudsActive=!e.cloudsActive;
   else if(toggle<.53)e.region=e.region===null?'fjords':null;
   else if(toggle<.59)e.aircraft=e.aircraft==='heavy'?'light':'heavy';
   else if(toggle<.63)e.weather=e.weather==='imc-storm'?'golden-cumulus':'imc-storm';
   else if(toggle<.71){e.sunElevation-=1;e.cameraMode=(e.cameraMode+1)%7;}
   cases.push(e);current=e;
 }
 const rows=JSON.parse(execFileSync(app,{input:JSON.stringify(cases),encoding:'utf8',maxBuffer:1_000_000}));
 let changes=0;
 for(let i=0;i<cases.length;i++){
   const want=i===0?[false,false,false]:original(cases[i-1],cases[i]);
   const valid=i!==0&&!want[2];
   assert.deepEqual(rows[i],[...want.map(Number),Number(valid),(i+1)%4096,valid?7:0,valid?-3:0]);
   if(want[2])changes++;
 }
 assert(changes>1000);
 console.log(`${cases.length} original paired history condition changes (${changes} reset), aligned weather/camera/wind and two wraps; no GPU.`);
}finally{rmSync(tmp,{force:true,recursive:true});}
