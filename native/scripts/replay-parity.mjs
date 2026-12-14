// Compares the actual Swift command-line replay to the browser implementation.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../..', import.meta.url));
const read = name => readFileSync(new URL('../../' + name, import.meta.url), 'utf8');
const run = (...args) => JSON.parse(execFileSync('swift', [
  'run', '--package-path', 'native', 'TailfinReplay', ...args
], {cwd:root,encoding:'utf8',maxBuffer:4*1024*1024}));
const extract = (s,n) => {
  const m = s.match(new RegExp('export function ' + n + '\\([^]*?\\n}'));
  assert(m, 'Missing original function ' + n);
  return m[0];
};
const strip = src => stripTypeScriptTypes(src,{mode:'strip'}).replaceAll('export ','');
const close = (rows, oracle, threshold) => {
  assert.equal(rows.length,oracle.length);
  let max=0;
  for (let i=0;i<rows.length;i++) {
    assert(Number.isFinite(rows[i]) && Number.isFinite(oracle[i]));
    max=Math.max(max,Math.abs(rows[i]-oracle[i]));
  }
  assert(max <= threshold,'Maximum absolute delta: ' + max);
  return max;
};

const atmosphere = read('src/simulation/flight-atmosphere.ts');
const math = read('src/engine/core/math.ts');
const functions = ['flightTimeStep','sampleTurbulence','computeClimbThrottleOffset','getWeatherTurbulenceScale'];
const env = new Function('const clamp=(x,a,b)=>Math.min(b,Math.max(a,x));const MAX_CLIMB_MPS=240,MAX_DESCENT_MPS=220;'
  + strip(functions.map(n=>extract(atmosphere,n)).join('\n')) + ';return {' + functions.join(',') + '}')();
const ids=['sky-clear','clear-alpine','golden-cumulus','overcast-rain','thunderstorm','imc-storm'];
const seconds=[-1,0,0.001,0.016,0.2,0.21,1,17,90], phases=[-3,0,0.25,3.14,1000];
const atm=[...seconds.map(env.flightTimeStep),...seconds.flatMap(t=>phases.map(p=>env.sampleTurbulence(t,p))),
  ...[-300,-220,-1,0,1,240,400].map(env.computeClimbThrottleOffset),...ids.map(env.getWeatherTurbulenceScale)];
console.log(atm.length+' atmosphere values, delta '+close(run(),atm,1e-14));

const lateral=read('src/simulation/lateral-control.ts').replace(/^import .*$/gm,'');
const defs=['clamp','damp','wrapAngleRad'].map(k=>extract(math,k)).join('\n');
const Controller=new Function('const DEG_TO_RAD=Math.PI/180,GRAVITY=9.80665;'
  +strip(defs+'\n'+lateral)+';return LateralControl')();
const c=new Controller();c.reset(3.12);
const rows=run('--lateral');assert.equal(rows.length,480);
const ref=[];
for(let i=0;i<480;i++){
  const track=c.step({dt:i%11===0?.033:1/60,speedMps:i<160?41:82,rollAxis:i<100?1:i<200?-1:0,
    rudderAxis:i%80<20?1:0,gustRad:.013,autopilotBankRad:i>=320?-.15:null,
    tuning:{rate:45,acceleration:96,bank:36,pedal:7,autopilot:21,ramp:.8,gain:3.4,lag:.3},
    response:i<240?'standard':'quick',autoLevel:i>=280,level:i===240});
  assert.equal(rows[i].length,7);
  ref.push(track,c.trackYawRad,c.yawRad,c.bankRightRad,c.rollRateRadS,c.aileron,c.rudder);
}
console.log(ref.length+' lateral readings, delta '+close(rows.flat(),ref,1e-13));

const style=read('src/config/weather.presets.ts');
const styles=new Function(strip(style.slice(style.indexOf('export interface SkyClearOptionSpec')))
  +';return {WEATHER_STYLES,TIME_OF_DAY_PRESETS}')();
const generated=run('--render-inputs');
for(const [k,v] of Object.entries(styles.WEATHER_STYLES))assert.deepEqual(generated.styles[k],Object.values(v));
for(const d of styles.TIME_OF_DAY_PRESETS)assert.deepEqual(generated.light[d.id],[d.sunElevation,d.sunAzimuth]);
console.log('124 weather and daylight values are exact.');
const noise=read('src/atmosphere/cloud-noise.ts');
const worley=new Function(strip(noise.slice(noise.indexOf('function mulberry32'),noise.indexOf('function samplePeriodicValue3D')))
  +';return {buildWorleyPoints3D,samplePeriodicWorley3DGrid}')();
const bits=[[8,1,0],[12,3,1234],[19,7,4294967295],[32,6,42]].flatMap(([size,p,seed])=>
  Array.from(new Uint32Array(worley.samplePeriodicWorley3DGrid(size,p,worley.buildWorleyPoints3D(p,seed)).buffer)));
assert.deepEqual(generated.noise,bits);
console.log(bits.length+' cloud noise voxels match bit for bit.');
