/* Pinned original atmospheric relocation on the separate Mapzen geometry lane. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=path=>execFileSync('git',['show',pin+':'+path],{encoding:'utf8'});
const atmosphere=read('src/atmosphere/atmosphere-system.ts'), scene=read('src/app/scene-director.ts');
const uniforms=read('src/atmosphere/atmosphere-uniforms.ts'), world=read('src/world/world-constants.ts');
const start=atmosphere.indexOf('  const resetWeatherOrigin ='),end=atmosphere.indexOf('  const createVolumetricCloudCompositeNode');
const move=uniforms.match(/export function moveWeatherFrame\([^]*?\n\}/)[0].replace('export ','');
const windStep=atmosphere.slice(atmosphere.indexOf('    const stepWindX ='),atmosphere.indexOf('    cloudHistory.advect('));
const dt=atmosphere.match(/const dt = Math.min\(Math.max\(input.dt, 0\), 0.1\);/)[0];
const teleport=scene.slice(scene.indexOf('  const teleportToLocation ='),scene.indexOf('  const flyToRandomLandmark ='));
const wrap=teleport.match(/const wrappedLon = ([^;]+);/)[1].replaceAll('loc.lon','longitude');
const clamp=teleport.match(/const lat = ([^;]+);/)[1].replaceAll('loc.lat','latitude');
const wc=['EARTH_CIRCUMFERENCE_M','METERS_PER_LAT_DEG','DEFAULT_ORIGIN_LAT','DEFAULT_ORIGIN_LON']
  .map(k=>world.split('\n').find(l=>l.startsWith('export const '+k)).replace('export ','')).join('\n');
const cm=uniforms.split('\n').filter(l=>/^export const (?:INV_)?WEATHER_WORLD_SPAN /.test(l))
  .map(l=>l.replace('export ','')).join('\n');
assert.match(teleport,/if \(automatic\) settleWeather\(\);\s*else stepSimulation\(0, state\.lastElapsed\);/);
assert.match(atmosphere.slice(atmosphere.indexOf('  const shiftOrigin ='),start),
             /moveWeatherFrame\(uniforms\.uWindOffset\.value, shiftX, shiftZ\);/);
const reference=new Function('latitude','longitude','ops','wind',[
  wc,cm,
  'const vector=()=>({x:0,y:0,set(x,y){this.x=x;this.y=y;},copy(a){this.set(a.x,a.y);}});',
  'const uniforms={uWindOffset:{value:vector()},uHeroClearPos:{value:vector()}},heroClearAnchorXZ=vector();',
  'const precipitation={reset(){}},lightning={reset(){}},resetTemporalHistory=()=>{};',
  'const THREE={MathUtils:{degToRad:x=>x*(Math.PI/180),clamp:(x,a,b)=>Math.min(b,Math.max(a,x))}};let localInCloudSmooth=1;',
  strip(move),strip(atmosphere.slice(start,end)),
  'resetWeatherOrigin({x:0,z:0},'+clamp+','+wrap+');',
  'return ops.map(([shift,seconds])=>{moveWeatherFrame(uniforms.uWindOffset.value,...shift);',
  'const input={dt:seconds},curWindSpeedX=wind[0],curWindSpeedZ=wind[1];',dt,windStep,
  'return {offset:[uniforms.uWindOffset.value.x*WEATHER_WORLD_SPAN,uniforms.uWindOffset.value.y*WEATHER_WORLD_SPAN],',
  'hero:[heroClearAnchorXZ.x,heroClearAnchorXZ.y]};});',
].join('\n'));
const cli='native/.build/debug/TailfinMetal';
const flag='--check-mapzen-cloud-phase';
const ops=[[[0,0],0],[[32001,4001],.45],[[-33017,2840],.003],[[15.031,-29.92],0]];
let count=0,max=0;
function same(a,b){assert.equal(a.length,b.length);for(let i=0;i<a.length;i++){
 const error=Math.abs(a[i]-b[i]);max=Math.max(max,error);assert(error<1e-8,JSON.stringify([a,b]));
}}
for(const [start,location,mode] of [
 [[46.58,7.98],[46.58,7.98],'off'],
 [[46.58,7.98],[44.58,8.44],'off'],
 [[67.98178,12.90236],[68.009,13.57],'off'],
 [[84.7,179.8],[84.75,-179.9],'original-browser'],
 [[-84.7,-179.8],[-84.75,179.9],'original-browser'],
 [[85.04,180],[85.39,-179.75],'original-browser-continuation'],
 [[-85.04,-180],[-85.39,179.75],'original-browser-continuation'],
 [[85.04,180],[88.5,179.8],'original-browser-continuation'],
 [[-85.04,-180],[-88.5,-179.8],'original-browser-continuation']
]) {
 const observed=JSON.parse(execFileSync(cli,[flag,start.join(','),location.join(','),mode],{encoding:'utf8'}));
 same(observed.location,location);assert.equal(observed.rendered,false);assert.equal(observed.provider,false);
 assert.equal(observed.arrival,'geographicOnly');assert.deepEqual(observed.wind,[20,-14]);
 assert.deepEqual(observed.admissions,Array.from({length:16},(_,i)=>i===7));
 const accepted=Array.from({length:128},(_,mask)=>{
   const yes=bit=>(mask&bit)!==0;
   return (!yes(2)||yes(1)) && (!yes(1)||(yes(4)&&yes(8)&&(yes(16)||yes(64))&&yes(32)));
 });
 assert.deepEqual(observed.displayAdmissions,accepted);
 const expected=reference(...observed.location,ops,observed.wind);
 const base=observed.samples[0].aircraft;
 assert.equal(observed.samples.length,ops.length);
 for (const [i,row] of observed.samples.entries()){
   same(row.hero,expected[i].hero);
   same(row.offset,expected[i].offset.map((v,j)=>v-base[j]));
   same(row.aircraft.map((v,j)=>v+row.offset[j]),expected[i].offset.map((v,j)=>v-row.renderOrigin[j]));
   count++;
 }
}
for(const args of [['85.04,180','86,-180','off'],['-85.04,-180','-86,180','original-browser'],
                   ['45,179','46,180','wrong'],['45,179','91,180','original-browser-continuation']]){
 const r=spawnSync(cli,[flag,...args],{encoding:'utf8'});
 assert.equal(r.status,1);assert.equal(r.stdout,'');
}
let polarSamples=0,polarLaunches=0,polarRefusals=0,polarDisplayLaunches=0,polarDisplayRefusals=0;
const option='--check-polar-atmosphere-option',phase=['--polar-cloud-phase','original-browser'],
  hdr=['--renderer','experimental-hdr','--cloud-field','original'];
const display=['--output-transform','original-browser'],bloom=['--source-bloom','original-browser'];
const displayPermissions=Array.from({length:256},(_,mask)=>{
 const yes=bit=>(mask&bit)!==0;
 return (!yes(2)||yes(1)) && (!yes(1)||(yes(4)&&yes(8)&&(yes(16)||yes(64)||yes(128))&&yes(32)));
});
const geo=read('src/world/geo-math.ts');
const section=(a,b)=>{const i=geo.indexOf(a),j=geo.indexOf(b,i+1);assert(i>=0&&j>i);return geo.slice(i,j);};
const {chart,where}=new Function('const DEG2RAD=Math.PI/180,EARTH_CIRCUMFERENCE_M=40075016.68557849,'+
 'METERS_PER_LAT_DEG=EARTH_CIRCUMFERENCE_M/360,MAX_WEB_MERCATOR_LAT=85.05112878,POLAR_FALLBACK_LAT=85.05;'+
 strip(section('export function clampCPU','export interface ArchipelagoMasks')+
 section('export function wrapLongitudeDeg','export function evaluatePolarElevation')).replaceAll('export function ','function ')+
 '\nreturn {chart:createGlobalGeoTransform,where:worldToGeo};')();
for(const [kind,lat,lon] of [['arctic',85.42,179.9],['arctic',88.5,-179.9],['arctic',89.95,155],
                              ['antarctic',-85.41,-179.9],['antarctic',-88.5,179.9],['antarctic',-89.95,-155]]){
 const a=['--polar-surface',kind,'--polar-origin',[lat,lon].join(',')],sign=lat>0?-1:1;
 const got=JSON.parse(execFileSync(cli,['--check-polar-cloud-phase',kind,[lat,lon].join(',')],{encoding:'utf8'}));
 const steps=[[[0,0],0],[[32001,4001*sign],.45],[[-33017,2840*sign],.003],[[15.031,-29.92],0]];
 assert.equal(got.provider,false);assert.equal(got.rendered,false);
 assert.deepEqual(got.displayAdmissions,displayPermissions);
 assert.equal(Math.sign(got.location[0]),Math.sign(lat));assert(Math.abs(got.location[0])>85.05);
 const location=where(chart(lat,lon),280,-360);
 same(got.location,[location.lat,location.lon]);
 assert.deepEqual(got.reset,got.samples[0]);
 const expected=reference(...got.location,steps,got.wind),base=got.samples[0].aircraft;
 for (const [i,row] of got.samples.entries()){
   same(row.hero,expected[i].hero);same(row.offset,expected[i].offset.map((v,j)=>v-base[j]));
   same(row.aircraft.map((v,j)=>v+row.offset[j]),expected[i].offset.map((v,j)=>v-row.origin[j]));polarSamples++;
 }
 assert.equal(JSON.parse(execFileSync(cli,[option,...a,...hdr])).cloudPhase,undefined);
 const before=JSON.parse(execFileSync(cli,[option,...a,...hdr,...phase]));
 assert.equal(before.cloudPhase,true);assert.equal(before.display,undefined);assert.equal(before.bloom,undefined);polarLaunches++;
 const color=JSON.parse(execFileSync(cli,[option,...a,...hdr,...phase,...display]));
 assert.deepEqual(color,{...before,display:true});
 assert.deepEqual(JSON.parse(execFileSync(cli,[option,...a,...hdr,...phase,...display,...bloom])),{...color,bloom:true});
 polarDisplayLaunches+=2;
 for(const bad of [[...a,...hdr,...display],[...a,...hdr,...phase,...bloom],
   [...a,...hdr,...phase,...display,...display],[...a,...hdr,...phase,...display,...bloom,...bloom],
   [...a,...hdr,...phase,'--output-transform','native-linear']]){
   const fail=spawnSync(cli,[option,...bad],{encoding:'utf8'});assert.equal(fail.status,1);assert.equal(fail.stdout,'');polarDisplayRefusals++;
 }
}
for(const args of [
 ['--polar-surface','arctic',...hdr,...phase],
 ['--polar-surface','arctic','--polar-origin','88,20',...phase],
 ['--polar-surface','arctic','--polar-origin','88,20','--renderer','experimental-hdr','--cloud-field','development',...phase],
 ['--polar-surface','arctic','--polar-origin','-88,20',...hdr,...phase],
 ['--polar-surface','arctic','--polar-origin','88,20',...hdr,...phase,...phase],
 ['--polar-surface','arctic','--polar-origin','88,20',...hdr,'--polar-cloud-phase','legacy']]){
 const bad=spawnSync(cli,[option,...args],{encoding:'utf8'});assert.equal(bad.status,1);assert.equal(bad.stdout,'');polarRefusals++;
}
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(host,/poleChart=standalonePolarCloudChart[^]*restartLiveCloudCoordinates\(anchor:surfaceViewAnchor,arrival:\.geographicOnly\)/);
assert.match(host,/standalonePolarPhase \{location=PolarSurface\.cloudLocation\(poleChart,at:position\)\}/);
assert.match(host,/polarPhase:standalonePolarCloudChart != nil(?=\s*[,)])/);
assert.match(host,/if let standalonePolarCloudChart \{[^]*!liveSourceDisplay \|\| aircraftMoisture != nil/);
assert.match(host,/tracksLiveCamera:Bool \{liveSourceDisplay \|\| liveCloudCamera\}/);
assert.match(host,/liveCameraCloud\(eye:SIMD3<Double>\(eye\),dt:dt,cockpit:cockpit,solar:solarAngles\.x,style:style\)[^]*else \{displayLocalCloud=liveCameraDensity\}/);
console.log(JSON.stringify({rendered:false,provider:false,originalWindAndHeroMatches:count,maxErrorMetres:max,
  unavailableInputsRejected:4,configurationPermutations:16,displayPermutations:128,polarSamples,polarLaunches,polarRefusals,
  polarDisplayPermutations:displayPermissions.length,polarDisplayLaunches,polarDisplayRefusals}));
