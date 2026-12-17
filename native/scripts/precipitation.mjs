import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const state=get('src/atmosphere/windshield-rain.ts');
const p=get('src/atmosphere/flight-precipitation.ts');
const vol=get('src/atmosphere/precipitation.ts');
const create=state.slice(state.indexOf('const WET_RISE_SECONDS'),state.indexOf('export function createApplyWindscreenRain'))
  .replace('export function','function');
const make=new Function('uniform','THREE',strip(create)+';return createWindshieldRainState;');
const Matrix=class {set(){}};
const w=make(value=>({value}),{Matrix3:Matrix,Matrix4:Matrix,Quaternion:Matrix})(.2);
const weather=p.slice(p.indexOf('    const exteriorPrecipMask'),p.indexOf('    const speedNorm')).replace(
  /if \(showRainParticles\) \{[\s\S]+?\n    \} else \{\n      rainVolume.uRainOpacity.value = 0;\n    \}/,
  'rainVolume.uRainOpacity.value=showRainParticles ? effectiveExteriorRain*(isCockpit?.45:1) : 0;');
const visibility=new Function('isImcStorm','localInCloudSmooth','curRainIntensity','input','cloudsActive','isCockpit','THREE',
  'const rainVolume={mesh:{},uRainOpacity:{}},vaporVolume={mesh:{},uVaporOpacity:{value:{set(){}}},uVaporVel:{value:{set(){}}},uVaporMinDist:{}}; const flowX=0,flowZ=0,velX=0,velY=0,velZ=0;'
  +weather+';return [showRainParticles,showVaporShreds,rainVolume.uRainOpacity.value];');
