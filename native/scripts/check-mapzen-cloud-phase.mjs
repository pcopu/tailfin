/* Pinned original atmospheric relocation on the separate Mapzen geometry lane. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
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
console.log(JSON.stringify({rendered:false,provider:false,originalWindAndHeroMatches:count,maxErrorMetres:max,
  unavailableInputsRejected:4,configurationPermutations:16,displayPermutations:128}));
