import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';

const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const ts=execFileSync('git',['show',pin+':src/world/city/city-shadows.ts'],{encoding:'utf8'});
const fn=ts.slice(ts.indexOf('  const shrink ='),ts.indexOf('  function anchorPosition'));
const oracle=new Function('r',`
class N {
 constructor(v){this.v=v instanceof N?v.v:v}
 get z(){return new N(this.v[2])}
 get w(){return new N(this.v[3])}
 op(b,f){b=new N(b).v;return new N(Array.isArray(this.v)?this.v.map((x,i)=>f(x,Array.isArray(b)?b[i]:b)):f(this.v,b))}
 mul(x){return this.op(x,(a,b)=>a*b)} sub(x){return this.op(x,(a,b)=>a-b)}
 div(x){return this.op(x,(a,b)=>a/b)} oneMinus(){return this.op(1,(a,b)=>b-a)}
}
const float=x=>new N(x),Fn=f=>f,focus=new N(r.focus),radius=new N(r.radius),site=new N([0,0,r.height,r.style]);
const dot=(x,y)=>new N(x.v.reduce((n,v,i)=>n+v*y.v[i],0));
const mix=(a,b,w)=>new N(a.v+(b.v-a.v)*w.v);
const smoothstep=(a,b,x)=>{const t=Math.max(0,Math.min(1,(x.v-a.v)/(b.v-a.v)));return new N(t*t*(3-2*t));};
`+strip(fn,{mode:'strip'})+'return shrink([new N(r.center)]).v;');
const rows=[];
for(const radius of [190,1257,3550])for(const height of [18,35,80,119,135,185,1000])
 for(const reach of [0,.365,.62,.774,.913,1,1.1,1.73])for(const style of [-499,0,.85,1.05,1.2]){
  const focus=[-3540,5693],center=[Math.fround(focus[0]+radius*reach*.8),Math.fround(focus[1]+radius*reach*.6)];
  rows.push({radius,height,style:Math.fround(style),focus,center});
}
const want=rows.map(oracle);
assert(want.some(x=>x===0));assert(want.some(x=>x===1));assert(want.some(x=>x>.1&&x<.9));
// positionNode deforms world geometry, but the original window graph
// still takes its height from positionGeometry. The mirror renders that
// same scene/material. Verify both exact emitted receiver branches.
const show=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const facade=show('src/world/city/city-material.ts'),mirror=show('src/world/city/city-reflections.ts');
assert.match(facade,/material.positionNode = shadows.position/);
assert.match(facade,/positionGeometry.y.div\(height\)/);
assert.match(facade,/dot\(positionGeometry.xz, vec2\(normal.z, normal.x.negate\(\)\)\),\s*positionGeometry.y/);
assert.match(mirror,/renderer.render\(scene, eye\)/);
const visible=readFileSync('native/Sources/TailfinMetal/VectorBuildingsMetal.swift','utf8');
const harbor=readFileSync('native/Sources/TailfinMetal/HarborReflectionMetal.swift','utf8');
const binding=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const caster=readFileSync('native/Sources/TailfinMetal/CityShadowMetal.swift','utf8');
assert.match(binding,/curve \? 1:0,directedAncillary\?\.restY==true \? 1:0,0/);
assert.match(binding,/count:capture.count,restY:capture.restY/);
assert.match(harbor,/if\(eye.z>\.5f\) point.w=1.f;/);
assert.match(caster,/p=vertices\[index\].position.xyz;/);
const emitted=s=>s.match(/const float materialY=([^;]+);/)[1].replace(/(\d)f\b/g,'$1');
const visiblePick=new Function('v','geometryFlags','return '+emitted(visible));
const harborPick=new Function('g','eye','return '+emitted(harbor));
let restCases=0,compressed=0;
for(const ground of [0,31.25,275,1004])for(const raw of [-13,0,1,3.5,43.25,60,134,290])
 for(const scale of [0,.24,.67,1])for(const selected of [false,true]){
  const world=Math.fround(Math.fround(ground)+Math.fround(raw*scale));
  const v={point:{y:world,w:selected?Math.fround(raw):1},material:{y:Math.fround(ground)}};
  const target=selected?Math.fround(raw):world-ground;
  assert.equal(visiblePick(v,{z:Number(selected)}),target);
  assert.equal(harborPick(v,{z:Number(selected)}),target);
  if(selected && Math.abs(world-ground-target)>1)compressed++;
  restCases++;
 }
assert(compressed>0);
console.log(`${restCases} visible/harbor height bindings retain original material coordinates through the geometry fade or preserve the unmodified control.`);
if(process.argv[2]==='--source-only'){
 console.log(`Executed ${rows.length} pinned original building-height cases (zero, transition, unchanged and authored exemptions).`);
 process.exit(0);
}
const cli='native/.build/debug/TailfinMetal';
const got=JSON.parse(execFileSync(cli,['--check-city-building-height'],{input:JSON.stringify(rows),encoding:'utf8'}));
assert.equal(got.length,want.length);
const max=Math.max(...want.map((x,i)=>Math.abs(x-got[i])));
assert(max<2e-6,max);
assert.notEqual(spawnSync(cli,['--check-city-building-height'],{input:JSON.stringify([{...rows[0],radius:0}])}).status,0);
console.log(`${got.length} original building height-scale rows, max delta ${max}; invalid radius refused. Geometry math only, no Apple pixel evidence.`);
