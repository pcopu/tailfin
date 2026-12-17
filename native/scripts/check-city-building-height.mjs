import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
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
