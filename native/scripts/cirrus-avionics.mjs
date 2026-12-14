import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes as types} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=f=>execFileSync('git',['show',pin+':src/'+f],{encoding:'utf8'});
const strip=f=>types(get(f).replace(/^import [^]*?;\s*$/gm,'')).replaceAll('export ','');
let pfd=0,mfd=0;
const factory=new Function('createScreenCanvas','createInstrumentFaces','computeActiveNavSolution','renderPfd','renderMfd',
  get('avionics/canvas-primitives.ts').match(/export const UPDATE_INTERVAL_SEC.*;/)[0].replace('export ','')+'\n'+
  strip('avionics/attitude.ts')+'\n'+strip('avionics/g1000-system.ts')+';return {createG1000Avionics,panelScaleY};');
const {createG1000Avionics,panelScaleY}=factory(()=>({texture:{}}),()=>({update(){}}),()=>null,()=>pfd++,()=>mfd++);
const renderer=createG1000Avionics();
const pfdCode=get('avionics/pfd-renderer.ts');
const projection=new Function('rollDeg','pitchDeg','panelScaleY','SCREEN_W','SCREEN_H','PITCH_PX_PER_DEGREE','DEG_TO_RAD','clamp',
 [pfdCode.match(/const ATTITUDE_Y = .*;/)[0],pfdCode.match(/const pxPerDeg = .*;/)[0],pfdCode.match(/const pitchOffset = .*;/)[0].replace('t.pitchDeg','pitchDeg'),
  'return [ATTITUDE_Y,'+pfdCode.match(/ctx.rotate\(([-\w. *]+)\);/)[1].replace('t.rollDeg','rollDeg')+',pitchOffset];'].join('\n'));
const lighting=new Function('sunElevation','rainWetness','THREE',
 'const materials={displays:[{}],panelBounce:{},mapLight:{},backlights:[{}]};\n'+
 get('aircraft/models/sr22t/assemble.ts').split('  const daylight = ')[1].split('  for (const glass')[0].replace(/^/,'const daylight = ')+
 'return [materials.displays[0].emissiveIntensity,materials.panelBounce.intensity,materials.mapLight.intensity,materials.backlights[0].emissiveIntensity];');
const clamp=(u,a,b)=>Math.max(a,Math.min(b,u));
const smoothstep=(u,a,b)=>{const x=clamp((u-a)/(b-a),0,1);return x*x*(3-2*x);};
const values=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--cirrus-avionics-oracle']));
assert.equal(values.length,500);
for(const [i,actual] of values.entries()){
 const inside=i%37<26,rollDeg=Math.floor(i/3)%121-60,pitchDeg=Math.floor(i/9)%91-45;
 if(i%111===0)renderer.setSatelliteMapSource({});
 pfd=mfd=0;
 renderer.update([-.01,0,.0125,.016,.05,.28,1.25][i%7],i,
  {rollDeg,pitchDeg,radioStation:i%41<20?'cash':'jazz',radioState:i%79<50?'playing':'paused'},inside);
 const expected=[pfd,mfd,...projection(rollDeg,pitchDeg,panelScaleY,1024,640,9.2,Math.PI/180,clamp),
  ...lighting(i%91-45,i%19/18,{MathUtils:{smoothstep,lerp:(a,b,u)=>(1-u)*a+u*b}})];
 expected.forEach((v,j)=>assert.ok(Math.abs(v-actual[j])<1e-12,`row ${i}, field ${j}: ${v}, ${actual[j]}`));
}
console.log('G1000: 500 original dispatcher, projection and illumination frames (4,500 fields).');
