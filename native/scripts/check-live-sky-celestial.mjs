// Execute the exact pinned original TSL celestial branch and actual emitted MSL body.
// A float32 source shim verifies arithmetic, not GPU compilation or moving pixels.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

const root=fileURLToPath(new URL('../..',import.meta.url));
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const original=path=>execFileSync('git',['show',pin+':'+path],{cwd:root,encoding:'utf8'});
const shader=original('src/atmosphere/sky-shader.ts');
const take=shader.slice(shader.indexOf('        If(u.uSunDir.y.lessThan(-0.05).and(dir.y.greaterThan(0)),'),shader.indexOf('        const discOuter'));
assert(take.includes('MOON_DIRECTION')&&take.includes('seed.yzx')&&take.includes('star.mul(0.35)'));
const celestial=original('src/config/celestial.ts');
const match=/MOON_DIRECTION\s*=\s*new (?:THREE\.)?Vector3\(([^)]*)\)\.normalize\(\)/.exec(celestial);
assert(match,'Unexpected authored moon');
const moon=match[1].split(',').map(Number),F=Math.fround;
function normalize(v){
  const sum=v.map(x=>F(F(x)*F(x))).reduce((a,b)=>F(a+b),0);
  const inv=F(1/F(Math.sqrt(sum)));
  return v.map(x=>F(F(x)*inv));
}
const moonDirection=normalize(moon);
const m=(x,y)=>F(F(x)*F(y)), plus=(x,y)=>F(F(x)+F(y)),sub=(x,y)=>F(F(x)-F(y));
class V {
  constructor(v) {this.v=v.map(F);}
  zip(v,fn){v=vec(v);const n=Math.max(this.v.length,v.v.length);return new V(Array.from({length:n},(_,i)=>fn(this.v[i%this.v.length],v.v[i%v.v.length])));}
  add(x){return this.zip(x,plus);}mul(x){return this.zip(x,m);}sub(x){return this.zip(x,sub);}
  div(x){return this.zip(x,(a,b)=>F(a/b));} oneMinus(){return new V(this.v.map(x=>sub(1,x)));}
  greaterThan(x){return this.zip(x,(a,b)=>a>b?1:0);}lessThan(x){return this.zip(x,(a,b)=>a<b?1:0);}
  and(x){return this.zip(x,(a,b)=>a&&b?1:0);}addAssign(x){this.v=this.add(x).v;}
  negate(){return this.mul(-1);}toVar(){return new V(this.v);}
}
for(const [name,inds] of Object.entries({x:[0],y:[1],z:[2],xz:[0,2],xy:[0,1],xxy:[0,0,1],yzz:[1,2,2],yzx:[1,2,0],zyx:[2,1,0]}))
 Object.defineProperty(V.prototype,name,{get(){return new V(inds.map(i=>this.v[i]));}});
const vec=x=>x instanceof V?x:new V([x]);
const vector=(...x)=>new V(x.flatMap(a=>a instanceof V?a.v:[a]));
const def=(map)=>o=>new V(vec(o).v.map(map));
const smooth=(a,b,o)=>new V(vec(o).v.map(x=>{
  const low=vec(a).v[0],high=vec(b).v[0];
  const t=F(Math.max(0,Math.min(1,F(sub(x,low)/sub(high,low)))));
  return m(m(t,t),sub(3,m(2,t)));
}));
const d=(a,b)=>vec(vec(a).v.map((v,i)=>m(v,vec(b).v[i])).reduce(plus,0));
const run=new Function('V','float','vec3','exp','floor','fract','dot','max','pow','smoothstep','If','MOON_DIRECTION',`
 return (u,dir) => {const skyBase=vec3(0,0,0);
 `+take+`;return skyBase.v;};
`)(V,vec,vector,def(Math.exp),def(Math.floor),def(x=>sub(x,Math.floor(x))),d,
 (a,b)=>vec(a).zip(b,Math.max),(a,b)=>vec(a).zip(b,Math.pow),smooth,(condition,f)=>{if(condition.v[0])f();},
 {x:moonDirection[0],y:moonDirection[1],z:moonDirection[2]});
const msl=readFileSync(join(root,'native/Sources/TailfinMetal/FlightDaylightSkyMetal.swift'),'utf8')
 .match(/static let night = """\n([^]*?)\n"""/)[1].replace(/\bconstant\b/g,'const');
