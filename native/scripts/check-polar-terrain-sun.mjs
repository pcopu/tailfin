/* Original eight mapped probes on admitted 256² and 1024² polar R16 planes. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {mkdtempSync,readFileSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes as strip} from 'node:module';
function cut(s,a,b){const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);}
const N=256, S=64_000, PIN='522c6550e0181cd64bef41434d4a724f6037a105',
 cli='native/.build/debug/TailfinMetal', swift='native/Sources/TailfinMetal/';
const code=execFileSync('git',['show',PIN+':src/world/terrain/terrain-dem-sampler.ts'],{encoding:'utf8'});
assert.match(execFileSync('git',['show',PIN+':src/world/world-constants.ts'],{encoding:'utf8'}),/export const MID_DEM_SIZE = 1024;/);
const shim=`
class V {
 constructor(v){this.v=Array.isArray(v)?v.map(round):round(v)}
 op(y,f){const a=this.v,b=y instanceof V?y.v:round(y);return new V(Array.isArray(a)?a.map((x,i)=>f(x,Array.isArray(b)?b[i]:b)):Array.isArray(b)?b.map(x=>f(a,x)):f(a,b))}
 add(y){return this.op(y,(a,b)=>a+b)} sub(y){return this.op(y,(a,b)=>a-b)}
 mul(y){return this.op(y,(a,b)=>a*b)} div(y){return this.op(y,(a,b)=>a/b)}
 oneMinus(){return this.op(0,a=>1-a)} toVar(){return new V(this.v)} assign(b){this.v=b.v}
 get x(){return float(this.v[0])} get y(){return float(this.v[1])} get r(){return this.x}
 get z(){return float(this.v[2])} get w(){return float(this.v[3])}
 get xy(){return new V(this.v.slice(0,2))} get xz(){return new V([this.v[0],this.v[2]])}
}
const float=x=>new V(x),vec2=(...x)=>new V(x),Fn=f=>f;
const abs=x=>x.op(0,Math.abs),max=(a,b)=>a.op(b,Math.max),length=a=>float(Math.hypot(...a.v));
const mix=(a,b,w)=>a.add(b.sub(a).mul(w));
const smoothstep=(a,b,x)=>{const t=Math.max(0,Math.min(1,x.sub(a).div(b.sub(a)).v));return float(t).mul(t).mul(float(3).sub(float(t).mul(2)))};
const MID_DEM_SIZE=N,uMidBounds=new V([-32000,-41000,1/64000,1]),midDemTex=0;
const texture=(_tex,uv)=>({level:()=>new V([interp(...uv.v)])});
`;
const original=new Function('interp','N','round',shim+strip(
 cut(code,'function demUv','export function createTerrainDemSamplers')
 +cut(code,'  const computeMidWeightTSL','  const computeDetailWeightTSL')
 +cut(code,'  const sampleTerrainSunTSL','  return { computeMidWeightTSL,'),
)+`
return (x,z,sun) => {
 const uv=vec2(x,z), weight=computeMidWeightTSL([uv]);
 return [sampleTerrainSunTSL([uv,new V(sun),weight]).v,weight.v];
};
`);
const source=readFileSync(swift+'PolarMacroNormalMetal.swift','utf8');
const shader=cut(source,'    float polarPackedTerrainSun','    """')
 .replaceAll('mid.xy','float2(mid.x,mid.y)').replaceAll('sun.xz','float2(sun.x,sun.z)');
const cpp=`
#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <vector>
using std::max;
using std::min;
using uint=unsigned;
struct float2 {float x,y;constexpr float2(float a,float b):x(a),y(b){} };
struct float3 {float x,y,z;};
struct float4 {float x,y,z,w;};
float2 operator-(float2 a,float2 b){return {a.x-b.x,a.y-b.y};}
float2 operator+(float2 a,float2 b){return {a.x+b.x,a.y+b.y};}
float2 operator+(float2 a,float b){return {a.x+b,a.y+b};}
float2 operator*(float2 a,float b){return {a.x*b,a.y*b};}
float2 operator/(float2 a,float b){return {a.x/b,a.y/b};}
float mix(float a,float b,float w){return a+(b-a)*w;}
float smoothstep(float a,float b,float x){const float t=std::clamp((x-a)/(b-a),0.f,1.f);return t*t*(3.f-2.f*t);}
struct coord{enum e{normalized};}; struct address{enum e{clamp_to_edge};}; struct filter{enum e{linear};};
struct sampler{constexpr sampler(coord::e,address::e,filter::e){}};
int level(int v){return v;}
template<class T> struct texture2d{
 const T *p; int side;
 int get_width()const{return side;}
 struct red {T r;};
 red sample(sampler,float2 uv,int)const{
   const int n=get_width();const float x=std::clamp(uv.x*n-.5f,0.f,float(n-1)),y=std::clamp(uv.y*n-.5f,0.f,float(n-1));
   const int a=int(x),b=int(y),c=min(a+1,n-1),d=min(b+1,n-1);
   return {mix(mix(p[b*n+a],p[b*n+c],x-a),mix(p[d*n+a],p[d*n+c],x-a),y-b)};
 }
};
`+shader+`
int main(){
 int n;if(!(std::cin>>n)||(n!=256&&n!=1024))return 2;
 std::vector<float> h(n*n);
 for(float& v:h) if(!(std::cin>>v)) return 2;
 const texture2d<float> grid={h.data(),n}; const float4 mid={-32000.f,-41000.f,1.f/64000.f,float(n)};
 float x,z,sx,sy,sz,w;
 std::cout<<std::setprecision(10);
 while(std::cin>>x>>z>>sx>>sy>>sz>>w)
    std::cout<<polarPackedTerrainSun(float2(x,z),{sx,sy,sz},mid,w,grid)<<'\\n';
}
`;
const plane=mode=>{
 const packed=execFileSync(cli,['--check-polar-normal-bands',mode],{maxBuffer:4*1024*1024});
 assert.equal(packed.length,N*N*8*3);
 const d=new DataView(packed.buffer,packed.byteOffset+N*N*8,N*N*8);
 return {height:Array.from({length:N*N},(_,i)=>d.getFloat16(8*i,true)),
         coverage:Array.from({length:N*N},(_,i)=>d.getFloat16(8*i+6,true))};
};
const highPlane=mode=>{
 const packed=execFileSync(cli,['--check-polar-packed-mid',mode],{maxBuffer:10*1024*1024,timeout:120000});
 assert.equal(packed.length,1024*1024*8);
 const d=new DataView(packed.buffer,packed.byteOffset,packed.byteLength);
 return Float32Array.from({length:1024*1024},(_,i)=>d.getFloat16(8*i,true));
};
function interpolation(h,n,round=x=>x){
 const clamp=q=>Math.max(0,Math.min(n-1,round(q)));
 const lerp=(a,b,t)=>round(a+round(round(b-a)*t));
 return (u,v)=>{
  const x=clamp(u*n-.5),z=clamp(v*n-.5),a=Math.floor(x),b=Math.floor(z),
    c=Math.min(a+1,n-1),d=Math.min(b+1,n-1);
  return lerp(lerp(h[a+b*n],h[c+b*n],round(x-a)),lerp(h[a+d*n],h[c+d*n],round(x-a)),round(z-b));
 };
}
const opt=['--polar-terrain-sun','original-browser'],norm=['--polar-macro-normals','original-browser'],
  wide=['--polar-coverage','original-browser'],hdr=['--renderer','experimental-hdr'],
  check='--check-polar-atmosphere-option';
const tmp=mkdtempSync(join(tmpdir(),'tailfin-polar-terrain-sun-'));
try{
 const c=join(tmp,'polar.cc'),exe=join(tmp,'check');writeFileSync(c,cpp);
 execFileSync('c++',['-std=c++17','-O2',c,'-o',exe],{stdio:'inherit'});
 let worst=0,count=0,highCount=0,worstHigh=0,worstHighVsDouble=0;
 const results=[];
 for(const mode of ['arctic','antarctic']){
  const launch=['--polar-surface',mode];
  const receipt=JSON.parse(execFileSync(cli,[check,...launch,...wide,...hdr,...norm,...opt]));
  assert.equal(receipt.terrainSun,true);assert.equal(receipt.normals,true);assert.equal(receipt.rendered,false);
  assert.equal(JSON.parse(execFileSync(cli,[check,...launch,...wide,...hdr,...norm])).terrainSun,false);
  assert.equal(JSON.parse(execFileSync(cli,[check,...launch])).terrainSun,false);
  for(const opts of [[...hdr,...norm,...opt], [...wide,...norm,...opt], [...wide,...hdr,...opt],
    [...wide,...hdr,...norm,...opt,...opt],[...wide,...hdr,...norm,...opt,'--terrain-horizon-shadows','experimental']]){
    const invalid=spawnSync(cli,[check,...launch,...opts]);assert.equal(invalid.status,1);assert.equal(invalid.stdout.length,0);
  }
  const {height,coverage}=plane(mode),interp=interpolation(height,N),ref=original(interp,N,x=>x),rows=[];
  function sample(x,z,a,az,scope){
    const e=a*Math.PI/180,t=az*Math.PI/180;
    const sun=[Math.fround(Math.cos(e)*Math.sin(t)),Math.fround(Math.sin(e)),Math.fround(-Math.cos(e)*Math.cos(t))];
    const f=[Math.fround(x),Math.fround(z)], [expected,w]=ref(...f,sun);
    rows.push({a,scope,expected,args:[...f,...sun,w]});
  }
  for(let z=.23;z<N-1;z+=4.025)for(let x=.62;x<N-1;x+=4.045){
    const u=x/(N-1),v=z/(N-1), h=interp((x+.5)/N,(z+.5)/N);
    if(h<0||coverage[Math.round(z)*N+Math.round(x)]<.8)continue;
    const w=ref(u*S-32000,v*S-41000,[0,1,0])[1];if(w===0)continue;
    for(const a of [1,3,24])for(const az of [37,96,175,250,319])
      sample(u*S-32000,v*S-41000,a,az,'dry');
  }
  for(const u of [-.1,0,.015,.08,.15,.5,.85,.92,.985,1,1.1])
    for(const v of [-.01,0,.08,.2,.5,.88,1,1.01])for(const a of [1,3,24])
      sample(u*S-32000,v*S-41000,a,270,'edge');
  const run=(h,n)=>execFileSync(exe,[],{encoding:'utf8',maxBuffer:4*1024*1024,
    input:n+'\n'+h.join(' ')+'\n'+rows.map(r=>r.args.join(' ')).join('\n')}).trim().split('\n').map(Number);
  const lines=run(height,N),fine=highPlane(mode),high=run(fine,1024);
  const highRef=original(interpolation(fine,1024,Math.fround),1024,Math.fround);
  const highRefDouble=original(interpolation(fine,1024),1024,x=>x);
  assert.equal(lines.length,rows.length);assert.equal(high.length,rows.length);
  let maxScaleDelta=0,oneDegreeChanged=0;
  const low={landRows:0,directLossOver10Percent:0,directLossOver50Percent:0,minTransmission:1};
  for(const [i,r] of rows.entries()){
   const value=lines[i],err=Math.abs(value-r.expected);
   assert(err<.00003,JSON.stringify({mode,r,value,err}));worst=Math.max(worst,err);count++;
   const [x,z,...dir]=r.args;
   // GPU shader arithmetic uses float32; the double diagnostic is not a
   // pass tolerance. Report both, without relaxing the old low-grid gate.
   const [expectedHigh,weight]=highRef(x,z,dir.slice(0,3));
   const [expectedDouble,weightDouble]=highRefDouble(x,z,dir.slice(0,3));
   assert.equal(weightDouble,dir[3]);assert(Math.abs(weight-dir[3])<1e-6);
   const highError=Math.abs(high[i]-expectedHigh);
   assert(highError<2e-6,JSON.stringify({mode,r,high:high[i],expectedHigh,expectedDouble,highError}));
   worstHigh=Math.max(worstHigh,highError);worstHighVsDouble=Math.max(worstHighVsDouble,Math.abs(high[i]-expectedDouble));highCount++;
   maxScaleDelta=Math.max(maxScaleDelta,Math.abs(value-high[i]));
   if(r.a===1&&r.scope==='dry'&&Math.abs(value-high[i])>.01)oneDegreeChanged++;
   if(r.args.at(-1)===0||r.a===24){assert.equal(value,1);assert.equal(high[i],1);}
   if(r.a===1&&r.scope==='dry'){
     low.landRows++;low.directLossOver10Percent+=Number(value<.9);
     low.directLossOver50Percent+=Number(value<.5);low.minTransmission=Math.min(low.minTransmission,value);
   }
  }
  assert(low.directLossOver10Percent>1000);
  if(mode==='antarctic')assert(low.directLossOver50Percent>500);
  assert(oneDegreeChanged>0&&maxScaleDelta>.01);
  results.push({mode,...low,oneDegreeChanged,maxScaleDelta});
 }
 const host=readFileSync(swift+'main.swift','utf8');
 const water=cut(host,'#ifdef TAILFIN_POLAR_WATER\n        const float2 plane=','#elif defined(TAILFIN_LOCAL_OCEAN)');
 assert.equal(createHash('sha256').update(water).digest('hex'),'fd7e3c91e5835f4765ca24021bea3381892c8711a6099c2050b54c219bacb2a4');
 assert.match(host,/polarTerrainSun \|\| \(polarNormals && !terrainHorizonShadows/);
 assert.match(host,/polarLandSun=polarPackedTerrainSun\(s\.world\.xz,p\.sun\.xyz,rings\.mid,[\s\S]*ringWeight\(s\.world\.xz,rings\.mid\),polarNormalMid\);/);
 console.log(JSON.stringify({rendered:false,provider:false,originalSourceSamples:count,maxDifference:worst,highSourceSamples:highCount,maxHighDifference:worstHigh,maxHighVsUnroundedReference:worstHighVsDouble,oneDegree:results}));
}finally{rmSync(tmp,{recursive:true,force:true});}
