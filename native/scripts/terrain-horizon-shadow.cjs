const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/world/terrain/terrain-dem-sampler.ts'],{encoding:'utf8'});
const body=source.slice(source.indexOf('  const sampleTerrainSunTSL ='),source.indexOf('  return { computeMidWeightTSL'));
const {stripTypeScriptTypes}=require('node:module');
const run=new Function('r','sample',`
 class N {
  constructor(v){this.v=v} get x(){return new N(this.v[0])} get y(){return new N(this.v[1])}
  get z(){return new N(this.v[2])} get xy(){return new N(this.v.slice(0,2))}
  get xz(){return new N([this.v[0],this.v[2]])}
  op(arg,f){const x=arg instanceof N?arg.v:arg;return new N(Array.isArray(this.v)?this.v.map((v,i)=>f(v,Array.isArray(x)?x[i]:x)):f(this.v,x))}
  add(b){return this.op(b,(a,b)=>a+b)} sub(b){return this.op(b,(a,b)=>a-b)}
  mul(b){return this.op(b,(a,b)=>a*b)} div(b){return this.op(b,(a,b)=>a/b)}
  toVar(){return new N(this.v)} assign(n){this.v=n.v}
 }
 const Fn=f=>(...args)=>f(args),float=x=>new N(x),max=(a,b)=>float(Math.max(a.v,b.v));
 const mix=(a,b,c)=>a.add(b.sub(a).mul(c));
 const smoothstep=(a,b,x)=>{let t=Math.min(1,Math.max(0,(x.v-a.v)/(b.v-a.v)));return float(t*t*(3-2*t));};
 const MID_DEM_SIZE=r.size??257,midDemTex={},uMidBounds=new N([0,0,r.inv,1]),demUv=(p,n)=>p.mul(n-1).add(.5).div(n);
 const texture=(_t,uv)=>({level:(lod)=>{const [x,y]=uv.v;return {r:float(sample ? sample(x,y,lod.v) : x*1460+y*240+950*Math.sin(x*24)*Math.cos(y*14)-250)};}});
 `+stripTypeScriptTypes(body,{mode:'strip'})+
 ';return sampleTerrainSunTSL(new N([r.x/r.inv,r.y/r.inv]),new N([r.sx,r.sy,r.sz]),float(r.weight)).v;');
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-terrain-horizon-shadow']));
for(const r of rows){assert(Math.abs(run(r)-r.light)<1e-12);assert.equal(r.calls,r.weight===0?0:9);}
console.log(rows.length+' pinned direct terrain horizon samples; zero-weight receivers do not access the mid grid');

