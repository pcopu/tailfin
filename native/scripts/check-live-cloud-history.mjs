// Execute the exact pinned original history invalidations and compare the
// native admission + CloudHistory's previous exposure, wind and sequence.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {stripTypeScriptTypes} from 'node:module';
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
const cut=source.slice(source.indexOf('  const shiftOrigin ='),source.indexOf('  const resetWeatherOrigin ='));
const applyMovement=new Function('uniforms','moveWeatherFrame','precipitation','lightning','cloudHistory',
 stripTypeScriptTypes(cut,{mode:'strip'})+'\nreturn shiftOrigin;');
const calls=[],uniforms={uWindOffset:{value:{x:0,y:0}},uLightningPos:{value:{x:7,z:9}}};
const move=applyMovement(uniforms,(axis,x,z)=>{axis.x+=x;axis.y+=z;calls.push('offset');},
 {shiftOrigin:()=>calls.push('particles')},{shift:()=>calls.push('flash')},
 {rebase:()=>calls.push('history'),reset:()=>{throw Error('original reset unexpectedly');}});
move(32000,-16);
assert.deepEqual(calls,['offset','particles','flash','history']);
assert.deepEqual(uniforms.uWindOffset.value,{x:32000,y:-16});
assert.deepEqual(uniforms.uLightningPos.value,{x:-31993,z:25});
const native=readFileSync(join(root,'native/Sources/TailfinMetal/main.swift'),'utf8');
const host=native.slice(native.indexOf('        if poleRebase,let kind=proceduralPole'),
                        native.indexOf('        if let pairedRolling {',native.indexOf('        if poleRebase,let kind=proceduralPole')));
assert.match(host,/surface\.relocated\(staged\.surface,gpu:gpu\)[^]*cloudOrigin\+=shift[^]*if !sourceCloudHistory \|\| hdr\?\.rebaseTranslatedHistory\(translation:shift,scale:1,[\s]*resetPending:invalidateLayerHistory\) != true/);
const regenerate=native.slice(native.indexOf('    private func preparePole('),native.indexOf('    private func prepareWorldSurface('));
assert.match(regenerate,/admitsReplacement[^]*let uploaded=try SurfaceMetal\(next,gpu:gpu\)[^]*self\.surface=uploaded[^]*if chartShifted,self\.sourceCloudHistory \{self\.invalidateLayerHistory=true\}/);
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
let projection=CloudHistory.Transform(SIMD4(1.24,0,0,0),SIMD4(0,0.95,0,0),
    SIMD4(0,0,1,1),SIMD4(0,0.5,0.08,0))
var carried=0
for x in [-96000.0,-30001,0,30001,96000] {for z in [-96000.0,-30001,0,30001,96000] {
    let shift=SIMD2(x,z), from=SIMD3(17.25,6281.0,-511.25)
    let rotation=SIMD4<Double>(0,0,0,1),wind=SIMD2(-6753.5,18441.625)
    let actualAdvection=SIMD2(2.0,-1.4)
    let rebased=LiveCloudHistoryConditions.translatedWind(wind,shift:shift,scale:1,resetPending:false)!
    let newOffset=wind+shift+actualAdvection
    var history=CloudHistory()
    let prior=history.begin(position:from,rotation:rotation,viewProjection:projection)
    history.rebase(x:x,z:z)
    history.advect(x:newOffset.x-rebased.x,z:newOffset.y-rebased.y)
    let local=from-SIMD3(x,0,z)
    let next=history.begin(position:local,rotation:rotation,viewProjection:.identity)
    let a=projection.map(SIMD4(from.x,from.y,from.z,1))
    let b=next.previous.map(SIMD4(local.x,local.y,local.z,1))
    precondition(next.valid && next.sample==prior.sample+1 && next.motion==0)
    precondition((0..<4).allSatisfy {abs(a[$0]-b[$0])<1e-10})
    precondition(abs(next.wind.x-actualAdvection.x)<1e-10 && abs(next.wind.y-actualAdvection.y)<1e-10)
    precondition(LiveCloudHistoryConditions.translatedWind(wind,shift:shift,scale:1.001,resetPending:false)==nil)
    precondition(LiveCloudHistoryConditions.translatedWind(wind,shift:shift,scale:1,resetPending:true)==nil)
    carried+=1
}}
precondition(carried==25 && LiveCloudHistoryConditions.translatedWind(nil,shift:.zero,scale:1,resetPending:false)==nil)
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
 console.log(`${cases.length} original paired history condition changes (${changes} reset), aligned weather/camera/wind, two wraps and 25 original translated-history matrix controls; no GPU.`);
}finally{rmSync(tmp,{force:true,recursive:true});}
