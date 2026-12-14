import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const volume=get('src/atmosphere/cloud-volume.ts');
const harborSource=get('src/world/city/city-reflections.ts');
const cut=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b,s.indexOf(a)));
const helpers=cut(volume,'  const offset = u.uWindOffset','  const layerSample =');
const cascade=cut(volume,'  const cascadeWeight =','  const sunlight =');
const cloud=cut(volume,'  const reflection =','\n  return {\n    update');
const city=cut(harborSource,'  const sample: HarborSample','  function render(');
const ocean=get('src/world/terrain/ocean-shader.ts');
const dirExpr=ocean.match(/const envRay = normalize\(([\s\S]+?)\n  \);/)[1];
class N {
  constructor(v){this.v=v}
  zip(b,op){const x=n(b).v;return new N(Array.from({length:Math.max(this.v.length,x.length)},(_,i)=>op(this.v[i%this.v.length],x[i%x.length])))}
  add(v){return this.zip(v,(a,b)=>a+b)} sub(v){return this.zip(v,(a,b)=>a-b)}
  mul(v){return this.zip(v,(a,b)=>a*b)} div(v){return this.zip(v,(a,b)=>a/b)}
  negate(){return this.mul(-1)} oneMinus(){return this.negate().add(1)}
  greaterThan(v){return this.zip(v,(a,b)=>a>b)} lessThan(v){return this.zip(v,(a,b)=>a<b)} and(v){return this.zip(v,(a,b)=>a&&b)}
  toConst(){return this} toVar(){return new N([...this.v])}
  assign(v){this.v=[...v.v];return this} addAssign(v){return this.assign(this.add(v))}
  mulAssign(v){return this.assign(this.mul(v))} level(){return this}
}
for(const [k,a] of Object.entries({x:[0],y:[1],z:[2],w:[3],a:[3],b:[2],xy:[0,1],xz:[0,2],rga:[0,1,3],rgb:[0,1,2]}))
 Object.defineProperty(N.prototype,k,{get(){return new N(a.map(i=>this.v[i]))}});
const n=v=>v instanceof N?v:new N(Array.isArray(v)?v:[v]),v=(...x)=>n(x.flatMap(a=>n(a).v));
const abs=x=>n(x).zip(0,Math.abs),clamp=(x,a,b)=>n(x).zip(a,Math.max).zip(b,Math.min);
const mix=(a,b,w)=>n(a).add(n(b).sub(a).mul(w)),dot=(a,b)=>n(n(a).mul(b).v.reduce((a,b)=>a+b));
const smooth=(a,b,x)=>{const t=clamp(n(x).sub(a).div(n(b).sub(a)),0,1);return t.mul(t).mul(n(3).sub(t.mul(2)))};
const normalize=x=>n(x).div(Math.hypot(...n(x).v)), reflect=(i,norm)=>n(i).sub(n(norm).mul(dot(i,norm)).mul(2));
const original=new Function('env',`const {n, v, abs, clamp, mix, dot, smooth, normalize, reflect}=env;
const float=n,vec2=v,vec3=v,vec4=v,smoothstep=smooth, sqrt=x=>n(x).zip(0,Math.sqrt), exp=x=>n(x).zip(0,Math.exp);
const max=(a,b)=>n(a).zip(b,Math.max),pow=(a,b)=>n(a).zip(b,Math.pow),Fn=f=>(...a)=>f(a);
const Loop=(count,f)=>{for(let i=0;i<count;i++)f({i:n(i)});}; const If=(x,f)=>{if(x.v[0])f()};
const EARTH_CURVATURE_FACTOR=.5/6371000,WEATHER_WORLD_SPAN=64000;
return row=>{
  const seen=[],shifts=[],uvs=[];
  let samples=0,lighting=0;
  const u={uWindOffset:n(row.wind).div(WEATHER_WORLD_SPAN),uCameraPos:n(row.camera),uCloudsEnabled:n(row.enabled?1:0),
   uCloudBase:n(row.base),uCloudTop:n(row.top),uCloudBaseAmbient:n(row.tint).div(.55),uGroundBounceColor:v(0,0,0),
   uLightColor:n(row.lightColor),uLightDir:n(row.light),uCloudDensityMult:n(row.density),uCloudSigma:n(row.sigma)};
  const far={uvw:p=>v((p.v[0]-row.placement[0])/row.span+.5,(p.v[2]-row.placement[1])/row.span+.5,0)};
  const sampleField=(p,b)=>{seen.push([p.v,b.v[0]]);return v(0,0,0,row.fields[samples++]);};
  const sampleLight=()=>n(row.lights[lighting++]);
  const active=n(row.enabled?1:0),matrix={mul:point=>{shifts.push(point.v);return n(row.screen)}};
  const map={texture:{}};
  const texture=(_t,uv)=>{uvs.push(uv.v);return n(row.reflectance);};
  `+strip(helpers+cascade+cloud+city)+`
  const view=vec3(.33,(row.sequence%55)*.013-.034,-.86),reflected=reflect(view.negate(),vec3(0,1,0));
  const ray=normalize(`+dirExpr+`);
  const sky=reflection(n(row.origin),ray,n(row.clear));
  const harbor=sample(sky,n(row.origin),n(row.normal),n(row.shore));
  return {sky:sky.v,ray:ray.v,harbor:harbor.v,seen,shifts,uvs};
  };`)({n,v,abs,clamp,mix,dot,smooth,normalize,reflect});
function close(a,b,t=1e-11){assert.equal(a.length,b.length);a.forEach((x,i)=> assert(Math.abs(x-b[i])<=t*Math.max(1,Math.abs(x)), x+' != '+b[i]));}
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--water-reflection-source']));
assert.equal(rows.length,256);
for(const [sequence,row] of rows.entries()){
  const result=original({...row,sequence});close(row.sky,result.sky);close(row.ray,result.ray);close(row.harbor,result.harbor);
  assert.equal(row.bands.length,result.seen.length);
  for(const [i,band] of row.bands.entries()){ close(band.position,result.seen[i][0]);close([band.blend],[result.seen[i][1]]); }
  if(result.shifts.length){close(row.shift,result.shifts[0]);close(row.uv,result.uvs[0]);}
}
const main=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert(main.includes('const float3 rgb=pairedPhoto;')&&!main.includes('rgb=pairedPhoto('));
console.log('Water reflection: 256 pinned cloud/harbor shader-expression replays, same-scene band and cache coordinates, sky composition, and projected sample UV/alpha.');
