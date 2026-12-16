// Compare the two literal compiled albedo branches to original TSL.
// Only material color changes; this does not run WebGPU or Metal.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const reference='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>readFileSync(new URL('../'+p,import.meta.url),'utf8');
const pin=execFileSync('git',['show',reference+':src/world/terrain/terrain-shader.ts'],{encoding:'utf8'});
const slice=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);};
const cjs=read('scripts/terrain-biome.cjs');
const shim=slice(cjs,' const unpack=x',' const xz=new');
const ts=slice(pin,'    const graniteCliffTint','    const rockStrataMod');
assert.equal([...ts.matchAll(/satAlbedo/g)].length,2);
const oracle=new Function('o',shim+
  'const satAlbedo=vec3(...o.tint);const [rockStrata,rawSnowMask,exposedCliffRibs,snowMask,glacierCrevasse,midGeoFade,wetness,microShade]=o.state.map(float);'+
  ts+'\nreturn albedo.v;');
const native=read('Sources/TailfinMetal/TerrainBiomeMetal.swift');
const scene=read('Sources/TailfinMetal/main.swift');
const source=slice(native,'        // Only the photographed','        float mod=');
assert.match(source,/#ifdef TAILFIN_RIDGE_PHOTO_LAND_MATERIAL\s+const float3 materialPaint=authoredLand;\s+#else\s+const float3 materialPaint=rgb;/);
assert.equal([...native.matchAll(/\bauthoredLand\b/g)].length,2);
assert.ok(native.indexOf('float snow0=')<native.indexOf('const float3 materialPaint='));
assert.ok(native.indexOf('float relief=')<native.indexOf('const float3 materialPaint='));
assert.match(scene,/#ifdef TAILFIN_RIDGE_PHOTO_LAND_MATERIAL\s+,landPhoto\s+#endif/);
assert.match(scene,/groundHeight>=38\.f && noPositiveWater>=\.9999f\) land=litLand/);
assert.match(scene,/fineTerrainProof != nil && photoRasterProof != nil/);
assert.match(scene,/texture\.mipmapLevelCount==12,texture\.pixelFormat == \.rgba8Unorm_srgb/);

const cpp=[
  '#include <iostream>','#include <iomanip>','#include <cmath>','#include <algorithm>',
  'using uint=unsigned; using std::pow; using std::max; using std::min;',
  'struct float3 {float x,y,z;float3(float a=0):x(a),y(a),z(a){}float3(float a,float b,float c):x(a),y(b),z(c){}};',
  'float3 operator+(float3 a,float3 b){return {a.x+b.x,a.y+b.y,a.z+b.z};}',
  'float3 operator-(float3 a,float3 b){return {a.x-b.x,a.y-b.y,a.z-b.z};}',
  'float3 operator*(float3 a,float b){return {a.x*b,a.y*b,a.z*b};}',
  'float3 operator/(float3 a,float b){return {a.x/b,a.y/b,a.z/b};}',
  'float3 pow(float3 a,float3 b){return {powf(a.x,b.x),powf(a.y,b.y),powf(a.z,b.z)};}',
  'float3 operator<=(float3 a,float b){return {float(a.x<=b),float(a.y<=b),float(a.z<=b)};}',
  'float3 select(float3 a,float3 b,float3 f){return {f.x?b.x:a.x,f.y?b.y:a.y,f.z?b.z:a.z};}',
  'float mix(float a,float b,float t){return a+(b-a)*t;}',
  'float3 mix(float3 a,float3 b,float t){return a+(b-a)*t;}',
  slice(native,'    float3 tbColor','    float3 biomeLand'),
  'float3 material(float3 rgb,float3 authoredLand,float strata,float snow0,float cliffs,float snow,float crevasse,float mid,float wet,float micro) {',
  source,'return albedo;}',
  'int main(){float3 a,b;float st,s0,c,s,cr,m,w,ms;std::cout<<std::setprecision(9);',
  'while(std::cin>>a.x>>a.y>>a.z>>b.x>>b.y>>b.z>>st>>s0>>c>>s>>cr>>m>>w>>ms){',
  'auto p=material(a,b,st,s0,c,s,cr,m,w,ms);std::cout<<p.x<<" "<<p.y<<" "<<p.z<<"\\n";}}'
].join('\n');
let n=0x4133ac05;
const uniform=()=>{n^=n<<13;n^=n>>>17;n^=n<<5;return (n>>>0)/(2**32-1);};
const rows=Array.from({length:8192},(_,i)=>{
 const a=Array.from({length:3},uniform),b=i%4===0?a:Array.from({length:3},uniform);
 const p=Array.from({length:8},uniform);
 if(i%32===0)p[1]=p[2]=p[3]=p[6]=0;
 if(i%32===1)p[1]=p[2]=p[3]=p[5]=1;
 p[7]=0.66+p[7]*0.5;
 return {a,b,p};
});
const tmp=mkdtempSync(join(tmpdir(),'tailfin-ridge-material-'));
try {
 const cc=join(tmp,'material.cpp'),app=join(tmp,'material');
 writeFileSync(cc,cpp);
 const input=rows.map(({a,b,p})=>[...a,...b,...p].join(' ')).join('\n')+'\n';
 const outputs=[false,true].map(usePhoto=>{
  execFileSync(process.env.CXX||'c++',['-std=c++17','-O2',...(usePhoto?['-DTAILFIN_RIDGE_PHOTO_LAND_MATERIAL=1']:[]),cc,'-o',app]);
  return execFileSync(app,[],{input,encoding:'utf8',maxBuffer:2*1024*1024}).trim().split('\n').map(x=>x.split(' ').map(Number));
 });
 let error=0,changed=0,inert=0;
 for(let i=0;i<rows.length;i++){
  const {a,b,p}=rows[i];
  for(let k=0;k<2;k++){
   const expected=oracle({tint:k?b:a,state:p}),actual=outputs[k][i];
   actual.forEach((v,j)=>{assert(Number.isFinite(v));error=Math.max(error,Math.abs(v-expected[j]));});
  }
  const noChange=outputs[0][i].every((x,j)=>x===outputs[1][i][j]);
  if(i%4===0){assert(noChange);inert++;} else if(!noChange){changed++;}
 }
 assert(error<5e-7&&inert===2048&&changed===6144);
 console.log(JSON.stringify({rendered:false,controls:rows.length,
  channelComparisons:rows.length*3*2,maxLinearError:error,unchangedMatchingPhotos:inert,changedDifferingPhotos:changed}));
} finally {rmSync(tmp,{recursive:true,force:true});}
