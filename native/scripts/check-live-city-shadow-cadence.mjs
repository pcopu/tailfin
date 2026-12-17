/* Replay the pinned live caster scheduling rules and GPU-ownership failures. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
const src=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/world/city/city-shadows.ts'],{encoding:'utf8'});
const c=src.match(/(initialized &&\s*!stale &&\s*Math\.abs\(elapsed - lastDraw\) < 0\.42 &&\s*sun\.distanceToSquared\(light\) < 0\.000001)/)?.[1];
assert(c);
assert.match(src,/scene\.visible && scene\.children\.length > 0 && light\.y > 0\.035/);
const reuse=new Function('initialized','stale','elapsed','lastDraw','sun','light','return '+c);
const cli='native/.build/debug/TailfinMetal',base=[.2,.35,-.4];
const row=(t,more={})=>({t,sun:base,geometry:7,first:0,count:180,...more});
const run=rows=>JSON.parse(execFileSync(cli,['--check-live-city-shadow-cadence'],{input:JSON.stringify(rows)}));
function expectedStable(rows){
 let last;
 return rows.map((r,i)=>{
   if(last&&reuse(true,false,r.t,last.t,{distanceToSquared:b=>last.sun.reduce((a,v,j)=>a+(v-b[j])**2,0)},r.sun))
     return {action:'reuse',source:last.i};
   last={...r,i};return {action:'draw',source:i};
 });
}
const logical=Array.from({length:360},(_,i)=>row(i/60));
const expected=expectedStable(logical);
const frames=logical.map((r,i)=>i && expected[i-1].action==='draw'?{...r,complete:i-1,success:true}:r);
const result=run(frames);
assert.deepEqual(result.map(({action,source})=>({action,source})),expected);
assert.equal(result.filter(r=>r.action==='draw').length,14);assert.equal(result.filter(r=>r.action==='reuse').length,346);
assert.equal(result.filter(r=>r.accepted).length,14);
const stress=[row(0),row(.01),row(.02,{complete:0,success:true}),row(.03,{complete:2,success:false}),
              row(.04,{complete:1,success:true}),row(.05,{complete:4,success:true}),
              row(.06,{first:30,count:150}),row(.07,{complete:6,success:true,first:30,count:150}),
              row(.08,{complete:undefined,geometry:8,first:30,count:150}),
              row(.09,{geometry:null}),row(.1,{geometry:8,first:30,count:150,complete:8,success:true}),
              row(.11,{complete:10,success:true,geometry:8,first:30,count:150,sun:[.2,.035,-.4]}),
              row(.12,{geometry:8,first:30,count:150,sun:[.202,.35,-.4]}),
              row(.13,{complete:12,success:true,geometry:8,first:30,count:150,sun:[.202,.35,-.4]}),
              row(.14,{geometry:9,first:0,count:0}),
              row(.15,{geometry:8,first:30,count:150,sun:[.202,.35,-.4]}),
              row(.16,{geometry:8,first:30,count:150,sun:[.202,.35,-.4],complete:15,success:true}),
              row(.17,{geometry:8,first:30,count:150,sun:[.202,.35,-.4],reset:1}),
              row(.18,{geometry:8,first:30,count:150,sun:[.202,.35,-.4],reset:1,complete:17,success:true})];
assert.deepEqual(run(stress),[
 {action:'draw',source:0,accepted:false},{action:'draw',source:1,accepted:false},
 {action:'draw',source:2,accepted:false},{action:'draw',source:3,accepted:false},
 {action:'draw',source:4,accepted:false},{action:'reuse',source:4,accepted:true},
 {action:'draw',source:6,accepted:false},{action:'reuse',source:6,accepted:true},
 {action:'draw',source:8,accepted:false},{action:'dormant',accepted:false},
 {action:'draw',source:10,accepted:false},{action:'dormant',accepted:true},
 {action:'draw',source:12,accepted:false},{action:'reuse',source:12,accepted:true},
 {action:'dormant',accepted:false},{action:'draw',source:15,accepted:false},
 {action:'reuse',source:15,accepted:true},{action:'draw',source:17,accepted:false},
 {action:'reuse',source:17,accepted:true},
]);
for(const corrupt of [[row(0,{first:1})],[row(0,{count:240001})],[row(0,{complete:0,success:true})],
                      [row(0,{sun:[.2,.35]})],[row(0,{success:true})],[row(0,{reset:-1})]]){
 assert.equal(spawnSync(cli,['--check-live-city-shadow-cadence'],{input:JSON.stringify(corrupt)}).status,2);
}
console.log('360 stable source frames: 14 caster requests and 346 completed-map reuses. 19 loss/range/geometry/reset/sun/coverage lifecycle steps and 6 malformed inputs gated; scheduler only, no GPU timing claim.');
