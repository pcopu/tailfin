import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=path=>execFileSync('git',['show',pin+':'+path],{encoding:'utf8'});
const atmosphere=read('src/atmosphere/atmosphere-system.ts'), scene=read('src/app/scene-director.ts');
const uniforms=read('src/atmosphere/atmosphere-uniforms.ts'), world=read('src/world/world-constants.ts');
const presets=read('src/config/weather.presets.ts');
const start=atmosphere.indexOf('  const resetWeatherOrigin ='),end=atmosphere.indexOf('  const createVolumetricCloudCompositeNode');
const move=uniforms.match(/export function moveWeatherFrame\([^]*?\n\}/)[0].replace('export ','');
const windStep=atmosphere.slice(atmosphere.indexOf('    const stepWindX ='),atmosphere.indexOf('    cloudHistory.advect('));
const dt=atmosphere.match(/const dt = Math.min\(Math.max\(input.dt, 0\), 0.1\);/)[0];
const settle=scene.slice(scene.indexOf('  const settleWeather ='),scene.indexOf('  const teleportToLocation ='));
const count=Number(settle.match(/for \(let i = 0; i < (\d+); i \+= 1\)/)[1]);
const requested=Number(settle.match(/dt: ([\d.]+),/)[1]);
const teleport=scene.slice(scene.indexOf('  const teleportToLocation ='),scene.indexOf('  const flyToRandomLandmark ='));
const wrap=teleport.match(/const wrappedLon = ([^;]+);/)[1].replaceAll('loc.lon','longitude');
const clamp=teleport.match(/const lat = ([^;]+);/)[1].replaceAll('loc.lat','latitude');
const worldConstants=['EARTH_CIRCUMFERENCE_M','METERS_PER_LAT_DEG','DEFAULT_ORIGIN_LAT','DEFAULT_ORIGIN_LON']
  .map(key=>world.split('\n').find(line=>line.startsWith('export const '+key)).replace('export ','')).join('\n');
const weatherConstants=uniforms.split('\n').filter(line=>/^export const (?:INV_)?WEATHER_WORLD_SPAN /.test(line))
  .map(line=>line.replace('export ','')).join('\n');
const reset=new Function('latitude','longitude','aircraft','style',[
  worldConstants,weatherConstants,
  'const vector=()=>({x:0,y:0,set(x,y){this.x=x;this.y=y;},copy(a){this.set(a.x,a.y);}});',
  'const uniforms={uWindOffset:{value:vector()},uHeroClearPos:{value:vector()}},heroClearAnchorXZ=vector();',
  'const precipitation={reset(){}},lightning={reset(){}},resetTemporalHistory=()=>{};',
  'const THREE={MathUtils:{degToRad:x=>x*(Math.PI/180),clamp:(x,a,b)=>Math.min(b,Math.max(a,x))}}; let localInCloudSmooth=1;',
  strip(move),strip(atmosphere.slice(start,end)),
  'resetWeatherOrigin({x:aircraft[0],z:aircraft[1]},'+clamp+','+wrap+');',
  'const geographic=[uniforms.uWindOffset.value.x*WEATHER_WORLD_SPAN,uniforms.uWindOffset.value.y*WEATHER_WORLD_SPAN];',
  'const input={dt:'+requested+'},curWindSpeedX=style.windSpeedX,curWindSpeedZ=style.windSpeedZ;',
  dt,'for(let i=0;i<'+count+';i++){'+windStep+'}',
  'return {geographic,hero:[heroClearAnchorXZ.x,heroClearAnchorXZ.y],',
  'wind:[uniforms.uWindOffset.value.x*WEATHER_WORLD_SPAN,uniforms.uWindOffset.value.y*WEATHER_WORLD_SPAN],',
  'settleSteps:'+count+',requestedStep:'+requested+',timePerStep:dt,weatherTextureSpan:WEATHER_WORLD_SPAN};',
].join('\n'));
const startPreset=presets.indexOf('export const SKY_CLEAR_STYLE:'),endPreset=presets.indexOf('export function isSkyClearWeather');
const styles=new Function(strip(presets.slice(startPreset,endPreset)).replaceAll('export ','')+'return WEATHER_STYLES;')();
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--cloud-launch-phases']));
assert.equal(rows.length,54);
let maxError=0;
for(const row of rows){
  const actual=row.phase,expected=reset(row.latitude,row.longitude,row.aircraft,styles[row.weather]);
  for(const key of ['geographic','hero','wind'])for(let j=0;j<2;j++){
    const error=Math.abs(actual[key][j]-expected[key][j]);maxError=Math.max(maxError,error);
    assert(error<1e-8,key+' '+row.weather+' @ '+row.latitude+','+row.longitude);
  }
  for(const key of ['settleSteps','requestedStep','timePerStep','weatherTextureSpan'])assert.equal(actual[key],expected[key]);
}
const lofoten=rows.find(r=>r.latitude===67.98178&&r.weather==='golden-cumulus').phase;
assert(Math.abs(lofoten.wind[0]-lofoten.geographic[0]-12)<1e-8);
assert(Math.abs(lofoten.wind[1]-lofoten.geographic[1]+8.4)<1e-8);
console.log('54 pinned geographic weather-phase cases; exact clamped 6-step advection and untouched hero anchor, max error '+maxError+' m.');
