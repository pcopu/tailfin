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

// Ordinary live local flight does not move its terrain chart on every successful
// jump. The original global spawn, in contrast, uses x=z=0 at the destination.
const spawn=read('src/simulation/fixed-wing.ts').split('  function spawn(')[1].split('  function applyOriginShift(')[0];
assert.match(spawn,/pose\.x = 0;\s*pose\.z = 0;/);
const restore=read('src/navigation/flight-frame.ts');
assert.match(restore,/handle\.teleportToLocation\([^]*?handle\.setCloudCoverage\(photo\.cloudCoverage\);\s*handle\.setWeather\(photo\.weather\);/);
assert.match(teleport,/if \(automatic\) settleWeather\(\);\s*else stepSimulation\(0, state\.lastElapsed\);/);
const shiftSource=atmosphere.slice(atmosphere.indexOf('  const shiftOrigin ='),start);
assert.match(shiftSource,/moveWeatherFrame\(uniforms\.uWindOffset\.value, shiftX, shiftZ\);/);
const moveOriginal=new Function('initial','operations',[
  weatherConstants,strip(move),
  'const uniforms={uWindOffset:{value:{x:initial[0]/WEATHER_WORLD_SPAN,y:initial[1]/WEATHER_WORLD_SPAN}}};',
  'return operations.map(op=>{',
  ' if(op.kind==="shift") {moveWeatherFrame(uniforms.uWindOffset.value,...op.shift);}',
  ' else { const input={dt:op.seconds};const curWindSpeedX=op.wind[0],curWindSpeedZ=op.wind[1];',
  dt,'for(let i=0;i<op.count;i++){'+windStep+'} }',
  'return [uniforms.uWindOffset.value.x*WEATHER_WORLD_SPAN,uniforms.uWindOffset.value.y*WEATHER_WORLD_SPAN];',
  '});',
].join('\n'));
const operations=[
  ...[-0.90,0,1/60,0.1,0.45].map((seconds,i)=>({kind:'step',seconds,count:1,wind:[20+4*i,-14+2*i]})),
  {kind:'shift',shift:[30_456.25,-5_301.625]},
  {kind:'settle',seconds:requested,count,wind:[-27.13,19.4]},
  {kind:'shift',shift:[-35_174.875,20_201.5]},
  {kind:'step',seconds:0.067,count:1,wind:[27.2,1.2]},
];
const exactRows=[];
for(const {latitude,longitude,weather} of rows)for(const settled of [false,true])for(const i of [0,1,2,3]) {
  const local=[[0,0],[12_366.234,-4_612.733],[-30_228.381,20_148.889],[777.7,-14.18]][i];
  const origin=[[0,0],[31_987,-9_231],[-34_743,95244],[94460,50123]][i];
  const style=styles[weather],wind=[style.windSpeedX,style.windSpeedZ];
  exactRows.push({latitude,longitude,settled,local,origin,wind,operations,invalid:false});
}
exactRows.push(...[{latitude:91},{longitude:181},{invalid:true}].map(edit=>({...exactRows[0],...edit})));
const {mkdtempSync,writeFileSync,rmSync}=await import('node:fs');
const {tmpdir}=await import('node:os');
const {join}=await import('node:path');
const scratch=mkdtempSync(join(tmpdir(),'tailfin-live-cloud-'));
let observed;
try {
  const main=join(scratch,'main.swift'),run=join(scratch,'run');
  writeFileSync(main,`
import Foundation
struct Op:Decodable {
    let kind:String
    let seconds:Double?
    let wind,shift:[Double]?
}
struct Row:Decodable {
    let latitude,longitude:Double
    let settled,invalid:Bool
    let local,origin,wind:[Double]
    let operations:[Op]
}
struct Result:Encodable {
    let hero:[Double]
    let offset,arrivalTrail,manualTrail:[[Double]]
    let invalidOffset:Bool
}
func vector(_ p:[Double])->SIMD2<Double>{SIMD2(p[0],p[1])}
func pair(_ v:SIMD2<Double>)->[Double]{[v.x,v.y]}
let rows=try JSONDecoder().decode([Row].self,from:FileHandle.standardInput.readDataToEndOfFile())
let result:[Result?]=rows.map { row in
    let position=row.invalid ? SIMD2<Double>(.nan,0):vector(row.local)
    var origin=vector(row.origin)
    guard var phase=LiveCloudCoordinates(location:SIMD2(row.latitude,row.longitude),local:position,renderOrigin:origin,
                                   weatherWind:vector(row.wind),arrival:row.settled ? .restoredWeather:.geographicOnly),
          let initial=phase.offset(renderOrigin:origin) else {return nil}
    var samples=[pair(initial)]
    let arrival=phase.arrivalSamples(wind:vector(row.wind),renderOrigin:origin).map(pair)
    var manual=[[Double]]()
    for op in row.operations {
        switch op.kind {
        case "shift": origin+=vector(op.shift!)
        case "settle": manual=phase.settle(wind:vector(op.wind!),observingRenderOrigin:origin).map(pair)
        default: phase.advance(seconds:op.seconds!,wind:vector(op.wind!))
        }
        samples.append(pair(phase.offset(renderOrigin:origin)!))
    }
    let before=phase.offset(renderOrigin:origin)
    phase.advance(seconds:.nan,wind:SIMD2(20,-14))
    phase.advance(seconds:1,wind:SIMD2(.infinity,-14))
    return Result(hero:pair(phase.hero),offset:samples,arrivalTrail:arrival,manualTrail:manual,
                  invalidOffset:phase.offset(renderOrigin:SIMD2(Double.infinity,0))==nil && phase.offset(renderOrigin:origin)==before)
}
print(String(decoding:try JSONEncoder().encode(result),as:UTF8.self))
`);
  execFileSync(process.env.SWIFTC ?? 'swiftc',['native/Sources/TailfinCore/CloudLaunchPhase.swift',
    'native/Sources/TailfinCore/LiveCloudCoordinates.swift',main,'-o',run],{stdio:'inherit'});
  observed=JSON.parse(execFileSync(run,[],{input:JSON.stringify(exactRows),maxBuffer:16*1024*1024}));
} finally {rmSync(scratch,{recursive:true,force:true});}
let maxPhaseError=0;
for(const [i,row] of exactRows.entries()){
  const result=observed[i];
  if(row.invalid||Math.abs(row.latitude)>90||Math.abs(row.longitude)>180){assert.equal(result,null);continue;}
  const moment=reset(row.latitude,row.longitude,[0,0],{windSpeedX:row.wind[0],windSpeedZ:row.wind[1]});
  const initial=row.settled?moment.wind:moment.geographic;
  const expected=[initial,...moveOriginal(initial,row.operations)];
  const ticks=(step)=>Array.from({length:count},()=>({...step,count:1}));
  const initialTrail=row.settled?moveOriginal(moment.geographic,
    ticks({kind:'settle',wind:row.wind,seconds:requested})):[];
  const chart=[...row.local];
  assert(result.invalidOffset&&result.offset.length===expected.length);
  function checkTrail(observed,desired,local) {
    assert.equal(observed.length,desired.length);
    for(let k=0;k<desired.length;k++)for(let j=0;j<2;j++){
      const error=Math.abs(observed[k][j]+local[j]-desired[k][j]);
      assert(error<1e-8);
      maxPhaseError=Math.max(maxPhaseError,error);
    }
  }
  checkTrail(result.arrivalTrail,initialTrail,row.local);
  for(let j=0;j<2;j++)assert(Math.abs(result.hero[j]-moment.hero[j])<1e-8);
  for(let k=0;k<expected.length;k++){
    // At a chart shift, the old local point has the negative translation in
    // its new coordinates; the phase shifts positively by the same amount.
    if(k&&row.operations[k-1].kind==='shift')for(let j=0;j<2;j++){
      chart[j]-=row.operations[k-1].shift[j];
      assert(Math.abs(result.offset[k][j]-result.offset[k-1][j]-row.operations[k-1].shift[j])<1e-8);
    }
    if(k&&row.operations[k-1].kind==='settle') {
      const samples=moveOriginal(expected[k-1],ticks(row.operations[k-1]));
      checkTrail(result.manualTrail,samples,row.local);
    }
    for(let j=0;j<2;j++){
      const rebase=row.local[j]-chart[j];
      const error=Math.abs(result.offset[k][j]+chart[j]-(expected[k][j]-rebase));
      maxPhaseError=Math.max(maxPhaseError,error);
      assert(error<1e-8,`live phase ${i}/${k}/${j}: ${error}`);
    }
  }
}
console.log(`${exactRows.length-3} pinned live arrival/settle charts × 10 phases, including two preserving shifts and intermediate camera wind samples: max ${maxPhaseError} m; three invalid initializers and non-finite updates rejected.`);
