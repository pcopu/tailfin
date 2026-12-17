/* Pinned three-ring land composition, not a GPU render. */
import assert from 'node:assert/strict';
import {biomeShader} from './terrain-biome-source.mjs';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,readFileSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes as strip} from 'node:module';
const PIN='522c6550e0181cd64bef41434d4a724f6037a105', BEFORE='975f0fa722c90fb21d33e73d5b16f88d716ac107';
const swift='native/Sources/TailfinMetal/';
const read=p=>execFileSync('git',['show',PIN+':'+p],{encoding:'utf8'});
function cut(s,a,b){const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);}
const image=read('src/world/terrain/terrain-imagery.ts');
const shim=`
class V {
 constructor(v){this.v=v}
 op(y,f){const a=this.v,b=y instanceof V?y.v:y;return new V(Array.isArray(a)?a.map((x,i)=>f(x,Array.isArray(b)?b[i]:b)):Array.isArray(b)?b.map(x=>f(a,x)):f(a,b))}
 add(y){return this.op(y,(a,b)=>a+b)} sub(y){return this.op(y,(a,b)=>a-b)}
 mul(y){return this.op(y,(a,b)=>a*b)} div(y){return this.op(y,(a,b)=>a/b)}
 oneMinus(){return this.op(0,a=>1-a)} toVar(){return new V(this.v)}
}
const float=x=>new V(x),vec3=(...x)=>new V(x),max=(a,b)=>a.op(b,Math.max),min=(a,b)=>a.op(b,Math.min);
const mix=(a,b,w)=>a.add(b.sub(a).mul(w)),clamp=(x,lo,hi)=>min(max(x,lo),hi);
const smoothstep=(a,b,x)=>{const t=Math.max(0,Math.min(1,(x.v-a.v)/(b.v-a.v)));return float(t*t*(3-2*t))};
return (a,b,c,weight,dist)=>{
const tap=([rgb,detail,grad])=>({center:new V(rgb),detail:float(detail),gradX:float(grad[0]),gradZ:float(grad[1])});
const bRing=tap(a),mRing=tap(b),dRing=tap(c),camDist=float(dist);
const [inBaseColor,wMid,wDetail]=weight.map(float);
`;
const ref=new Function(shim
 +cut(image,'  const detailSharpFade =','  // Outer skirt')
 + '  const bCenter=farSharp;'
 +cut(image,'  const farMidColor =','  const saturation =')
 +'return [...sharpBlended.v,satGradX.v,satGradZ.v];};')();
