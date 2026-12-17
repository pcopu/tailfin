// Pinned original land-lighting expression vs. the exact existing C/Metal
// transport block with controlled upstream material inputs. No GPU render.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>readFileSync(new URL('../'+p,import.meta.url),'utf8');
const src=execFileSync('git',['show',pin+':src/world/terrain/terrain-shader.ts'],{encoding:'utf8'});
function cut(s,a,b){const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);}
const shim=cut(read('scripts/terrain-biome.cjs'),'const shim=`',' const xz=new').slice('const shim=`'.length);
const jsOracle=new Function('o',shim+`
 const sqrt=x=>x.op(0,Math.sqrt);
 const normalize=x=>x.div(float(Math.hypot(...x.v)));
 const [a,n,s,v,sky,hor,sun]=o.vectors.map(x=>new N(x));
 const [h,slope,snow,rough,wet,b,sh,micro]=o.scalars.map(float);
 const wp=vec3(0,0,0),uLightningFlash=float(0),params={uniforms:{uLightningPos:wp,uHorizonColor:hor}};
 const [nWorld,uSunDir,viewDir,uSkyColor,uSunColor]=[n,s,v,sky,sun];
 const [hC,slopeUp,snowMask,finalRough,wetness,detailNoiseB,cloudTransmittance,microShade]=[h,slope,snow,rough,wet,b,sh,micro];
 const albedo=a,inlandWaterMask=float(0);
`+cut(src,'    const rawNdotL','    const resolved')+'\nreturn litColor.v;');
const native=read('Sources/TailfinMetal/TerrainBiomeMetal.swift');
const body=cut(native,'        float3 view=(eye','    float3 thermalBasin');
const color=cut(native,'    float3 tbColor','    float3 biomeLand');
const cpp=`
#include <algorithm>
#include <cmath>
#include <iostream>
#include <iomanip>
using uint=unsigned;
using std::max;using std::min;using std::clamp;
struct float3 {float x,y,z;float3(float a=0):x(a),y(a),z(a){}float3(float a,float b,float c):x(a),y(b),z(c){}};
struct float4 {float3 xyz;float w;};
struct TerrainBiomeUniform {float4 sun,sky,horizon,flash,thermal;};
float3 operator+(float3 a,float3 b){return {a.x+b.x,a.y+b.y,a.z+b.z};}
float3 operator-(float3 a,float3 b){return {a.x-b.x,a.y-b.y,a.z-b.z};}
float3 operator*(float3 a,float3 b){return {a.x*b.x,a.y*b.y,a.z*b.z};}
float3 operator/(float3 a,float3 b){return {a.x/b.x,a.y/b.y,a.z/b.z};}
float3 pow(float3 a,float3 b){return {std::pow(a.x,b.x),std::pow(a.y,b.y),std::pow(a.z,b.z)};}
float3 sqrt(float3 a){return {std::sqrt(a.x),std::sqrt(a.y),std::sqrt(a.z)};}
float3 max(float3 a,float b){return {max(a.x,b),max(a.y,b),max(a.z,b)};}
float3 operator<=(float3 a,float b){return {float(a.x<=b),float(a.y<=b),float(a.z<=b)};}
float3 select(float3 a,float3 b,float3 f){return {f.x?b.x:a.x,f.y?b.y:a.y,f.z?b.z:a.z};}
float dot(float3 a,float3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float3 normalize(float3 a){return a/std::sqrt(dot(a,a));}
float mix(float a,float b,float t){return a+(b-a)*t;}
float3 mix(float3 a,float3 b,float t){return a+(b-a)*t;}
float smoothstep(float a,float b,float x){const float t=clamp((x-a)/(b-a),0.f,1.f);return t*t*(3.f-2.f*t);}
float pow(float a,float b){return std::pow(a,b);}
`+color+`
float3 lit(float3 albedo,float3 normal,float3 sun,float3 eye,TerrainBiomeUniform u,
 float h,float slope,float snow,float rough,float wet,float b,float shadow,float micro){
 const float inland=0.f; // Same dry-material input as inlandWaterMask in the pinned TSL oracle.
 const float3 p(0);const float dist=1;
`+body+`
int main(){
 float3 a,n,s,v,sky,hor,sun;
 float h,slope,snow,rough,wet,b,sh,micro;
 auto pull=[](float3& q){return bool(std::cin>>q.x>>q.y>>q.z);};
 while(pull(a)&&pull(n)&&pull(s)&&pull(v)&&pull(sky)&&pull(hor)&&pull(sun) &&
    std::cin>>h>>slope>>snow>>rough>>wet>>b>>sh>>micro){
   const TerrainBiomeUniform u={{sun,0},{sky,0},{hor,0},{float3(0),0},{float3(0),0}};
   auto c=lit(a,n,s,v,u,h,slope,snow,rough,wet,b,sh,micro);
   std::cout<<std::setprecision(10)<<c.x<<' '<<c.y<<' '<<c.z<<'\\n';
 }
}
`;
const sun=(e,a)=>{const x=Math.PI*e/180,y=Math.PI*a/180;return [Math.cos(x)*Math.sin(y),Math.sin(x),-Math.cos(x)*Math.cos(y)];};
const unit=v=>v.map(x=>x/Math.hypot(...v));
const cases=[];
for(const [e,a,skin,sunColor] of [[14,238,[.07,.13,.28],[1.08,.72,.36]],
    [24,254,[.05,.15,.31],[1.04,.84,.56]]]){
  for(const color of [[.031,.066,.027],[.074,.073,.064],[.55,.57,.60]]) {
    for(const slope of [.45,.65,.92,1])for(const azi of [0,.85,1.7,2.55,3.4,4.25,5.1,5.95]){
      const n=unit([Math.sin(azi)*Math.sqrt(1-slope*slope),slope,Math.cos(azi)*Math.sqrt(1-slope*slope)]);
      for(const t of [.2,.66,1])for(const [snow,wet,rough] of [[0,0,.96],[0,.22,.37],[.9,0,.93]]) {
          cases.push({vectors:[color,n,sun(e,a),unit([-.3,.68,-.44]),skin,[.22,.33,.54],sunColor],
            scalars:[snow?1220:780,slope,snow,rough,wet,.89,t,.95]});
      }
    }
  }
}
const dir=mkdtempSync(join(tmpdir(),'tailfin-paired-land-'));
try {
  const file=join(dir,'shader.cc'),compute=join(dir,'shader');writeFileSync(file,cpp);
  execFileSync('c++',['-std=c++17','-O2',file,'-o',compute],{stdio:'pipe'});
  const got=execFileSync(compute,{input:cases.map(o=>[...o.vectors.flat(),...o.scalars].join(' ')).join('\n'),encoding:'utf8'})
    .trim().split('\n').map(row=>row.split(' ').map(Number));
  assert.equal(got.length,cases.length);
  let delta=0;
  for(const [i,o] of cases.entries()) {
    const e=jsOracle(o);
    for(const [j,v] of e.entries()){assert(Number.isFinite(got[i][j])&&Number.isFinite(v));delta=Math.max(delta,Math.abs(v-got[i][j]));}
  }
  assert(delta<2e-6,'Source transport mismatch '+delta);
  const scene=read('Sources/TailfinMetal/main.swift');
  assert(scene.includes('if(p.surface.x>.5f && p.surface.w>.5f && s.coastal.z<.5f && groundHeight>=38.f && noPositiveWater>=.9999f) land=litLand;'));
  assert(scene.indexOf('land=litLand;')<scene.indexOf('TERRAIN_AERIAL(shadeCoastal'));
  console.log(JSON.stringify({rendered:false,pinnedLightingCases:cases.length,scalarChannels:3*cases.length,maxAbsLinearRGB:delta}));
} finally {rmSync(dir,{recursive:true,force:true});}
