// Differential HDR bloom fixture: production Swift sizes/taps + MSL kernels
// under a texture shim, versus a separate Three r187 source-law implementation.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
const repo=fileURLToPath(new URL('../..',import.meta.url));
const read=p=>readFileSync(join(repo,p),'utf8');
const app=read('src/app/create-flight.ts');
const [strength,radius,threshold]=app.match(/bloom\(cloudTex,\s*([\d.]+),\s*([\d.]+),\s*([\d.]+)\)/).slice(1).map(Number);
assert.match(app,/renderOutput\(\s*vec4\(cloudTex\.rgb\.add\(bloomPass\.rgb\), 1\)/);
const shader=read('native/Sources/TailfinMetal/FlightBloomMetal.swift');
const blocks=[...shader.matchAll(/"""\n([^]*?)\n"""/g)].map(m=>m[1]);
const kernels=blocks[1].replace(/#include <metal_stdlib>|using namespace metal;/g,'')
  .replace('\\(arithmetic)',blocks[0])
  .replace(/\[\[[^\]]+\]\]/g,'').replace(/\bconstant\b/g,'const').replace(/\bkernel\b/g,'');
assert.match(kernels,/inline float3 tailfinBloomBright/);
assert.match(kernels,/void tailfinBloomCombine/);

const shim=`
#include <iostream>
#include <iomanip>
#include <vector>
#include <cmath>
#include <algorithm>
using uint=unsigned;
struct uint2 {uint x,y; uint2(uint a,uint b):x(a),y(b){}};
bool any(bool b){return b;}
bool operator>=(uint2 a,uint2 b){return a.x>=b.x || a.y>=b.y;}
struct float2 {
  float x,y;
  float2(float a):x(a),y(a){}
  float2(float a,float b):x(a),y(b){}
  float2(uint2 a):x(a.x),y(a.y){}
};
struct float3 {float x,y,z; float3(float a=0,float b=0,float c=0):x(a),y(b),z(c){}};
struct float4 {float x,y,z,w; float4(float a,float b,float c,float d):x(a),y(b),z(c),w(d){} float4(float3 a,float b):x(a.x),y(a.y),z(a.z),w(b){}};
#define V2(OP) float2 operator OP (float2 a,float2 b){return {a.x OP b.x,a.y OP b.y};}
V2(+) V2(-) V2(*) V2(/)
float3 operator+(float3 a,float3 b){return {a.x+b.x,a.y+b.y,a.z+b.z};}
float3 operator*(float3 a,float w){return {a.x*w,a.y*w,a.z*w};}
void operator+=(float3 &a,float3 b){a=a+b;}
float dot(float3 a,float3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float smoothstep(float a,float b,float v){const auto t=std::clamp((v-a)/(b-a),0.0f,1.0f);return t*t*(3-2*t);}
struct Grid {
  int w,h;
  std::vector<float3> pixels;
  Grid(int x,int y):w(x),h(y),pixels(x*y){}
};
enum class access {sample,write};
enum class coord {normalized};
enum class address {clamp_to_edge};
enum class filter {linear};
struct sampler{constexpr sampler(coord,address,filter){}};
struct level{explicit level(float){}};
struct Sample{float3 rgb;};
float3 half(float3 a){return {float(_Float16(a.x)),float(_Float16(a.y)),float(_Float16(a.z))};}
template<class T,access A> struct texture2d {
  Grid *g;
  uint get_width() const {return g->w;}
  uint get_height() const {return g->h;}
  Sample sample(sampler,float2 p,level) const {
    const float x=p.x*g->w-.5f,y=p.y*g->h-.5f;
    const int i=int(std::floor(x)),j=int(std::floor(y));
    const float u=x-i,v=y-j;
    const auto pixel=[&](int a,int b){return g->pixels[std::clamp(b,0,g->h-1)*g->w+std::clamp(a,0,g->w-1)];};
    return {(pixel(i,j)*(1-u)+pixel(i+1,j)*u)*(1-v)+(pixel(i,j+1)*(1-u)+pixel(i+1,j+1)*u)*v};
  }
  void write(float4 v,uint2 p){g->pixels[p.y*g->w+p.x]=half({v.x,v.y,v.z});}
};
template<class F> void draw(Grid &out,F pass){
  for(uint y=0;y<uint(out.h);++y) for(uint x=0;x<uint(out.w);++x)pass(uint2(x,y));
}
`;
const path=mkdtempSync(join(tmpdir(),'tailfin-source-bloom-'));
const f=(...p)=>join(path,...p);
try {
  writeFileSync(f('main.swift'),`
import Foundation
let dimensions=[SIMD2(128,96),SIMD2(129,97),SIMD2(32,33),SIMD2(2000,1300)]
let packs=dimensions.map {size->[String:Any] in
  let p=FlightBloomPlan(width:size.x,height:size.y)!
  var pass=LiveHDRPolicy.PassCursor(cloudy:true,lightning:true,windshield:true,bloom:true)
  for stage:LiveHDRPolicy.Stage in [.scene,.bake,.depth,.raw,.resolve,.composite,.lightning,.windshield] {precondition(pass.append(stage))}
  precondition(!pass.append(.display) && pass.append(.bloom) && pass.append(.display) && pass.complete)
  precondition(!LiveHDRPolicy.stages(cloudy:true).contains(.bloom))
  return ["levels":p.levels.map {["size":[$0.size.x,$0.size.y],"taps":$0.taps] as [String:Any]},
          "bytes":p.allocationBytes]
}
precondition(FlightBloomPlan(width:32,height:31)==nil && FlightBloomPlan(width:8192,height:8192)==nil)
let report:[String:Any]=["plans":packs,"weights":FlightBloomPlan.blend,"gain":FlightBloomPlan.strength,
                           "threshold":FlightBloomPlan.threshold,"width":FlightBloomPlan.width]
FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject:report))
`);
  const core='native/Sources/TailfinCore/';
  execFileSync('swiftc',[join(repo,core+'FlightBloomPlan.swift'),join(repo,core+'LiveHDRPolicy.swift'),f('main.swift'),'-o',f('swift')]);
  const data=JSON.parse(execFileSync(f('swift')));
  assert.equal(data.gain,strength);
  assert.equal(data.threshold,threshold);
  assert.equal(data.width,.01);
  const weights=[1,.8,.6,.4,.2].map(v=>(1-radius)*v+radius*(1.2-v));
  assert(data.weights.every((v,i)=>Math.abs(v-weights[i])<1e-7));
  let checked=0;
  for(const [which,[w,h]] of [[128,96],[129,97],[32,33],[2000,1300]].entries()){
    const plan=data.plans[which],mips=[];
    let x=Math.floor(w*.5),y=Math.floor(h*.5);
    for(const [i,kernel] of [6,10,14,18,22].entries()){
      const ref=sourceTaps(kernel);
      const live=plan.levels[i];
      assert.deepEqual(live.size,[x,y]);
      assert.equal(live.taps.length,ref.length);
      live.taps.forEach((val,k)=>{assert(Math.abs(val-ref[k])<2e-6);checked++;});
      mips.push(x*y);x=Math.floor(x/2);y=Math.floor(y/2);
    }
    assert.equal(plan.bytes,8*(mips[0]+2*mips.reduce((a,b)=>a+b)));
  }
  const cpp=`
int main(){
  int w,h;
  std::cout << std::setprecision(9);
  while(std::cin>>w>>h){
    Grid source(w,h),bright(w/2,h/2);
    for(auto &p:source.pixels)std::cin>>p.x>>p.y>>p.z;
    const float2 threshold(${data.threshold}f,${data.width}f);
    draw(bright,[&](auto i){tailfinBloomExtract({&source},{&bright},threshold,i);});
    std::vector<Grid> horizontal,vertical;
    int x=w/2,y=h/2;
    for(int i=0;i<5;i++){horizontal.emplace_back(x,y);vertical.emplace_back(x,y);x/=2;y/=2;}
    auto *input=&bright;
    ${data.plans[0].levels.map((p,i)=>`{
      const float taps[]={${p.taps.map(x=>Number(x).toPrecision(10)+'f').join(',')}};
      auto &h=horizontal[${i}], &v=vertical[${i}];
      draw(h,[&](auto j){tailfinBloomBlur({input},{&h},0,taps,j);});
      draw(v,[&](auto j){tailfinBloomBlur({&h},{&v},1,taps,j);});
      input=&v;
    }`).join('\n')}
    auto &merged=horizontal[0];
    const float4 weights(${data.weights.slice(0,4).map(v=>v+'f').join(',')});
    const float2 final(${data.weights[4]}f,${data.gain}f);
    draw(merged,[&](auto j){tailfinBloomCombine({&vertical[0]},{&vertical[1]},{&vertical[2]},{&vertical[3]},{&vertical[4]},{&merged},weights,final,j);});
    for(const auto &p:merged.pixels)std::cout<<p.x<<' '<<p.y<<' '<<p.z<<' ';
    std::cout<<'\\n';
  }
}
`;
  writeFileSync(f('fixture.cpp'),shim+kernels+cpp);
  execFileSync(process.env.CXX||'c++',['-std=c++17','-O2','-ffp-contract=off',f('fixture.cpp'),'-o',f('fixture')]);
  const cases=[[128,96,'below-threshold'],[129,97,'warm-glint-and-white-edge'],[32,33,'shoulder']];
  const original=cases.map(([w,h,name])=>fixture(w,h,name));
  const measured=execFileSync(f('fixture'),{encoding:'utf8',input:original.map(g=>g.w+' '+g.h+' '+g.pixels.join(' ')).join('\n'),
    maxBuffer:3_000_000}).trim().split('\n').map(s=>s.trim().split(' ').map(Number));
  assert.equal(measured.length,cases.length);
  let maximum=0,components=0;
  for(const [i,[w,h,name]] of cases.entries()){
    const ref=reference(original[i],weights);
    assert.equal(ref.pixels.length,measured[i].length);
    let peak=0,maxDelta=0;
    measured[i].forEach((v,j)=>{peak=Math.max(peak,v);maxDelta=Math.max(maxDelta,Math.abs(v-ref.pixels[j]));});
    if(i===0)assert.equal(peak,0);
    else assert(peak>0.018);
    maximum=Math.max(maximum,maxDelta);
    components+=measured[i].length;
    console.log(name+': '+w+'×'+h+', peak '+peak.toFixed(6)+', max delta '+maxDelta.toFixed(7));
  }
  assert(maximum<=0.001);
  console.log(checked+' original paired Gaussian values; '+components+' production-kernel output components with half-float stores. No Metal/GPU render.');
} finally {
  rmSync(path,{recursive:true,force:true});
}

function grid(w,h,fn){
  const pixels=new Float16Array(w*h*3);
  for(let y=0;y<h;y++)for(let x=0;x<w;x++)pixels.set(fn(x,y),3*(y*w+x));
  return {w,h,pixels};
}
function fixture(w,h,name){
  return grid(w,h,(x,y)=>{
    if(name==='below-threshold')return [(x%11)*.1,(y%9)*.13,.99];
    if(name==='shoulder')return x<16?[1.554,1.554,1.554]:[1.546,1.546,1.546];
    if(x>=w-7 && y>=h-9)return [7,7,7];
    if((x-w*.41)**2+(y-h*.37)**2<50)return [6.5,3.2,.83];
    return [.18,.32+(y%3)*.07,.64+(x%5)*.08];
  });
}
function bilinear(g,u,v){
  const x=u*g.w-.5,y=v*g.h-.5,i=Math.floor(x),j=Math.floor(y),a=x-i,b=y-j;
  const at=(x,y)=>3*(Math.max(0,Math.min(g.h-1,y))*g.w+Math.max(0,Math.min(g.w-1,x)));
  return [0,1,2].map(c=>g.pixels[at(i,j)+c]*(1-a)*(1-b)+g.pixels[at(i+1,j)+c]*a*(1-b)
    +g.pixels[at(i,j+1)+c]*(1-a)*b+g.pixels[at(i+1,j+1)+c]*a*b);
}
function sourceTaps(kernel){
  const sigma=kernel/3,g=i=>i<kernel?.39894*Math.exp(-.5*i*i/(sigma*sigma))/sigma:0;
  const taps=[g(0),kernel/2];
  for(let i=1;i<kernel;i+=2){
    const sum=g(i)+g(i+1);
    taps.push(i+g(i+1)/sum,sum);
  }
  return taps;
}
function reference(source,weights){
  let w=source.w>>1,h=source.h>>1;
  let input=grid(w,h,(x,y)=>{
    const p=bilinear(source,(x+.5)/w,(y+.5)/h);
    const t=Math.max(0,Math.min(1,((.2126*p[0]+.7152*p[1]+.0722*p[2])-threshold)/.01));
    return p.map(c=>c*t*t*(3-2*t));
  });
  const vertical=[];
  for(const kernel of [6,10,14,18,22]){
    const taps=sourceTaps(kernel);
    for(let axis=0;axis<2;axis++){
      const before=input;
      input=grid(w,h,(x,y)=>{
        const u=(x+.5)/w,v=(y+.5)/h;
        const center=bilinear(before,u,v).map(c=>c*taps[0]);
        for(let i=2;i<taps.length;i+=2){
          const du=axis===0?taps[i]/w:0,dv=axis===1?taps[i]/h:0;
          const l=bilinear(before,u-du,v-dv),r=bilinear(before,u+du,v+dv);
          for(let j=0;j<3;j++)center[j]+=(l[j]+r[j])*taps[i+1];
        }
        return center;
      });
    }
    vertical.push(input);w>>=1;h>>=1;
  }
  w=vertical[0].w;h=vertical[0].h;
  return grid(w,h,(x,y)=>{
    const sum=[0,0,0];
    vertical.forEach((g,k)=>bilinear(g,(x+.5)/w,(y+.5)/h).forEach((v,j)=>sum[j]+=v*weights[k]));
    return sum.map(v=>strength*v);
  });
}
