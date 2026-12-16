// Source-only differential. Execute exact private browser terrain sampling and
// native shader arithmetic on the same admitted finite DEM; do not render.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes} from 'node:module';

const [overlayPath,pairPath,wetPointsPath]=process.argv.slice(2);
assert(overlayPath && pairPath,'Provide the verified finite original terrain source and TFPAIR1 capsule');
const hash=x=>createHash('sha256').update(x).digest('hex');
const overlay=readFileSync(overlayPath,'utf8'),pair=readFileSync(pairPath);
assert.equal(hash(overlay),'36a6cffbc9aa0b3cf67bf4665a061a81b0a79877c5b8ea5b10c70930854070af');
assert.equal(hash(pair),'8fe11358605b5c5dcedbbb870274c625d11d1e96af6c0194c47ac21f304f629c');
const grid=257,origin=-11000,spacing=85.9375,size=22000,start=12+pair.readUInt32LE(8);
function cut(s,a,b) {const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);}
class Node {
  constructor(value){this.value=value.map(Math.fround)}
  zip(b,f){const y=n(b).value;return new Node(Array.from({length:Math.max(y.length,this.value.length)},(_,i)=>f(this.value[i%this.value.length],y[i%y.length])))}
  add(b){return this.zip(b,(a,b)=>a+b)} sub(b){return this.zip(b,(a,b)=>a-b)}
  mul(b){return this.zip(b,(a,b)=>a*b)} div(b){return this.zip(b,(a,b)=>a/b)}
  toVar(){return new Node([...this.value])}
  assign(b){this.value=[...n(b).value];return this}
  level(){return this}
}
for(const [k,i] of Object.entries({x:0,y:1,z:2,r:0}))Object.defineProperty(Node.prototype,k,{get(){return n(this.value[i]);}});
Object.defineProperty(Node.prototype,'xz',{get(){return new Node([this.value[0],this.value[2]])}});
const n=x=>x instanceof Node?x:new Node(Array.isArray(x)?x:[x]), v=(...x)=>new Node(x.flatMap(t=>n(t).value));
const max=(a,b)=>n(a).zip(b,Math.max),min=(a,b)=>n(a).zip(b,Math.min),clamp=(a,b,c)=>min(max(a,b),c);
const mix=(a,b,t)=>n(a).add(n(b).sub(a).mul(t));
const smoothstep=(a,b,raw)=>{const t=clamp(n(raw).sub(a).div(n(b).sub(a)),0,1);return t.mul(t).mul(t.mul(-2).add(3));};
const step=(a,b)=>n(b).zip(a,(b,a)=>b>=a?1:0),floor=a=>n(a).zip(0,Math.floor);
const tex=(_ignored,uv)=>{
  const ij=uv.value.map(x=>Math.round(x*grid-.5));assert(ij.every(x=>x>=0&&x<grid));
  return n(pair.readFloatLE(start+(ij[1]*grid+ij[0])*4));
};
const original=new Function('ctx',`const {n,v,max,min,clamp,mix,smoothstep,step,floor,tex,grid,origin,spacing,size}=ctx;
const float=n,vec2=v,vec3=v,vec4=v,Fn=f=>(...a)=>f(a),elevation=null,texture=tex;
`+stripTypeScriptTypes(cut(overlay,'  const gridUV =','  const samplers:'))+
'\nreturn (x,z,sun)=>sampleTerrainSunTSL(v(x,z),v(...sun)).value[0];'
)({n,v,max,min,clamp,mix,smoothstep,step,floor,tex,grid,origin,spacing,size});
const scene=readFileSync(new URL('../Sources/TailfinMetal/main.swift',import.meta.url),'utf8'),
      optics=readFileSync(new URL('../Sources/TailfinMetal/OceanMetal.swift',import.meta.url),'utf8');
assert(scene.includes('pairedWetTerrainSun(s.world.xz,p.sun.xyz,p.grid,pairedWetElevations):1.f;'));
assert(scene.includes('0.f,0.f,sunlight);')&&scene.includes('encoder.setFragmentBuffer(samples,offset:0,index:18)'));
assert(optics.includes('const bool modulateSun=mapped || sunlight<1.f;'));
const metal=cut(readFileSync(new URL('../Sources/TailfinMetal/PairedWaterSunMetal.swift',import.meta.url),'utf8'),
 '    float pairedWetHeight','#define TAILFIN_PAIRED_WATER_TERRAIN_SUN')
 .replaceAll('grid.xy','float2(grid.x,grid.y)').replaceAll('sun.xz','float2(sun.x,sun.z)');
