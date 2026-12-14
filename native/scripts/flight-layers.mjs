import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=f=>execFileSync('git',['show',pin+':'+f],{encoding:'utf8'});
const read=f=>stripTypeScriptTypes(get(f),{mode:'strip'}).replace(/^import[^;]+;\s*/gm,'').replaceAll('export ','');
const toggle=new Function(read('src/app/flight-layers.ts')+';return buildFlightLayerToggles;')();
const atmosphere=get('src/atmosphere/atmosphere-system.ts');
const cloudRules=['cloudsActive','isImcStorm','electric'].map(key=>atmosphere.match(new RegExp('const '+key+' = [^;]+;'))[0]);
const skyRain=atmosphere.match(/uniforms\.uRainColumn\.value\s*=\s*([^;]+);/)[1];
const flight=get('src/app/create-flight.ts');
const audioExpression=flight.match(/state\.weatherFxVisible \? rainIntensity : 0/)[0];
const mixer=get('src/audio/listener-mix.ts').match(/rain: (clamp\(rainIntensity,[^\n]+?\)),/)[1];
const flash=get('src/ui/FlightHub.tsx').split('const storm = ')[1].split('const snap')[0];
const truth=new Function('input','weatherKey','currentStyle','state','layerToggles','clamp','telemetry',[
  "const isSkyClear=weatherKey==='sky-clear'; const rainIntensity=currentStyle.rainIntensity;",...cloudRules,
  'const params={weather:weatherKey,reduceFlashes:input.reduceFlashes},vp={layerToggles};',
  'const storm = '+flash,
  'return {clouds:cloudsActive,imc:isImcStorm,electric,rainColumn:('+skyRain+')>0,shutter:flashEnabled,rainInput:'+audioExpression+',audioRain:'+mixer.replace('rainIntensity','('+audioExpression+')')+'};'
].join('\n'));
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--flight-layers-source']));
for(const {weather,coverage,mask,plan,hdr,audioRain} of rows){
  const state={cloudsVisible:true,weatherFxVisible:true},aircraftGroup={visible:true};
  const terrain={visible:true,setTerrainVisible(v){this.visible=v;}};
  const calls=[];
  const toggles=toggle({aircraftGroup,state,terrain,atmosphere:{resetTemporalHistory(){calls.push('invalidate');}}});
  const layerToggles=toggles.map(({id,onChange},i)=>{
    const bit={aircraft:1,clouds:2,terrain:4,weatherFx:8}[id],visible=bit ? !!(mask&bit) : true;
    if(!visible)onChange(false);
    return {id,visible};
  });
  assert.equal(calls.length,mask&2?0:1);
  const expected=truth({cloudsVisible:state.cloudsVisible,weatherFxVisible:state.weatherFxVisible,cloudCoverage:coverage,reduceFlashes:!!(mask&16)},
    weather,{rainIntensity:0.7},state,layerToggles,(x,a,b)=>Math.min(b,Math.max(x,a)),{weather});
  const {audioRain:rain,...layers}=expected;
  assert.deepEqual(plan,{...layers,aircraft:aircraftGroup.visible,terrain:terrain.visible});
  assert.equal(audioRain,rain);
  const ordered=['scene'];
  if(plan.clouds)ordered.push('bake','depth','raw','resolve','composite');
  if(plan.electric&&!(mask&16)) {
    if(!plan.clouds)ordered.push('depth');
    ordered.push('lightning');
  }
  ordered.push('display');
  assert.deepEqual(hdr,ordered);
}
assert.equal(rows.length,768);
console.log('Tailfin layers: 768 exact pinned dependency, shutter and audio-floor cases; four coherent HDR pass paths.');