const {readFileSync}=require('node:fs');
const native=readFileSync('native/Sources/TailfinMetal/TerrainPackedDEMMetal.swift','utf8');
const live=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const fn=native.slice(native.indexOf('float packedMidTerrainSun'),native.indexOf('float4 packedTerrain'));
const get=(regex)=>{const match=fn.match(regex);assert(match,regex);return match.slice(1).map(Number)};
const probes=fn.match(/offsets\[8\]=\{([^}]+)\}/)[1].match(/[.0-9]+/g).map(Number);
const [mul,offset,side]=get(/uv=\(raw\*([0-9.]+)f\+([0-9.]+)f\)\/([0-9.]+)f/);
const [raise]=get(/level\(0\)\)\.r,0.f\)\+([0-9.]+)f/);
const [low,hi,atten]=get(/smoothstep\(([-.0-9]+)f,([.0-9]+)f,sun.y-horizon\),weight\*([.0-9]+)f/);
assert.match(fn,/weight<=0.f\) return 1.f/);
assert.match(fn,/height.get_width\(\)!=1024u \|\| height.get_height\(\)!=1024u/);
assert.match(live,/#if defined\(TAILFIN_PACKED_DEM\) && \(defined\(TAILFIN_CAPTURE_ANCILLARY\) \|\| defined\(TAILFIN_DIRECTOR_PACKED_TERRAIN_SUN\)\)\s+const float terrainSun=packedMidTerrainSun\(s.world.xz,p.sun.xyz,rings.mid,midDEM\)/);
assert.match(live,/sourcePackedTerrainSun && packedDEM && biome \? "#define TAILFIN_DIRECTOR_PACKED_TERRAIN_SUN/);
assert.match(live,/values.count==3,let mid=values\[1\]\.dem,\s+mid.pixelFormat == \.rgba16Float,mid.width==TerrainPackedDEM.sizes\[1\],mid.height==TerrainPackedDEM.sizes\[1\]/);
assert.match(live,/if showcase != nil,sourcePackedTerrainSun,!packedTerrainSunBound \{throw CloudRenderGraph.Issue.layout\}/);
assert.match(live,/encoder.setFragmentTexture\(values\[index\].dem,index:21\+index\)/);
assert.deepEqual(probes,[125,260,510,950,1600,2600,4100,6400]);
const world=execFileSync('git',['show',pin+':src/world/world-constants.ts'],{encoding:'utf8'});
assert.match(world,/MID_DEM_SIZE = 1024/);
const atlas=execFileSync('git',['show',pin+':src/world/streaming/atlas-buffers.ts'],{encoding:'utf8'});
assert.match(atlas,/tex.minFilter = THREE.LinearFilter/);
assert.match(atlas,/tex.magFilter = THREE.LinearFilter/);
const interp=(a,b,x)=>a+(b-a)*x;
const sat=(x,a,b)=>Math.max(a,Math.min(b,x));
const ss=(a,b,x)=>{const t=sat((x-a)/(b-a),0,1);return t*t*(3-2*t)};
const grid=new Float32Array(1024*1024);
for(let y=0;y<1024;y++)for(let x=0;x<1024;x++)
 grid[y*1024+x]=Math.round((x*.31+y*.19+750*Math.sin(x*.013)*Math.cos(y*.017)-380)*8)/8;
const bilinear=(x,y,lod)=>{
 assert.equal(lod,0);
 const a=sat(x*1024-.5,0,1023),b=sat(y*1024-.5,0,1023),i=Math.floor(a),j=Math.floor(b);
 const h=Math.min(i+1,1023),k=Math.min(j+1,1023);
 return interp(interp(grid[j*1024+i],grid[j*1024+h],a-i),interp(grid[k*1024+i],grid[k*1024+h],a-i),b-j);
};
let clear=0,shade=0,clamped=0,compared=0;
for (const inv of [1/920,1/6650,1/28000]) for (let k=0;k<512;k++) {
 const x=((k*717)%997)/997,y=((k*557+123)%991)/991,theta=k*.14,sy=-.14+k%49*.011;
 const sx=Math.cos(theta)*Math.sqrt(1-sy*sy),sz=Math.sin(theta)*Math.sqrt(1-sy*sy);
 const ax=2*Math.abs(x-.5),ay=2*Math.abs(y-.5),w=1-ss(.72,.98,interp(Math.max(ax,ay),Math.hypot(ax,ay),.5));
 const row={x,y,inv,sx,sy,sz,weight:w,size:1024};
 const a=(x*mul+offset)/side,b=(y*mul+offset)/side;
 const receiver=Math.max(bilinear(a,b,0),0)+raise;
 let horizon=-1;
 for(const d of probes){
   const u=a+sx*inv*d,v=b+sz*inv*d;
   if(w>0 && (u<0||u>1||v<0||v>1))clamped++;
   horizon=Math.max(horizon,(bilinear(u,v,0)-receiver)/d);
 }
 const got=interp(1,ss(low,hi,sy-horizon),w*atten);
 assert(Math.abs(run(row,bilinear)-got)<1e-12);
 if(got<.999)shade++;else clear++;
 compared++;
}
assert(shade>100&&clear>100&&clamped>100);
console.log(compared+' packed 1024² source-matched level-0 receiver/probe cases; '+clamped+' out-of-range probes use original clamp-to-edge behavior.');
