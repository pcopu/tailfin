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
