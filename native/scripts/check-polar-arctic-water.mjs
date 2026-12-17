/* Execute pinned TSL Arctic wet partitions against the literal host MSL math. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,readFileSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
function cut(s,a,b){const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);}
const terrain=read('src/world/terrain/terrain-shader.ts'),ocean=read('src/world/terrain/ocean-shader.ts');
const geo=read('src/world/geo-math.ts'),atlas=read('src/world/streaming/atlas-compositor.ts');
const coverageSource=read('src/world/terrain/terrain-imagery.ts');
const shim=`
class V {
  constructor(v){this.v=v}
  op(y,f){const a=this.v,b=y instanceof V?y.v:y;return new V(Array.isArray(a)?a.map((x,i)=>f(x,Array.isArray(b)?b[i]:b)):Array.isArray(b)?b.map(x=>f(a,x)):f(a,b))}
  add(y){return this.op(y,(a,b)=>a+b)} sub(y){return this.op(y,(a,b)=>a-b)} mul(y){return this.op(y,(a,b)=>a*b)} div(y){return this.op(y,(a,b)=>a/b)}
  oneMinus(){return this.op(0,a=>1-a)} toVar(){return new V(this.v)}
  get x(){return float(this.v[0])} get y(){return float(this.v[1])} get z(){return float(this.v[2])} get w(){return float(this.v[3])}
  get r(){return this.x} get g(){return this.y} get b(){return this.z} get a(){return this.w}
}
const float=x=>new V(x),vec=(...a)=>new V(a.map(x=>x instanceof V?x.v:x)),vec2=vec,vec3=vec;
const max=(a,b)=>a.op(b,Math.max),min=(a,b)=>a.op(b,Math.min),clamp=(x,a,b)=>min(max(x,a),b);
const mix=(a,b,t)=>a.add(b.sub(a).mul(t));
const smoothstep=(a,b,x)=>{const t=Math.max(0,Math.min(1,(x.v-a.v)/(b.v-a.v)));return float(t*t*(3-2*t));};
const length=a=>float(Math.hypot(...a.v));
`;
const original=new Function('o',shim+
  strip(cut(ocean,'export function classifyCoast','export function shadeWater')).replace('export ','')+
  'const {h,land,raw,slope,mid,u,v}=o;const hC=float(h),tropical=float(0),slopeUp=float(slope),'+
  ' satLuma=float(raw[0]*.2126+raw[1]*.7152+raw[2]*.0722),snowMask=float(0),wMid=float(mid),rawSat=vec3(...raw),'+
  ' baseCentered=vec2(Math.abs(u-.5)*2,Math.abs(v-.5)*2),uBaseBounds={w:float(1)},xz=vec2(0,0);'+
  cut(coverageSource,'  const baseBox =','  const uvMid =')+
  'const {sea:spectralSea,waterEvidence}=classifyCoast(vec(h,0,0,land),rawSat,rawSat,inBaseColor,tropical);'+
  'const params={uniforms:{uTropical:tropical},surface:{sample:()=>({water:float(0),weight:float(0),bridge:float(0)})}};'+
  cut(terrain,'    const mapped = params.surface.sample(xz);','    const nearGeoFade =')+
  cut(terrain,'    const flatWater =','    const rockMask =')+
  'return [inBaseColor.v,waterMask.v,inlandWaterMask.v];');
const polar= cut(geo,'export function clampCPU','export interface ArchipelagoMasks')+
   cut(geo,'export function evaluatePolarElevation','export function classifyRegionFromGeo')+
   cut(atlas,'function paintPolarFallbackAtlas','// Fade only the boundaries');
const {elev,paint}=new Function('TILE_PX',strip(polar).replaceAll('export function ','function ')+
  '\nreturn {elev:evaluatePolarElevation,paint:paintPolarFallbackAtlas}')(256);
const named=readFileSync('native/Sources/TailfinMetal/PolarWaterMetal.swift','utf8');
const shader=cut(named,'    float polarLandCoverage','    """')
  .replaceAll('bounds.xy','float2(bounds.x,bounds.y)').replaceAll('farBounds.xy','float2(farBounds.x,farBounds.y)')
  .replaceAll('uint2(min(floor(pixel),float2(n-2)))','uint2(min(floor(pixel),float2(n-2)))');
const cpp=`
#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
using std::min;using std::max;using std::clamp;
#define device
using uint=unsigned;
struct float2 {float x,y;float2(float a,float b):x(a),y(b){} float2(float a):x(a),y(a){}};
struct uint2 {uint x,y;uint2(float2 a):x(a.x),y(a.y){} operator float2()const{return {float(x),float(y)};}};
struct float3 {float r,g,b;float3(float a,float c,float d):r(a),g(c),b(d){}};
struct float4 {float x,y,z,w;};
float2 operator-(float2 a,float2 b){return {a.x-b.x,a.y-b.y};}
float2 operator*(float2 a,float b){return {a.x*b,a.y*b};}
float2 abs(float2 a){return {std::abs(a.x),std::abs(a.y)};}
float2 floor(float2 a){return {std::floor(a.x),std::floor(a.y)};}
float2 min(float2 a,float2 b){return {min(a.x,b.x),min(a.y,b.y)};}
float2 clamp(float2 a,float b,float c){return {clamp(a.x,b,c),clamp(a.y,b,c)};}
float length(float2 a){return std::hypot(a.x,a.y);}
float dot(float3 a,float3 b){return a.r*b.r+a.g*b.g+a.b*b.b;}
float mix(float a,float b,float t){return a+(b-a)*t;}
float smoothstep(float a,float b,float x){const float t=clamp((x-a)/(b-a),0.f,1.f);return t*t*(3.f-2.f*t);}
`+shader+`
int main(){
 float h,land,r,g,b,s,mid,u,v;
 const float heights[4]={-2.f,3.f,9.f,-1.f};
 const float4 bounds={0,0,1,2};
 while(std::cin>>h>>land>>r>>g>>b>>s>>mid>>u>>v) {
    const float base=polarPhotoEvidence(float2(u,v),bounds);
    const auto wet=polarWet(h,s,land,float3(r,g,b),base,mid);
    std::cout<<std::setprecision(10)<<base<<' '<<wet.x<<' '<<wet.y<<' '<<polarLandCoverage(float2(u,v),bounds,heights)<<'\\n';
 }
}
`;
const near=[-32_000,32_000],rect={minX:near[0],maxX:near[1],minZ:near[0],maxZ:near[1]};
const rgb=new Uint8ClampedArray(256*256*4);
paint({drawImage(){}},256,rect,88,{canvas:{},ctx:{putImageData(){}},img:{data:rgb}});
const linear=n=>{const q=n/255;return q<.04045 ? q/12.92:((q+.055)/1.055)**2.4;};
const rows=[];
for(let i=0;i<1536;i++){
 const j=(i*8099)%65536,k=j*4,u=(j%256+.5)/256,v=(Math.floor(j/256)+.5)/256;
 const x=(u-.5)*64000,z=(v-.5)*64000,h=elev(88,x,z),land=Number(h>0);
 const raw=[1.07,1.035,1.02].map((v,k0)=>Math.min(1,linear(rgb[k+k0])*v));
 rows.push({h,land,raw,slope:1-(i%79)*.0001,mid:(i%7)/6,u,v});
}
for(const u of [0,.0002,.12,.24,.25,.26,.49,.75,.96,1])
 for(const v of [0,.15,.25,.51,.75,.82,.99,1])
  rows.push({h:-2,land:0,raw:[.012,.05,.082],slope:1,mid:.1,u,v});
const cli='native/.build/debug/TailfinMetal',flag='--check-polar-water-option';
const launch=['--polar-surface','arctic','--polar-coverage','original-browser','--renderer','experimental-hdr'];
const active=JSON.parse(execFileSync(cli,[flag,...launch,'--polar-arctic-water','original-browser'],{encoding:'utf8'}));
assert.equal(active.water,true);assert.equal(active.rendered,false);assert.equal(active.provider,false);
assert.equal(JSON.parse(execFileSync(cli,[flag,...launch],{encoding:'utf8'})).water,false);
for(const a of [launch.slice(0,2),['--polar-surface','antarctic',...launch.slice(2)]]){
 const r=spawnSync(cli,[flag,...a,'--polar-arctic-water','original-browser'],{encoding:'utf8'});
 assert.equal(r.status,1);assert.equal(r.stdout,'');
}
const scene=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(scene,/polarArcticWater,palette != nil[^]*surface\.heights === samples[^]*setFragmentBuffer\(surface\.heights,offset:0,index:PolarWaterMetal\.slot\)/);
assert.match(scene,/choose[^]*outsideClipmapData|outsideClipmapData\(s\.world\.xz,p\)/);
const tmp=mkdtempSync(join(tmpdir(),'tailfin-polar-wet-'));
try {
 const cc=join(tmp,'polar.cc'),exe=join(tmp,'check');
 writeFileSync(cc,cpp);execFileSync('c++',['-std=c++17','-O2',cc,'-o',exe],{stdio:'inherit'});
 const lines=execFileSync(exe,[],{encoding:'utf8',
  input:rows.map(r=>[r.h,r.land,...r.raw,r.slope,r.mid,r.u,r.v].join(' ')).join('\n')}).trim().split('\n');
 let worst=0,wetLeads=0,dryIce=0;
 assert.equal(lines.length,rows.length);
 for(let i=0;i<rows.length;i++){
   const row=rows[i],actual=lines[i].trim().split(/\s+/).map(Number);
   const q=x=>Math.max(0,Math.min(1,Math.max(.0008,Math.min(.9992,x))*2-.5));
   const px=q(row.u),py=q(row.v);
   const expected=[...original(row),px+py-2*px*py];
   expected.forEach((v,j)=>{const delta=Math.abs(v-actual[j]);assert(delta<2e-6,JSON.stringify([row,v,actual[j]]));worst=Math.max(worst,delta);});
   if(i<1536&&row.h<0&&actual[1]>.5)wetLeads++;
   if(i<1536&&row.h>0&&actual[1]<.5)dryIce++;
 }
 assert(wetLeads>200&&dryIce>0);
 console.log(JSON.stringify({rendered:false,provider:false,samples:rows.length,originalLeadsWithMajorityWater:wetLeads,
   iceSamplesBelowHalfWater:dryIce,maxScalarError:worst}));
}finally{rmSync(tmp,{recursive:true,force:true});}