const cpp=`
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <vector>
#define device
using uint=unsigned;
using std::min; using std::max;
struct float2 {float x,y; float2(float a,float b):x(a),y(b){} };
struct float3 {float x,y,z;};
struct float4 {float x,y,z,w;};
float2 operator+(float2 a,float2 b){return {a.x+b.x,a.y+b.y};}
float2 operator+(float2 a,float b){return {a.x+b,a.y+b};}
float2 operator-(float2 a,float2 b){return {a.x-b.x,a.y-b.y};}
float2 operator/(float2 a,float b){return {a.x/b,a.y/b};}
float2 operator*(float2 a,float b){return {a.x*b,a.y*b};}
float2 min(float2 v,float b){return {min(v.x,b),min(v.y,b)};}
float2 floor(float2 v){return {std::floor(v.x),std::floor(v.y)};}
float2 clamp(float2 v,float a,float b){return {std::clamp(v.x,a,b),std::clamp(v.y,a,b)};}
float mix(float a,float b,float t){return a+(b-a)*t;}
float smoothstep(float a,float b,float x){float t=std::clamp((x-a)/(b-a),0.f,1.f);return t*t*(3.f-2.f*t);}
`+metal+`
int main(int argc, char **argv){
  std::ifstream in(argv[1],std::ios::binary); in.seekg(${start});
  std::vector<float> h(${grid}*${grid});
  if(!in.read(reinterpret_cast<char*>(h.data()),h.size()*sizeof(float)))return 1;
  float x,z,sx,sy,sz;
  while(std::cin>>x>>z>>sx>>sy>>sz) std::cout<<std::setprecision(10)
    <<pairedWetTerrainSun(float2(x,z),{sx,sy,sz},{-11000,-11000,85.9375,257},h.data())<<std::endl;
}
`;
const sun=(alt,dir)=>{const a=alt*Math.PI/180,b=dir*Math.PI/180;return [Math.cos(a)*Math.sin(b),Math.sin(a),-Math.cos(a)*Math.cos(b)];};
const golden=sun(14,238),clear=sun(24,254),positions=wetPointsPath?JSON.parse(readFileSync(wetPointsPath,'utf8')).map(x=>x.position):[];
const wet=positions.flatMap(([x,_,z])=>[[x,z,...golden],[x,z,...clear]]);
const axis=[-11000,-10999.99,-10554.23,-8792.036,-4000,0,4000,8792.036,10554.23,10999.99,11000];
const boundary=axis.flatMap(x=>axis.flatMap(z=>[golden,clear,sun(3,50),sun(40,149)].map(s=>[x,z,...s])));
const dense=Array.from({length:4096},(_,i)=>{
  const [a,b]=[(i*30347%104729)/104729,(i*4591%115249)/115249];
  return [a*size+origin,b*size+origin,...(i%2?golden:clear)];
});
const pts=[...wet,...boundary,...dense];
const tmp=mkdtempSync(join(tmpdir(),'tailfin-wet-light-'));
try {
  const main=join(tmp,'main.cc'),program=join(tmp,'oracle');
  writeFileSync(main,cpp);
  execFileSync('c++',['-std=c++17','-O2',main,'-o',program],{stdio:'pipe'});
  const actual=execFileSync(program,[pairPath],{input:pts.map(x=>x.join(' ')).join('\n'),
    encoding:'utf8',maxBuffer:2*1024*1024}).trim().split('\n').map(Number);
  assert.equal(actual.length,pts.length);
  let error=0;
  const scoped=pts.map(([x,z,...s],i)=>{
    const ref=original(x,z,s);
    assert(Number.isFinite(ref)&&Number.isFinite(actual[i]));
    assert(actual[i]>=0.199999&&actual[i]<=1);
    error=Math.max(error,Math.abs(ref-actual[i]));
    return ref;
  });
  assert(error<.000045,'Pinned shader arithmetic disagrees: '+error);
  const frame={golden:scoped.slice(0,wet.length).filter((_,i)=>i%2===0),clear:scoped.slice(0,wet.length).filter((_,i)=>i%2===1)};
  const report=Object.fromEntries(Object.entries(frame).map(([name,rows])=>[name,{n:rows.length,belowHalf:rows.filter(x=>x<.5).length,
    min:rows.length?Math.min(...rows):null,max:rows.length?Math.max(...rows):null}]));
  console.log(JSON.stringify({rendered:false,probes:pts.length,boundary:boundary.length,sourceMaxAbsDelta:error,
    opticalControls:{clear:1,deepShadow:.2,skyFactorClear:.92,skyFactorShadow:.61+(.92-.61)*.2},
    admittedWetPositions:report},null,2));
} finally {rmSync(tmp,{recursive:true,force:true});}
