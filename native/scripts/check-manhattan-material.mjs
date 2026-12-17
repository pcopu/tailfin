/* Compare literal covered custom facade math with the pinned original TSL. */
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
const src=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/world/city/city-material.ts'],{encoding:'utf8'});
const read=f=>readFileSync('native/Sources/TailfinMetal/'+f+'.swift','utf8');
const msl=read('VectorFacadeMetal');
const range=(a,b)=>{
  const i=src.indexOf(a),j=src.indexOf(b,i+1);
  assert(i>=0&&j>i);return src.slice(i,j);
};
assert.match(src,/const custom = site.w.greaterThan\(1\)/);
const oracle=new Function('q',[
 'class N {constructor(v){this.v=v instanceof N?v.v:v} add(v){return new N(this.v+new N(v).v)} sub(v){return new N(this.v-new N(v).v)} mul(v){return new N(this.v*new N(v).v)} select(a,b){return this.v?new N(a):new N(b)} toVar(){return this} addAssign(v){this.v+=new N(v).v} }',
 'const n=x=>new N(x),float=n,vec3=n,custom=n(true),tagged=n(false),accented=n(q.datum<-1.5),equipment=n(false);',
 'const paint=n(q.channel);paint.r=n(q.r);paint.b=n(q.b);',
 'const mix=(a,b,t)=>n(a).add(n(b).sub(a).mul(t)),pow=(a,b)=>n(Math.pow(n(a).v,n(b).v));',
 'const smoothstep=(a,b,x)=>{let t=Math.max(0,Math.min(1,(n(x).v-n(a).v)/(n(b).v-n(a).v)));return n(t*t*(3-2*t));};',
 'const vnoise2TSL=()=>n(q.noise), positionGeometry={xz:n(0),y:n(q.height)};',
 'const light=n(q.light),facade=n(q.facade),height=n(0),seed=n(.273),relative=n(0),roof=n(0),albedo=n(0),top=n(0);',
 range('const patina =','    const seed ='),range('const glazing =','    const blocks ='),
 range('const curtain =','    const sun ='),range('const bounce =','    const sky ='),
 'const interior=n(q.interior),dusk=n(1),lit=n(0);',
 range('const flood =','    lit.addAssign(face.mul(u.uLightningFlash)'),
 'return [patina.v,glazing.v,face.v,bounce.v,lit.v];'
].join('\n'));
const body=name=>{
  const m=msl.match(new RegExp('(?:float3|float) '+name+'\\([^{}]*\\) \\{([^}]+)\\}'));
  assert(m,name);return m[1].replace(/(\d\.?)f\b/g,'$1');
};
const mix=(a,b,t)=>a+(b-a)*t,smoothstep=(a,b,x)=>{let t=Math.min(1,Math.max(0,(x-a)/(b-a)));return t*t*(3-2*t);};
const glazing=new Function('paint','smoothstep',body('cityCustomGlazing'));
const bounce=new Function('localY','glazing','smoothstep','mix',body('cityCustomBounce'));
const face=new Function('patina','light','facade','glazing','mix',body('cityCustomFace'));
const night=new Function('patina','interior','glazing','accented',body('cityCustomNight'));
const patinaBody=msl.match(/float3 patina=([^;]+);/)[1].replace(/(\d\.?)f\b/g,'$1');
const patina=new Function('paint','accented','city_noise','local','pow','float3','return '+patinaBody);
assert.match(msl,/#ifdef TAILFIN_COVERED_CITY_CUSTOM\s+const bool custom=m.z==5.f;\s+#else\s+const bool custom=false;/);
assert.match(msl,/lit\+=\(custom \? cityCustomNight\(patina,interior,glazing,accented\):interior\)\*dusk/);
assert.match(read('LocalCaptureAncillary'),/v.material.z=5;v.material.w=item.material.y/);
assert.match(read('VectorBuildingsMetal'),/sourceCoveredCustom \? "\\n#define TAILFIN_COVERED_CITY_CUSTOM 1\\n":""/);
assert.match(read('HarborReflectionMetal'),/sourceCustom \? "\\n#define TAILFIN_COVERED_CITY_CUSTOM 1\\n":""/);
const main=read('main');
assert.match(main,/sourceCustom:sourcePackedCityCustomMaterial && sourcePackedHarborPhoto != nil/);
const dryFlags=main.slice(main.indexOf('let flags:Set<String>=["--director-cloud-phase"'),main.indexOf('let rendering=try ShowcaseRendering(options:([archive.path]+extras)'));
assert.match(dryFlags,/"--director-city-manhattan-material"/);
assert.match(dryFlags,/"--director-city-authored-material"/);
let rows=0,max=0;
for(const [r,b] of [[.1,.03],[.36,.36],[.41,.436],[.64,.72],[.023,.71],[.95,1]])
 for(const datum of [0,-1,-2,-3,14])for(const height of [-300,-125,0,44,400,795,900])
  for(const light of [.06,.43,.83,1.4])for(const facade of [.0,.4,1])for(const noise of [.03,.73])for(const interior of [.04,.2,1]){
    const q={r,b,datum,height,light,facade,noise,interior,channel:(r+b)*.5};
    const g=glazing({r,b},smoothstep),p=patina(q.channel,datum<-1.5,()=>noise,{xz:0},Math.pow,x=>x);
    const actual=[p,g,face(p,light,facade,g,mix),bounce(height,g,smoothstep,mix),night(p,interior,g,datum<-1.5)];
    const expected=oracle(q);assert(actual.every(Number.isFinite),actual);
    max=Math.max(max,...actual.map((v,i)=>Math.abs(v-expected[i])));rows++;
  }
assert(max<1e-12,max);
console.log(rows+' source custom paint/glass/canopy/bounce/night rows, max arithmetic delta '+max+'. No Apple or appearance assertion.');
if(process.argv.includes('--linked')){
  const cli='native/.build/debug/TailfinMetal';
  const run=(...args)=>JSON.parse(execFileSync(cli,args,{maxBuffer:32*1024*1024}));
  const bridge=new Set(['towerBridge','brooklyn','harbour','gate']);
  const catalog=run('--check-authored-landmark-catalog');
  assert.equal(catalog.length,32);
  let total=0,accented=0,minPaint=0xffffff,maxPaint=0;
  for(const [id] of catalog){
    const b=bridge.has(id),raw=run(b?'--check-bridge-landmark':'--check-city-landmark',id),stride=b?8:10;
    for(let i=0;i<raw.length;i+=stride){
      const paint=raw[i+(b?6:9)],datum=raw[i+(b?7:8)];
      assert(Number.isInteger(paint) && paint>1 && paint<=0xffffff && Number.isFinite(datum));
      // The original uses site.w > 1 for every such vertex, regardless of city.
      if(datum < -1.5)accented++;
      minPaint=Math.min(minPaint,paint);maxPaint=Math.max(maxPaint,paint);total++;
    }
  }
  assert.deepEqual([total,accented,minPaint,maxPaint],[491646,34284,1611945,16768413]);
  console.log(catalog.length+' original sites / '+total+' typed custom surface vertices; '+accented+' original accent vertices.');
}
