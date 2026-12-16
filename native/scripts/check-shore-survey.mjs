// Execute pinned survey expressions and the production MSL helper. Optional
// exact local inlet inputs also verify native only admits the one treatment.
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {existsSync,mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
const og=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/world/terrain/terrain-shader.ts'],{encoding:'utf8'});
const shader=readFileSync('native/Sources/TailfinMetal/PairedShoreRaster.swift','utf8');
const scene=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const take=(a,b)=>og.slice(og.indexOf(a),og.indexOf(b,og.indexOf(a)));
const expr=[take('    const nearSea','    const nearGeoFade'),take('    const surveyedLake','    // Man-made crossings'),
            take('    const wetSurface','    const rockMask')].join('\n');
class N {
 constructor(v){this.v=v;}
 mul(b){return n(this.v*n(b).v);}
 add(b){return n(this.v+n(b).v);}
 oneMinus(){return n(1-this.v);}
 toVar(){return this;}
}
const n=x=>x instanceof N?x:new N(x);
const op={
 float:n,smoothstep:(a,b,x)=>{const t=Math.max(0,Math.min(1,(n(x).v-n(a).v)/(n(b).v-n(a).v)));return n(t*t*(3-2*t));},
 max:(a,b)=>n(Math.max(n(a).v,n(b).v)),
 mix:(a,b,t)=>n(n(a).v+(n(b).v-n(a).v)*n(t).v),
 clamp:(x,a,b)=>n(Math.max(n(a).v,Math.min(n(b).v,n(x).v))),
};
const original=new Function('h','slope','spectral','survey','op',`
  const {float,smoothstep,max,mix,clamp}=op;
  const hC=float(h),slopeUp=float(slope),spectralSea=float(spectral),inferredLake=float(.211),
        mapped={water:float(survey),weight:float(1)},structures=float(0),bridge=float(0);
  ${expr}
  return [waterMask.v,inlandWaterMask.v];
`);
assert.match(scene,/if\(measuredShore>=0.f\) \{\s*partition=pairedShoreSurvey/);
assert.match(scene,/else\s*#endif\s*\{\s*const float admitted=measuredShore/);
assert.match(shader,/if\(min\(min\(a.y,b.y\),min\(c.y,d.y\)\)<.999f\) return -1.f;/);
const body=shader.match(/float2 pairedShoreSurvey\([^]*?\n    \}/)?.[0];
const req=process.argv.slice(2);
assert(req.length===0||req.length===4,'Use APP PLAN WORLD SHORE, or no arguments for scalar proof.');
const tmp=mkdtempSync(join(tmpdir(),'tailfin-shore-trust-'));
try{
 const test=join(tmp,'shore.cpp'),run=join(tmp,'shore');
 writeFileSync(test,`
#include <algorithm>
#include <cmath>
#include <iostream>
#include <iomanip>
using std::max;
struct float2 {float x,y;};
float clamp(float x,float a,float b){return std::clamp(x,a,b);}
float smoothstep(float a,float b,float x){float t=clamp((x-a)/(b-a),0.f,1.f);return t*t*(3.f-2.f*t);}
${body}
int main(){
 std::cout<<std::setprecision(9);
 float h,s,c,m;
 while(std::cin>>h>>s>>c>>m){auto p=pairedShoreSurvey(h,s,c,m);std::cout<<p.x<<' '<<p.y<<'\\n';}
}
`);
 execFileSync(process.env.CXX??'c++',['-O2','-std=c++20','-ffp-contract=off',test,'-o',run]);
 const cases=[];
 for(const h of [-30,-5,0,9,9.001,11,18.7,24,37.999,38,43,100,780])
  for(const slope of [0,.65,.67,.671,.72,.8,.91,.92,1])
   for(const spectral of [0,.14,.23,.38,.54,.87,1])
    for(const survey of [0,.05,.16,.43,.50,.75,1]) cases.push([h,slope,spectral,survey]);
 const actual=execFileSync(run,[],{input:cases.map(x=>x.join(' ')).join('\n'),encoding:'utf8'}).trim()
   .split('\n').map(x=>x.split(' ').map(Number));
 assert.equal(actual.length,cases.length);
 let max=0,dry=0;
 for(const [i,c] of cases.entries()){
  const exp=original(...c,op);
  for(let j=0;j<2;j++)max=Math.max(max,Math.abs(exp[j]-actual[i][j]));
  if(c[3]===0){dry++;assert.deepEqual(actual[i],[0,0]);}
 }
 assert(max<5e-7);
 if(req.length) {
   const [app,plan,world,shore]=req.map(x=>resolve(x));
   const mask=['--terrain-shore-mask',shore],trust=['--shore-survey-trust','original-browser'];
   function flight(n,opts,pass=true,shot='inlet-shore'){
     const out=join(tmp,n);
     const p=spawnSync(app,['--check-scenery-once',plan,shot,world,out,...opts],{encoding:'utf8'});
     assert((p.status===0)===pass&&!existsSync(out),n+' '+p.stderr);
     return pass?JSON.parse(p.stdout):null;
   }
   const baseline=flight('normal-mask',mask),treatment=flight('source-measured-vote',[...mask,...trust]);
   const close=treatment.shoreSurvey;
   assert.equal(close?.transform,'original-browser');
   assert.equal(close?.unknownPolicy,'keep-original-local-response');
   assert.equal(close?.maskSHA256,baseline.shoreRaster.descriptor.maskSHA256);
   delete treatment.shoreSurvey;assert.deepEqual(baseline,treatment);assert(baseline.rendered===false);
   flight('without-mask',trust,false);
   flight('other-location',[...mask,...trust],false,'ridge-light');
   flight('other-mode',[...mask,'--shore-survey-trust','inferred'],false);
   const reference=flight('same-input-original-reference',[...mask,...trust,'--source-daylight-sky','original-browser']);
   assert.equal(reference.sourceDaylightSky,true);
   assert.deepEqual(reference.shoreSurvey,close);
   delete reference.shoreSurvey;reference.sourceDaylightSky=false;
   assert.deepEqual(reference,baseline);
   flight('daylight-without-trust',[...mask,'--source-daylight-sky','original-browser'],false);
   flight('additional-factor',[...mask,...trust,'--terrain-aerial','original-browser'],false);
   console.log('Actual inlet preflight: mask-only, known-vote, and exact matched daylight recipe; five refusals.');
 }
 console.log(`${cases.length} executed paired source vote cases, ${dry} complete dry votes suppress both false-water branches, max ${max}. Unknown falls back, no GPU render.`);
} finally {rmSync(tmp,{recursive:true,force:true});}
