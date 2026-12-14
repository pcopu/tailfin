import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
const pin='522c6550e0181cd64bef41434d4a724f6037a105',source=execFileSync('git',['show',pin+':src/atmosphere/windshield-rain.ts'],{encoding:'utf8'});
const cut=(a,b)=>source.slice(source.indexOf(a),source.indexOf(b,source.indexOf(a)));
const aperture=cut('        const horizLen =','        If(glassMask');
const flow=cut('          const flow =','          const travelDist');
const optics=cut('            const beadOffset','            // Bead optical shading');
class N {
  constructor(v){this.v=v}
  zip(b,op){const y=n(b).v;return new N(Array.from({length:Math.max(this.v.length,y.length)},(_,i)=>op(this.v[i%this.v.length],y[i%y.length])))}
  add(x){return this.zip(x,(a,b)=>a+b)}sub(x){return this.zip(x,(a,b)=>a-b)}
  mul(x){return this.zip(x,(a,b)=>a*b)}div(x){return this.zip(x,(a,b)=>a/b)}
  negate(){return this.mul(-1)}oneMinus(){return this.negate().add(1)}
  greaterThan(x){return this.zip(x,(a,b)=>a>b)}select(a,b){return this.v[0]?a:b}
  toConst(){return this}toVar(){return new N([...this.v])}
  assign(x){this.v=[...x.v];return this}level(){return this}
}
for(const [name,indices] of Object.entries({x:[0],y:[1],z:[2],g:[1],a:[3],rgb:[0,1,2]}))
 Object.defineProperty(N.prototype,name,{get(){return new N(indices.map(i=>this.v[i]))}});
const n=x=>x instanceof N?x:new N(Array.isArray(x)?x:[x]),v=(...xs)=>new N(xs.flatMap(x=>n(x).v));
const mix=(a,b,t)=>n(a).add(n(b).sub(a).mul(t));
const clamp=(x,a,b)=>n(x).zip(a,Math.max).zip(b,Math.min);
const smooth=(a,b,x)=>{const t=clamp(n(x).sub(a).div(n(b).sub(a)),0,1);return t.mul(t).mul(n(3).sub(t.mul(2)));};
const oracle=new Function('n','v','mix','clamp','smooth',`
const float=n,vec2=v,vec3=v,smoothstep=smooth,
 abs=x=>n(x).zip(0,Math.abs),max=(a,b)=>n(a).zip(b,Math.max),atan=(a,b)=>n(a).zip(b,Math.atan2),
 length=x=>n(Math.hypot(...n(x).v)),normalize=x=>n(x).div(length(x)),If=(a,b)=>{if(a.v[0])b();};
return row=>{
 const dirL=n(row.ray),sceneDist=n(row.distance),uvCoord=n(row.uv),beadNorm=n(row.normal),beadHgt=n(row.beadHeight),
   beadCov=n(row.coverage),trailFilm=n(row.film),rivNoise=v(0,row.river,0),splashRing=n(row.ring),baseRgb=n(row.base);
 const u={uCloudsEnabled:n(row.cloudy?1:0),uCloudBaseAmbient:n(row.ambient)};
 const sceneColorNode={sample:()=>n(row.scene)},resolvedCloudTex={sample:()=>n(row.cloud)},result=baseRgb.toVar();
 `+aperture+flow+optics+`
 return {angles:g.v,uv:refrUv.v,mask:glassMask.v,refracted:refrRgb.v,display:result.v};};`)(n,v,mix,clamp,smooth);
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--windshield-source']));
assert.equal(rows.length,576);
for(const r of rows) {
  const o=oracle(r);
  for(const [name,v] of Object.entries({angles:r.hit.angles,uv:r.hit.uv,mask:[r.hit.mask],refracted:r.refracted,display:r.display})){
    const expected=[o[name]].flat();
    v.forEach((actual,i)=>assert(Math.abs(actual-expected[i])<1e-12,name));
  }
}
const pipeline=readFileSync('native/Sources/TailfinMetal/CloudScenePipeline.swift','utf8');
const shader=readFileSync('native/Sources/TailfinMetal/WindshieldMetal.swift','utf8');
const graph=readFileSync('native/Sources/TailfinMetal/CloudRenderGraph.swift','utf8');
assert(pipeline.indexOf('clouds.resolvedTexture(serial:resolvedTicket)')>pipeline.indexOf('graphTicket=try clouds.encode'));
assert(pipeline.indexOf('try note(.windshield)',pipeline.indexOf('graphTicket=try clouds.encode'))<pipeline.lastIndexOf('try note(.display)'));
assert(shader.includes('out !== resolved')&&shader.includes('resolved ?? dryCloud')&&graph.includes('tracking==serial ? pendingResolved : nil'));
assert(!shader.includes('resolved.write')&&!shader.includes('image.write'));
console.log('Windshield: 576 pinned projection/read-only scene/cloud refractions and optical trail/splash blends; eight clear/cloudy display schedules and history isolation checks.');