assert(vol.includes('const COUNT = 1400;'));
assert(vol.includes('const speedStep = floor(hash(idx.mul(6.37).add(5.1)).mul(4.0)).add(7.0);'));
assert(p.includes('const RAIN_FALL_MPS = 9.0'));
assert(p.includes('_rainWorldVel.set(-curWindSpeedX, -RAIN_FALL_MPS, -curWindSpeedZ);'));
const out=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--precipitation-source']));
assert.equal(out.rows.length,800);
const vaporScroll=[0,0,0],vaporBounds=[512,304,576];
const scroll=[0,0,0],bounds=[384,192,384];
const clamp=(x,a,b)=>Math.min(Math.max(x,a),b),lerp=(a,b,t)=>a+(b-a)*t;
const close=(a,b)=>assert(Math.abs(a-b)<1e-10,a+' != '+b);
for(const {dt,local,rain,velocity,wind,clouds,imc,effects,cockpit,jump,fov,height,frame} of out.rows){
  const velocityNorm=clamp(Math.hypot(...velocity)/108,.25,1.35);
  const [particles,vapor,opacity]=visibility(imc,local,rain,{weatherFxVisible:effects},clouds,cockpit,
    {MathUtils:{lerp,clamp,smoothstep:()=>0}});
  const rainStrength=w.update({dt,isCockpit:cockpit,weatherFxVisible:effects,rainIntensity:rain,localInCloud:local,
    speedNorm:velocityNorm,aircraftQuaternion:null,weatherChangedJump:jump});
  assert.equal(frame.particles,particles);assert.equal(frame.vapor,vapor);
  close(frame.exteriorRain,opacity);close(frame.windshield,rainStrength);
  close(frame.impact,w.uniforms.uRainImpactRate.value);close(frame.wetness,w.uniforms.uWetness.value);
  close(frame.flowTime,w.uniforms.uFlowTime.value);close(frame.velocityScale,velocityNorm);
  close(frame.vaporNear,cockpit?4.2:15.8);
  const t=clamp((local-.12)/(.65-.12),0,1);
  close(frame.vaporOpacity,vapor?t*t*(3-2*t):0);
  [-wind[0]*.45,-2.4,-wind[1]*.45].forEach((v,i)=>{
    vaporScroll[i]=(vaporScroll[i]+v*dt)%vaporBounds[i];close(frame.vaporScroll[i],vaporScroll[i]);close(frame.vaporApparent[i],v-velocity[i]);
  });
  close(frame.minDistance,cockpit?1.8:2.6);close(frame.pixelAngle,2*Math.tan(fov*Math.PI/360)/height);
  [-wind[0],-9,-wind[1]].forEach((v,i)=>{
    scroll[i]=(((scroll[i]+v*dt)%bounds[i])+bounds[i])%bounds[i];close(frame.scroll[i],scroll[i]);close(frame.apparent[i],v-velocity[i]);
  });
}
// Three r187 src/nodes/math/Hash.js, verified blob 2cf5ab4f3ee9acc8a7c79f5e48644a75c1229ef7.
const f=Math.fround;
function hash(seed) {
  const state=(Math.imul(seed>>>0,747796405)+2891336453)>>>0;
  const word=Math.imul((state>>>((state>>>28)+4))^state,277803737);
  return f(f(((word>>>22)^word)>>>0)/2**32);
}
assert.equal(out.seeds.length,1400);
for(const [i,actual] of out.seeds.entries()){
  const h=(a,b)=>hash(f(f(i*f(a))+f(b)));
  assert.deepEqual(actual.map(f),[h(1.13,3.7),h(2.71,11.3),h(4.19,23.1),(Math.floor(h(6.37,5.1)*4)+7)/8]);
}
console.log('Precipitation: 800 pinned wetness/rain-scroll/visibility steps and 5,600 exact Three r187 particle seed words.');
assert.equal(out.shreds.length,112);
for(const [i,{seed,style}] of out.shreds.entries()){
  const h=(a,b)=>hash(f(f(i*f(a))+f(b)));
  assert.deepEqual(seed.map(f),[h(1.73,7.1),h(3.19,13.9),h(5.41,29.3),h(13.37,19.9)]);
  assert.deepEqual(style.map(f),[h(8.17,41.7),(Math.floor(h(11.13,3.3)*4)+7)/8,0,0]);
}
// Three r187 MaterialXNoise.js c182a89c498273d51a4e538bd2305f63f07c9402:
// scalar 3D Perlin route (BJ hash, gradient/sign selection, fade, trilerp).
const rot=(n,b)=>(n<<b)|(n>>>(32-b));
const key=(x,y,z)=>{
  const start=0xdeadbeef+12+13;
  let a=(start+x)|0,b=(start+y)|0,c=(start+z)|0;
  for(const [target,other,q] of [[2,1,14],[0,2,11],[1,0,25],[2,1,16],[0,2,4],[1,0,14],[2,1,24]]){
    const state=[a,b,c];state[target]=(state[target]^state[other])-rot(state[other],q)|0;
    [a,b,c]=state;
  }
  return c&15;
};
function noise(x,y,z){
  const p=[x,y,z],i=p.map(Math.floor),fraction=p.map((v,j)=>v-i[j]);
  const fades=fraction.map(t=>t*t*t*(t*(t*6-15)+10));
  const val=k=>{
    const delta=[k&1,(k>>>1)&1,(k>>>2)&1],h=key(...i.map((v,j)=>v+delta[j])),[dx,dy,dz]=fraction.map((v,j)=>v-delta[j]);
    return (h&1?-1:1)*(h<8?dx:dy)+(h&2?-1:1)*(h<4?dy:h===12||h===14?dx:dz);
  };
  let values=Array.from({length:8},(_,i)=>val(i));
  for(const t of fades)values=Array.from({length:values.length/2},(_,j)=>values[j*2]*(1-t)+values[j*2+1]*t);
  return values[0]*.982;
}
for(const [x,y,z,v] of out.noise)close(v,noise(x,y,z));
console.log('Cloud vapor: 672 exact particle seed fields, 1,024 MaterialX 3D noise probes, and 800 source-aligned scroll/fade steps.');

// Origin transfer is independent of wetness and drift time. Compare the
// exact source shiftOrigin, then prove both unequal particle boxes survive it.
const shiftStart=p.indexOf('  function shiftOrigin('),shiftEnd=p.indexOf('  function reset()',shiftStart);
const constants=vol.split('\n').filter(l=>/^export const (?:RAIN_BOX_XZ|RAIN_BOX_Y|VAPOR_BOX_X|VAPOR_BOX_Y|VAPOR_BOX_Z)\s*=/.test(l))
 .map(l=>l.replace('export ','')).join('\n');
const shiftOriginal=new Function('x','z','shifts',constants+
 `;let particles={x,z,set(x,z){this.x=x;this.y=z;},y:z};const uniforms={uParticleOrigin:{value:particles}};`+
 strip(p.slice(shiftStart,shiftEnd))+
 `;return shifts.map(([dx,dz])=>{shiftOrigin(dx,dz);return [particles.x,particles.y];});`);
