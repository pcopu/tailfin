import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const fleet=get('src/config/fleet.catalog.ts'),program=get('src/atmosphere/wing-lights.ts');
const offsets=[...fleet.matchAll(/wingLights: \{ rightM: ([\d.]+), upM: ([\d.]+), aftM: ([\d.]+) \}/g)]
 .map(([,x,y,z])=>({rightM:+x,upM:+y,aftM:+z}));
assert.equal(offsets.length,2);
const fn=new Function(strip(program.replace(/^import[^;]+;\s*/gm,'')).replace('export ','')+';return updateWingLights;')();
const vec=()=>({v:[0,0,0],
  set(...x){this.v=x;return this;},
  applyQuaternion([x,y,z,w]){
    const [a,b,c]=this.v;
    const t=[2*(y*c-z*b),2*(z*a-x*c),2*(x*b-y*a)];
    this.v=[a+w*t[0]+y*t[2]-z*t[1],b+w*t[1]+z*t[0]-x*t[2],c+w*t[2]+x*t[1]-y*t[0]];return this;
  },
  add(x){this.v=this.v.map((n,i)=>n+x[i]);return this;}
});
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--wing-light-source'],{maxBuffer:8*1024*1024}));
assert.equal(rows.length,5040);
for(const {aircraft,position,rotation,elapsed,light} of rows) {
  const u={uWingLights:{value:0},uStrobePulse:{value:0},uPortWingPos:{value:vec()},uStbdWingPos:{value:vec()}};
  fn(aircraft?offsets[aircraft==='sr22t'?0:1]:null,{elapsed,attitude:rotation,aircraftPos:position},u);
  assert.equal(light.enabled,!!u.uWingLights.value);
  assert(Math.abs(light.pulse-u.uStrobePulse.value)<1e-14);
  light.port.forEach((x,i)=>assert(Math.abs(x-u.uPortWingPos.value.v[i])<2e-11));
  light.starboard.forEach((x,i)=>assert(Math.abs(x-u.uStbdWingPos.value.v[i])<2e-11));
}
console.log('Wing spill: 5,040 pinned fleet/body pose and strobe boundary cases, including absent emitter.');