const native=readFileSync(swift+'PolarLandMaterialMetal.swift','utf8');
const scalar=cut(native,'    struct PolarLandInput','    float polarLandHeight');
const cpp=`
#include <algorithm>
#include <iomanip>
#include <iostream>
using std::max;
struct float2 {float x,y;};
struct float3 {float x,y,z;};
float2 operator*(float2 a,float b){return {a.x*b,a.y*b};}
float3 operator*(float3 a,float b){return {a.x*b,a.y*b,a.z*b};}
float mix(float a,float b,float w){return a+(b-a)*w;}
float2 mix(float2 a,float2 b,float w){return {mix(a.x,b.x,w),mix(a.y,b.y,w)};}
float3 mix(float3 a,float3 b,float w){return {mix(a.x,b.x,w),mix(a.y,b.y,w),mix(a.z,b.z,w)};}
float clamp(float x,float a,float b){return std::clamp(x,a,b);}
float2 clamp(float2 x,float a,float b){return {clamp(x.x,a,b),clamp(x.y,a,b)};}
float smoothstep(float a,float b,float x){const float t=clamp((x-a)/(b-a),0.f,1.f);return t*t*(3.f-2.f*t);}
struct TerrainImageTaps {float3 center;float detail;float2 grad;};
`+scalar+`
std::istream& operator>>(std::istream& in,TerrainImageTaps& t){return in>>t.center.x>>t.center.y>>t.center.z>>t.detail>>t.grad.x>>t.grad.y;}
int main(){
 TerrainImageTaps a,b,c;float3 w;float d;std::cout<<std::setprecision(10);
 while(std::cin>>a>>b>>c>>w.x>>w.y>>w.z>>d){
  const auto q=polarLandInput(a,b,c,w,d);
  std::cout<<q.photo.x<<' '<<q.photo.y<<' '<<q.photo.z<<' '<<q.gradient.x<<' '<<q.gradient.y<<'\\n';
 }
}
`;
const source=read('src/world/geo-math.ts'), atlas=read('src/world/streaming/atlas-compositor.ts');
const paint=new Function('TILE_PX',strip(
 cut(source,'export function clampCPU','export interface ArchipelagoMasks')
 +cut(source,'export function evaluatePolarElevation','export function classifyRegionFromGeo')
 +cut(atlas,'function paintPolarFallbackAtlas','// Fade only the boundaries')
).replaceAll('export ','')+';return paintPolarFallbackAtlas;')(256);
const N=256,L=[.2126,.7152,.0722],clamp=(x,a,b)=>Math.max(a,Math.min(b,x));
const projections=[
 {minX:-110000,maxX:110000,minZ:-110000,maxZ:110000},
 {minX:-32000,maxX:32000,minZ:-41000,maxZ:23000},
 {minX:-16320,maxX:16320,minZ:-16320,maxZ:16320}
];
const photos=projections.map(rect=>{
 const data=new Uint8ClampedArray(N*N*4);
 paint({drawImage(){}},N,rect,-88,{canvas:{},ctx:{putImageData(){}},img:{data}});
 return data;
});
const srgb=x=>{const q=x/255;return q<.04045?q/12.92:((q+.055)/1.055)**2.4};
const ys=(data,x,z)=>[0,1,2].map(k=>srgb(data[4*(clamp(x,0,255)+N*clamp(z,0,255))+k]));
const luma=v=>v.reduce((a,x,i)=>a+x*L[i],0);
const smooth=(a,b,t)=>{const q=clamp((t-a)/(b-a),0,1);return q*q*(3-2*q);};
const rows=[];
for(let i=0;i<420;i++){
 const x=i%3===0?(i%29-14)*3500:(i%42-21)*720;
 const z=i%3===0?(i%31-15)*1800:(i%49-24)*720;
 const taps=projections.map(({minX,maxX,minZ,maxZ},k)=>{
   const q=Math.floor((x-minX)/(maxX-minX)*N),p=Math.floor((z-minZ)/(maxZ-minZ)*N),t=photos[k],o=2+(i%5);
   const C=ys(t,q,p),[E,W,S,north]=[[o,0],[-o,0],[0,o],[0,-o]].map(([a,b])=>luma(ys(t,q+a,p+b)));
   return [C,clamp(.61*(luma(C)-(E+W+S+north)*.25)/(luma(C)+.028),-.16,.24),[E-W,S-north]];
 });
 const w=projections.map(({minX,maxX,minZ,maxZ},k)=>{
   const a=Math.abs((x-minX)/(maxX-minX)-.5)*2,b=Math.abs((z-minZ)/(maxZ-minZ)-.5)*2,r=k===0?.65:.5;
   return 1-smooth(k===0?.76:.72,k===0?.96:.98,Math.max(a,b)*(1-r)+Math.hypot(a,b)*r);
 });
 if(w[0]!==1)continue; // No unsupported stock outer regional mip invented.
 for(const d of [12_000,24_000,40_000,62_000,82_000,115_000,132_000])
   rows.push([...taps,w,d]);
}
for(const wm of [0,.2,.5,1])for(const wn of [0,.2,.5,1]){
 const a=[[.1,.2,.3],-.16,[-2,2]],b=[[.15,.17,.3],.24,[2.1,-2.1]],c=[[.25,.4,.7],.2,[-2.4,.75]];
 rows.push([a,b,c,[1,wm,wn],22_000]);
}
const tmp=mkdtempSync(join(tmpdir(),'tailfin-polar-land-material-'));
try{
 const file=join(tmp,'model.cc'),exe=join(tmp,'check');writeFileSync(file,cpp);
 execFileSync('c++',['-std=c++17','-O2',file,'-o',exe],{stdio:'inherit'});
 const out=execFileSync(exe,[],{encoding:'utf8',input:rows.map(r=>r.flat(Infinity).join(' ')).join('\n')}).trim().split('\n');
 let delta=0;
 assert.equal(out.length,rows.length);
 for(const [i,row] of rows.entries()){
   const got=out[i].split(' ').map(Number),expected=ref(...row);
   for(let j=0;j<5;j++){const err=Math.abs(got[j]-expected[j]);assert(err<1e-6);delta=Math.max(delta,err);}
 }
 const cli='native/.build/debug/TailfinMetal',flag='--check-polar-atmosphere-option',
    a=['--polar-surface','antarctic','--renderer','experimental-hdr','--polar-coverage','original-browser',
       '--polar-macro-normals','original-browser','--polar-terrain-sun','original-browser'],
    opt=['--polar-land-material','original-browser'];
 const selected=JSON.parse(execFileSync(cli,[flag,...a,...opt]));assert.equal(selected.landMaterial,true);
 assert.equal(selected.rendered,false);assert.equal(selected.provider,false);
 assert.equal(JSON.parse(execFileSync(cli,[flag,...a])).landMaterial,false);
 for(const bad of [a.map(x=>x==='antarctic'?'arctic':x),a.slice(0,-2),a.slice(0,4),[...a,...opt],
   [...a,'--polar-arctic-water','original-browser'],[...a,'--terrain-biome','experimental']]){
   const failed=spawnSync(cli,[flag,...bad,...opt]);assert.equal(failed.status,1);assert.equal(failed.stdout.length,0);
 }
 const host=readFileSync(swift+'main.swift','utf8'), old=execFileSync('git',['show',BEFORE+':'+swift+'main.swift'],{encoding:'utf8'});
 const wet=x=>cut(x,'#ifdef TAILFIN_POLAR_WATER\n        const float2 plane=','#elif defined(TAILFIN_LOCAL_OCEAN)').replace(/        #ifdef TAILFIN_POLAR_WATER_CLOUDS\n[^]*?        #else\n([^]*?)        #endif\n/,'$1');
 assert.equal(wet(host),wet(old));
 assert.match(host,/if polarLandMaterial,let palette \{[^]*proceduralPole == \.antarctic[^]*surface\.heights === samples,blend==nil[^]*\.rgba16Float[^]*OceanReef\.sunScale[^]*PolarLandMaterialMetal\.slot/);
 assert.match(host,/const float3 originalLand=biomeLand\([^]*polarLandSky,tierGeometryNormal\);[^]*land=mix\(land,originalLand,baseWeight\);/);
 assert.equal(biomeShader(readFileSync(swift+'TerrainBiomeMetal.swift','utf8')),biomeShader(execFileSync('git',['show',BEFORE+':'+swift+'TerrainBiomeMetal.swift'],{encoding:'utf8'})));
 // The production biome code is deliberately reused verbatim, not a second unverified port.
 const original=read('src/world/terrain/terrain-shader.ts');
 for(const stage of ['glacierIceTint','skyHemisphere','surfaceSpec','snowSparkle','lightning'])assert(original.includes(stage));
 console.log(JSON.stringify({rendered:false,provider:false,scenery:'analytic-antarctic',
    sourceColorRows:rows.length,sourceColorAndGradientValues:rows.length*5,
    maxInputDifference:delta,unchangedWetMaterial:true,invalidModesRejected:6}));
}finally{rmSync(tmp,{recursive:true,force:true});}
