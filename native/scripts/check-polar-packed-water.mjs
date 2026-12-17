/* Exercise the original packed Arctic DEM opt-in and execute pinned TSL on its exact linked bytes. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {stripTypeScriptTypes as strip} from 'node:module';
const cli='native/.build/debug/TailfinMetal',pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);};
const flags=(...keys)=>keys.flatMap(key=>['--'+key,'original-browser']);
const args=mode=>['--polar-surface',mode,'--renderer','experimental-hdr','--cloud-field','original',
 ...flags('polar-coverage','polar-macro-normals','polar-detail-profile','polar-packed-mid','polar-packed-detail','polar-packed-far')];
const opt='--check-polar-atmosphere-option',apply=flags('polar-arctic-water','polar-packed-water');
const control=JSON.parse(execFileSync(cli,[opt,...args('arctic')]));
assert.equal(control.packedWater,undefined);assert.equal(control.water,false);
assert.deepEqual(JSON.parse(execFileSync(cli,[opt,...args('arctic'),...apply])),{...control,water:true,packedWater:true});
const cloud=flags('polar-water-clouds'),lowSun=flags('polar-terrain-sun');
assert.deepEqual(JSON.parse(execFileSync(cli,[opt,...args('arctic'),...apply,...cloud])),
 { ...control,water:true,packedWater:true,waterClouds:true });
assert.deepEqual(JSON.parse(execFileSync(cli,[opt,...args('arctic'),...apply,...lowSun])),
 { ...control,water:true,packedWater:true,terrainSun:true });
assert.deepEqual(JSON.parse(execFileSync(cli,[opt,...args('arctic'),...apply,...cloud,...lowSun])),
 { ...control,water:true,packedWater:true,waterClouds:true,terrainSun:true });
const noNormals=args('arctic').filter((x,i,a)=>x!=='--polar-macro-normals'&&a[i-1]!=='--polar-macro-normals');
const invalid=[
 [...args('antarctic'),...apply],[...args('arctic'),...flags('polar-arctic-water')],
 [...args('arctic'),...flags('polar-packed-water')],[...args('arctic').slice(0,-2),...apply],
 [...noNormals,...apply],[...noNormals,...apply,...lowSun],
 [...args('arctic'),...apply,...flags('polar-land-material')],
 [...args('arctic'),...apply,...flags('polar-packed-water')],
 [...args('arctic'),...apply,'--polar-origin','88,179.95',...flags('polar-rebase')]
];
for(const arr of invalid){
 const r=spawnSync(cli,[opt,...arr],{encoding:'utf8'});assert.equal(r.status,1);assert.equal(r.stdout,'');
}
const source=read('src/world/terrain/terrain-dem-sampler.ts');
const terrain=read('src/world/terrain/terrain-geometry.ts');
const shim=`
class V {
 constructor(v){this.v=v;}
 op(y,f){const a=this.v,b=y instanceof V?y.v:y;return new V(Array.isArray(a)?a.map((x,i)=>f(x,Array.isArray(b)?b[i]:b)):Array.isArray(b)?b.map(x=>f(a,x)):f(a,b));}
 add(y){return this.op(y,(a,b)=>a+b);} sub(y){return this.op(y,(a,b)=>a-b);}
 mul(y){return this.op(y,(a,b)=>a*b);} div(y){return this.op(y,(a,b)=>a/b);}
 oneMinus(){return this.op(0,a=>1-a);} toVar(){return new V(this.v);}
 assign(x){this.v=x.v;} addAssign(x){this.assign(this.add(x));}
 get x(){return float(this.v[0]);} get y(){return float(this.v[1]);} get z(){return float(this.v[2]);} get w(){return float(this.v[3]);}
 get xy(){return new V(this.v.slice(0,2));} get xz(){return new V([this.v[0],this.v[2]]);} get r(){return this.x;}
}
const raw=x=>x instanceof V?x.v:x;
const float=float=>new V(raw(float)),vec2=(...v)=>new V(v.length===1?[raw(v[0]),raw(v[0])]:v.map(raw)),
 vec3=(...v)=>new V(v.map(raw)),vec4=(...v)=>new V(v.map(raw));
const Fn=f=>(...args)=>f(args),fold=f=>x=>x.op(0,f),floor=fold(Math.floor),abs=fold(Math.abs),fract=fold(x=>x-Math.floor(x));
const length=x=>float(Math.hypot(...x.v)),dot=(a,b)=>float(a.v.reduce((sum,x,i)=>sum+x*b.v[i],0)),
 min=(a,b)=>a.op(b,Math.min),max=(a,b)=>a.op(b,Math.max),mix=(a,b,w)=>a.add(b.sub(a).mul(w)),
 clamp=(v,a,b)=>min(max(v,a),b),smoothstep=(a,b,x)=>{const t=clamp(x.sub(a).div(b.sub(a)),0,1);return t.mul(t).mul(float(3).sub(t.mul(2)));};
const BASE_DEM_SIZE=1024,MID_DEM_SIZE=1024,DETAIL_DEM_SIZE=1536,OPEN_OCEAN_BED_Y=-46,
 uBaseBounds=vec4(-110000,-110000,1/220000,1),
 uMidBounds=vec4(-32000,-41000,1/64000,1),uDetailBounds=vec4(-7000,-13000,1/14000,1);
const texture=(tex,uv)=>({level:()=>new V(read(tex,...uv.v))});
const [baseDemTex,midDemTex,detailDemTex]=[0,1,2];
`;
const extracted=strip(cut(terrain,'export const hash21TSL','export const fbm3TSL')
 +cut(terrain,'export const fbm3TSL','export function createClipmapGeometry')+
 cut(source,'function demUv','export function createTerrainDemSamplers')+
 cut(source,'  const computeMidWeightTSL','  const sampleTerrainSunTSL')).replaceAll('export const ','const ');
const grids=['far','mid','detail'].map((name,i)=>{
 const size=i===2?1536:1024;
 const bytes=execFileSync(cli,['--check-polar-packed-'+name,'arctic',...(i===2?['standard']:[])],{maxBuffer:20*1024*1024,timeout:140000});
 assert.equal(bytes.length,size*size*8);return [new DataView(bytes.buffer,bytes.byteOffset,bytes.byteLength),size];
});
const lerp=(a,b,t)=>a+(b-a)*t,clamp=(v,min,max)=>Math.min(max,Math.max(min,v));
const originalSun=strip(cut(source,'  const sampleTerrainSunTSL','  return { computeMidWeightTSL,'));
const ref=new Function('read',shim+extracted+originalSun+`;return {
 ground:(x,z)=>sampleTerrainDemTSL(vec2(x,z)).v,
 sun:(x,z,sx,sy,sz)=>{const p=vec2(x,z);return sampleTerrainSunTSL(p,vec3(sx,sy,sz),computeMidWeightTSL(p)).v;}
};`)((tier,u,v)=>{
 const [d,n]=grids[tier],p=clamp(u*n-.5,0,n-1),q=clamp(v*n-.5,0,n-1),
  x=Math.floor(p),z=Math.floor(q),a=Math.min(x+1,n-1),b=Math.min(z+1,n-1);
 return [0,1,2,3].map(k=>{
   const t=(i,j)=>d.getFloat16((j*n+i)*8+k*2,true);
   return lerp(lerp(t(x,z),t(a,z),p-x),lerp(t(x,b),t(a,b),p-x),q-z);
 });
});
let ice=0,lead=0,partial=0,openSamples=0,sunChange=0,minLowSun=1,minHighSun=1;
for(let z=-12950;z<=-101;z+=137.3)for(let x=-6917;x<=6750;x+=133.7){
 const [h,s,t,p]=ref.ground(x,z);
 assert([h,s,t,p].every(Number.isFinite));assert(p>=0&&p<=1);
 ice+=Number(p>=.999);lead+=Number(p<=.001);partial+=Number(p>.001&&p<.999);
 if(p<=.001)for(const az of [35,99,170,245,315]){
   const a=az*Math.PI/180,e=Math.PI/180;
   const at=b=>ref.sun(x,z,Math.cos(b)*Math.sin(a),Math.sin(b),-Math.cos(b)*Math.cos(a));
   const low=at(e),high=at(e*24);
   assert(low>=.2&&low<=1&&high>=.2&&high<=1);
   openSamples++;sunChange+=Number(low<.98);
   minLowSun=Math.min(minLowSun,low);minHighSun=Math.min(minHighSun,high);
 }
}
assert(ice>100&&lead>100&&partial>10);assert.deepEqual(ref.ground(-109000,10000),[-46,0,0,0]);
assert(openSamples===5*lead&&sunChange>1000&&minLowSun<.8&&minHighSun===1);
const originalLand=read('src/world/terrain/terrain-shader.ts');
assert.match(originalLand,/\.mul\(sampleTerrainSunTSL\(xz, uSunDir, wMid\)\)[^]*const water = shadeWater\([^]*cloudTransmittance,/);
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const wet=cut(host,'#ifdef TAILFIN_POLAR_WATER\n        const float2 plane=','#elif defined(TAILFIN_LOCAL_OCEAN)');
assert.equal(createHash('sha256').update(wet).digest('hex'),'fd7e3c91e5835f4765ca24021bea3381892c8711a6099c2050b54c219bacb2a4');
assert.match(host,/if\(outsideClipmapData\(s\.world\.xz,p\)\) discard_fragment\(\);[^]*#ifdef TAILFIN_POLAR_PACKED_WATER/);
assert.match(host,/const float4 ground=mix\(mix\(far,middle,wMiddle\),near,wNear\);/);
assert.match(host,/polarWet\(ground\.x,polarMacroNormal\(ground\.yz\)\.y,ground\.w,raw,/);
assert.match(host,/OceanOptics lead=oceanColor\(plane,ground\.x,view,footprint/);
const high=cut(host,'#ifdef TAILFIN_POLAR_PACKED_WATER\n        {','#ifdef TAILFIN_POLAR_WATER\n        const float2 plane=');
const optical=s=>cut(s,'const float footprint=max','        #endif').replace(/\s/g,'');
const selected=high.replace(/\s*#ifdef TAILFIN_POLAR_TERRAIN_SUN\s*\*polarLandSun\s*#endif\s*;/,';');
assert.notEqual(selected,high);
assert.equal(optical(selected).replaceAll('ground.x','h'),optical(wet));

console.log(JSON.stringify({rendered:false,provider:false,validChoices:4,refusals:invalid.length,solidAlphaSites:ice,openAlphaSites:lead,mixedAlphaSites:partial,openSamples,sunChange,minLowSun,minHighSun,uncoveredClipGuardUnchanged:true}));