assert.match(vol,/drifted\.x\.sub\(u\.uCameraPos\.x\)\.sub\(u\.uParticleOrigin\.x\)/);
assert.match(vol,/drifted\.z\.sub\(u\.uCameraPos\.z\)\.sub\(u\.uParticleOrigin\.y\)/);
const {mkdtempSync,rmSync,readFileSync,writeFileSync}=await import('node:fs');
const {tmpdir}=await import('node:os'),{join}=await import('node:path');
const a=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.equal((a.match(/precipitation\.shiftOrigin\(shift\.origin\)/g)??[]).length,3);
assert.equal((a.match(/origin:particleOrigin/g)??[]).length,2);
for (const file of ['PrecipitationMetal','VaporMetal']){
 const q=readFileSync('native/Sources/TailfinMetal/'+file+'.swift','utf8');
 assert.match(q,/float3 origin=float3\(u\.origin.x,0.f,u\.origin.y\)/);
 assert.match(q,/u\.eye.xyz-origin\)\/box/);
}
const tests=Array.from({length:64},(_,i)=>[
 (()=>{const n=i+1;return [(i%2?1:-1)*(31584.75+n*91.25),(i%3?1:-1)*(43190.25-n*19.625)];})(),
 [i*344.75-10921.5,21931.625-i*711.375],
]);
const fix=mkdtempSync(join(tmpdir(),'tailfin-particle-origin-'));
try{
 const m=join(fix,'main.swift'),r=join(fix,'test');
 writeFileSync(m,`
import Foundation
let rows=try JSONDecoder().decode([[[Double]]].self,from:FileHandle.standardInput.readDataToEndOfFile())
var state=FlightPrecipitation(initialRain:0.8)
_=state.step(seconds:0.17,velocity:SIMD3(10,-2,-33),wind:SIMD2(22,-18),localCloud:0.7,
 rain:0.9,clouds:true,imc:false,effects:true,cockpit:true,weatherJump:false,fov:28,height:1300)
let scroll=state.rainScroll,vapor=state.vaporScroll,wet=state.wetness,flow=state.flowTime
let out=rows.map { shifts->[[Double]] in
 shifts.map { shift->[Double] in
   state.shiftOrigin(SIMD2(shift[0],shift[1]))
   precondition(state.rainScroll==scroll && state.vaporScroll==vapor && state.wetness==wet && state.flowTime==flow)
   return [state.particleOrigin.x,state.particleOrigin.y]
 }
}
let before=state.particleOrigin
state.shiftOrigin(SIMD2(Double.nan,0))
precondition(state.particleOrigin==before)
state.resetMotion()
precondition(state.particleOrigin == .zero && state.rainScroll == .zero && state.vaporScroll == .zero)
precondition(state.wetness==wet && state.flowTime==flow)
print(String(decoding:try JSONEncoder().encode(out),as:UTF8.self))
var traces=[[Double]]()
for i in 0..<96 {
 let count=i%7,reset=i%13==0
 let wind=SIMD2(Double(i%27)-13,Double(i%17)-8)
 let cues=(reset ? [FlightPrecipitation.CoveredMotion.geographicReset] : []) +
     Array(repeating: .settle(seconds:0.1,wind:wind),count:count)
 let beforeWet=state.wetness,beforeFlow=state.flowTime
 try state.replayCoveredMotion(cues)
 precondition(state.wetness==beforeWet && state.flowTime==beforeFlow)
 let dt=i%2==0 ? 1.0/60:1.0/24
 let frame=state.step(seconds:dt,velocity:SIMD3(2,3,-4),wind:wind,localCloud:0.9,
   rain:0.7,clouds:true,imc:true,effects:true,cockpit:false,weatherJump:false,fov:38,height:2160)
 traces.append([reset ? 1:0,Double(count),wind.x,wind.y,dt,
   frame.scroll.x,frame.scroll.y,frame.scroll.z,frame.vaporScroll.x,frame.vaporScroll.y,frame.vaporScroll.z])
}
let beforeBad=state.rainScroll,beforeVapor=state.vaporScroll
do {
 try state.replayCoveredMotion([.geographicReset,.settle(seconds:0.45,wind:SIMD2(12,-7))])
 fatalError("Unclamped timer leaked into covered clock")
} catch FlightPrecipitation.Issue.motion {}
precondition(state.rainScroll==beforeBad && state.vaporScroll==beforeVapor)
print(String(decoding:try JSONEncoder().encode(traces),as:UTF8.self))
`);
 execFileSync(process.env.SWIFTC??'swiftc',['native/Sources/TailfinCore/Atmosphere.swift','native/Sources/TailfinCore/WeatherStyle.swift',
    'native/Sources/TailfinCore/OceanSurface.swift','native/Sources/TailfinCore/FlightPrecipitation.swift',m,'-o',r]);
 const atmo=get('src/atmosphere/atmosphere-system.ts');
 assert.match(atmo,/const dt = Math\.min\(Math\.max\(input\.dt, 0\), 0\.1\)/);
 assert.match(a,/let rainStep=sourceCoveredPrecipitation \? min\(max\(dt,0\),0\.1\):dt/);
 const lines=execFileSync(r,[],{input:JSON.stringify(tests),encoding:'utf8'}).trim().split('\n');
 assert.equal(lines.length,2);
 const native=JSON.parse(lines[0]),covered=JSON.parse(lines[1]);
 const motionStart=p.indexOf('    const vapor = uniforms.uVaporScroll.value;'),motionEnd=p.indexOf('    const exteriorPrecipMask');
 assert(motionStart>=0&&motionEnd>motionStart);
 const actualSource=strip(p.slice(motionStart,motionEnd));
 const pinnedMotion=new Function('rows',constants+
 'const RAIN_SCROLL_WRAP_MULT=8;'+
 'function v(){return {x:0,y:0,z:0,set(x,y,z){Object.assign(this,{x,y,z})},addScaledVector(v,dt){this.x+=v.x*dt;this.y+=v.y*dt;this.z+=v.z*dt}}}'+
 'const vapor=v(),_rainScroll=v(),_rainWorldVel=v(), uniforms={uVaporScroll:{value:vapor}};'+
 'const step=(curWindSpeedX,curWindSpeedZ,dt)=>{'+actualSource+'};'+
 'return rows.map(([reset,count,wx,wz,dt])=>{if(reset){vapor.set(0,0,0);_rainScroll.set(0,0,0)} for(let i=0;i<count;i++)step(wx,wz,.1);step(wx,wz,dt);return [_rainScroll.x,_rainScroll.y,_rainScroll.z,vapor.x,vapor.y,vapor.z]});');
 const originalMotion=pinnedMotion(covered);
 assert.equal(covered.length,96);
 covered.forEach((row,i)=>row.slice(5).forEach((value,k)=>close(value,originalMotion[i][k])));
 console.log('Covered exterior precipitation: 96 actual original reset/settle/step motions and both periodic boxes; atomic unclamped cue refusal.');
 const originals=shiftOriginal(0,0,tests.flat());
 native.flat().forEach(([x,z],i)=>{assert.equal(x,originals[i][0]);assert.equal(z,originals[i][1]);});
 function position(seed,scroll,eye,d,phase,k,fl){
   const f=fl?Math.fround:x=>x;
   const seedTerm=f(f(seed)*f(d)),adv=f(f(scroll)*f(k));
   const center=f(f(f(f(seedTerm+adv)-f(eye))-f(phase))/f(d)+.5);
   return f(f(center-Math.floor(center)-.5)*f(d));
 }
 function error(a,b,d){return Math.min(Math.abs(a-b),Math.abs(d-Math.abs(a-b)));}
 let exact=0,terminal=0,legacy=0,probes=0,last=[0,0];
 for(const [n,step] of tests.flat().entries()){
   const now=native.flat()[n];
   for(const [size,seeds] of [
      [[48,48],out.seeds.filter((_,i)=>i%17===0)],
      [[64,72],out.shreds.map(x=>[...x.seed.slice(0,3),x.style[1]])]]){
     for(const seed of seeds) for(let j=0;j<2;j++){
       const plane= j===0? 1834.76+n%24*831.78:16_579.27-n%38*1377.82;
       const flow= (n*191.111+j*13.4) % (8*size[j]);
       const before=position(seed[j*2],flow,plane,size[j],last[j],seed[3],false);
       const after=position(seed[j*2],flow,plane-step[j],size[j],now[j],seed[3],false);
       exact=Math.max(exact,error(before,after,size[j]));
       const b32=position(seed[j*2],flow,plane,size[j],last[j],seed[3],true);
       const a32=position(seed[j*2],flow,plane-step[j],size[j],now[j],seed[3],true);
       terminal=Math.max(terminal,error(b32,a32,size[j]));
       const lost=position(seed[j*2],flow,plane-step[j],size[j],last[j],seed[3],false);
       legacy=Math.max(legacy,error(before,lost,size[j]));
       probes++;
     }
   }
   last=now;
 }
 assert(exact<1e-8&&terminal<0.03&&legacy>20);
 console.log(`${tests.flat().length} signed source rebases × 2 independent boxes, ${probes} actual seeded offsets: double max ${exact}m / Float32 shim max ${terminal}m; no correction could shift ${legacy}m. No GPU claim.`);
} finally {rmSync(fix,{recursive:true,force:true});}