const W=mkdtempSync(join(tmpdir(),'tailfin-night-')),p=n=>join(W,n);
try{
  writeFileSync(p('night.cpp'),`
#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
using std::max;using std::sqrt;using std::exp;using std::pow;
struct float2 {float x,y;float2(float a=0):x(a),y(a){};float2(float a,float b):x(a),y(b){};};
struct float3 {float x,y,z;float3(float a=0):x(a),y(a),z(a){};float3(float a,float b,float c):x(a),y(b),z(c){};};
struct float4{float x,y,z,w;};
struct FlightSky{float4 sun,wind;};
float2 operator+(float2 a,float2 b){return {a.x+b.x,a.y+b.y};}
float2 operator-(float2 a,float2 b){return {a.x-b.x,a.y-b.y};}
float2 operator*(float2 a,float b){return {a.x*b,a.y*b};}
float2 operator/(float2 a,float b){return {a.x/b,a.y/b};}
float3 operator+(float3 a,float3 b){return {a.x+b.x,a.y+b.y,a.z+b.z};}
float3 operator*(float3 a,float3 b){return {a.x*b.x,a.y*b.y,a.z*b.z};}
float3 operator*(float3 a,float b){return a*float3(b);}
float3& operator+=(float3&a,float3 b){return a=a+b;}
float dot(float2 a,float2 b){return a.x*b.x+a.y*b.y;}
float dot(float3 a,float3 b){return (a.x*b.x+a.y*b.y)+a.z*b.z;}
float3 normalize(float3 a){return a*(1.f/sqrt(dot(a,a)));}
float2 floor(float2 a){return {std::floor(a.x),std::floor(a.y)};}
float f(float a){return a-std::floor(a);}
float2 fract(float2 a){return {f(a.x),f(a.y)};}
float3 fract(float3 a){return {f(a.x),f(a.y),f(a.z)};}
float smoothstep(float a,float b,float x){
 float t=std::clamp((x-a)/(b-a),0.f,1.f);return (t*t)*(3.f-(2.f*t));
}
`+msl+`
int main(){
 float y,c,s,x,v,z;std::cout<<std::setprecision(12);
 while(std::cin>>y>>c>>s>>x>>v>>z){
   const auto q=flightSkyNight(float3(x,v,z),FlightSky{float4{0,y,0,c},float4{0,0,0,s}});
   std::cout<<q.x<<' '<<q.y<<' '<<q.z<<'\\n';
 }
}
`);
  execFileSync(process.env.CXX||'c++',['-std=c++17','-O2','-ffp-contract=off',p('night.cpp'),'-o',p('night')]);
  const inputs=[];
  for(const y of [0.4,-.05,-.0501,-.09,-.135,-.189,-.19,-.7]){
    for(const [c,s] of [[0,0],[.28,.21],[.7,.65],[1,0],[.4,1]]){
      inputs.push([y,c,s,...moonDirection],[y,c,s,1,0,0],[y,c,s,0,1,0],[y,c,s,0,-1,0]);
      for(let j=0;j<18;j++)for(let i=0;i<96;i++){
        const up=(j+.75)/20,az=(i+.31+j*.16)*Math.PI/48,rr=Math.sqrt(1-up*up);
        inputs.push([y,c,s,...normalize([rr*Math.cos(az),up,rr*Math.sin(az)])]);
      }
    }
  }
  const out=execFileSync(p('night'),{input:inputs.map(x=>x.map(F).join(' ')).join('\n'),encoding:'utf8',maxBuffer:8*1024*1024})
       .trim().split('\n').map(x=>x.split(' ').map(Number));
  assert.equal(out.length,inputs.length);
  let lit=0,moonLit=0,stars=0,diff=0;
  inputs.forEach(([y,c,s,...v],i)=>{
    const expect=run({uSunDir:vector(0,y,0),uSkyCover:vec(c),uStormDarkening:vec(s)},vector(...v));
    if(expect[2]>0)lit++;
    if(expect[2]>1)moonLit++;
    if(expect[2]>1e-4&&expect[2]<.06&&v.reduce((a,x,k)=>a+x*moonDirection[k],0)<.91)stars++;
    for(let j=0;j<3;j++){
      const e=Math.abs(expect[j]-out[i][j]);diff=Math.max(e,diff);
      assert(e<2.5e-5,`Night sample ${i}/${j} differs by ${e}`);
    }
  });
  assert(moonLit>4&&stars>12&&lit>1000);
  console.log(JSON.stringify({rendered:false,rays:inputs.length,positiveCelestial:lit,moonCores:moonLit,
    starOnlyControlledRays:stars,maxAbsoluteRGB:diff}));
}finally{rmSync(W,{recursive:true,force:true});}
