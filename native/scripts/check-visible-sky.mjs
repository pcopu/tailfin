// Execute exact pinned TSL arithmetic and the production MSL daylight helper.
// Controlled repeat textures isolate arithmetic; no Apple or WebGPU run.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

const root=fileURLToPath(new URL('../..',import.meta.url)),read=p=>readFileSync(join(root,p),'utf8');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const stock=execFileSync('git',['show',pin+':src/atmosphere/sky-shader.ts'],{cwd:root,encoding:'utf8'});
const graph=stripTypeScriptTypes(stock.slice(stock.indexOf('export function createSkyRadianceEval'),
  stock.indexOf('export function createAerialPerspectiveFn'))).replaceAll('export ','');
const scripts=read('native/scripts/replay-parity.mjs');
const shim=scripts.slice(scripts.indexOf('class N {'),scripts.indexOf('const sampleTexture='));
const make=new Function(shim+`
  N.prototype.toVar=function(){return new N(this.v.slice());};
  N.prototype.addAssign=function(x){this.v=this.add(x).v;};
  N.prototype.assign=function(x){this.v=node(x).v.slice();};
  N.prototype.negate=function(){return this.mul(-1);};
  N.prototype.greaterThan=function(x){return this.zip(x,(a,b)=>a>b);};
  N.prototype.lessThan=function(x){return this.zip(x,(a,b)=>a<b);};
  N.prototype.and=function(x){return this.zip(x,(a,b)=>a&&b);};
  for(const [name,index] of Object.entries({gb:[1,2],ba:[2,3]})){
    Object.defineProperty(N.prototype,name,{get(){return new N(index.map(i=>this.v[i]));}});
  }
  const Fn=f=>(...a)=>f(a),float=node,vec2=vector,vec3=vector,exp=unary(Math.exp),sqrt=unary(Math.sqrt);
  const pow=(a,b)=>node(a).zip(b,Math.pow),max=(a,b)=>node(a).zip(b,Math.max),mix=mixNode,clamp=clampNode;
  const smoothstep=smoothNode,dot=dtNode,length=v=>node(Math.hypot(...v.v)),normalize=v=>v.div(length(v));
  const If=(test,f)=>{if(test.v[0])f();};
  const WEATHER_WORLD_SPAN=64000,EARTH_RADIUS_M=6371000;
  const sample=(dim,uv)=>{
    const [x,y,z=0]=uv.v.map(a=>a-Math.floor(a));
    return new N([.26+.52*x,.08+.74*y,.17+.59*(dim===3?z:x),.49+.28*z]);
  };
  const textureLevel=sample,texture3DLevel=sample;
`+graph+';return {createSkyRadianceEval,node,vector};')();
const body=read('native/Sources/TailfinMetal/FlightDaylightSkyMetal.swift')
  .match(/static let radiance = """\n([^]*?)\n"""/)[1].replace(/\bconstant\b/g,'const');

const W=mkdtempSync(join(tmpdir(),'tailfin-visible-sky-')),f=n=>join(W,n);
try{
 writeFileSync(f('main.swift'),`
import Foundation
let lamps:[(Weather, Double, Double, SIMD3<Double>, SIMD2<Double>)] = [
  (.skyClear,24,254,SIMD3(5000,1550,5900),.zero),
  (.skyClear,24,254,SIMD3(2100,1550,-1800),.zero),
  (.goldenCumulus,14,238,SIMD3(2400,2800,7300),SIMD2(205440.9598012898,-78443.65166966675)),
  (.goldenCumulus,5,45,SIMD3(16,9400,28),SIMD2(51355,-10125))]
let values=lamps.map { (weather,el,az,eye,wind) -> [[Double]] in
    let a=FlightAtmosphere(weather:weather,cloudsVisible:true,weatherEffects:true,cockpit:false,
                           rawCoverage:0.51,altitude:eye.y,sunElevation:el)
    let s=a.palette
    func b(_ v:SIMD3<Double>,_ w:Double=0)->[Double] {[v.x,v.y,v.z,w]}
    return [b(eye),b(Daylight.direction(for:SIMD2(el,az)),a.skyCover),b(s.sun,a.sunVisibility),b(s.zenith),
            b(s.mid),b(s.horizon,a.horizonDip),b(s.warm),b(s.cloudTop),b(s.cloudBase),
            [wind.x,wind.y,a.enabled ? weather.style.cirrusStrength:0,0]]
}
FileHandle.standardOutput.write(try JSONEncoder().encode(values))
`);
 const core=['Atmosphere','WeatherStyle','FlightLayers','FlightAtmosphere','SkyLighting'];
 execFileSync('swiftc',[...core.map(n=>join(root,'native/Sources/TailfinCore',n+'.swift')),f('main.swift'),'-o',f('values')]);
 const values=JSON.parse(execFileSync(f('values')));
 const cases=[];
 for(const [i,u] of values.entries()){
  const sun=u[1].slice(0,3);
  cases.push([i,sun]); // Inside the disc, not a float-sensitive radius boundary.
  for(const y of [-.96,-.37,-.16,-.061,-.028,-.01,0,.007,.015,.04,.13,.29,.68,.94]){
   for(let a=0;a<24;a++){
    const t=a*Math.PI/12, xz=Math.sqrt(1-y*y);
    const d=[xz*Math.cos(t),y,xz*Math.sin(t)];
    if(d.reduce((s,v,k)=>s+v*sun[k],0)<.9999)cases.push([i,d]);
   }
  }
 }
 writeFileSync(f('sky.cpp'),`
#include <cmath>
#include <iostream>
#include <iomanip>
#include <algorithm>
using std::max;using std::clamp;using std::sqrt;using std::exp;using std::pow;
struct float2 {float x,y;float2(float a,float b):x(a),y(b){};};
struct float3 {float x,y,z;float3(float a=0):x(a),y(a),z(a){};float3(float a,float b,float c):x(a),y(b),z(c){};float3(float2 a,float c):x(a.x),y(a.y),z(c){};};
struct float4 {float x,y,z,w;float3 xyz;float4(float a=0,float b=0,float c=0,float d=0):x(a),y(b),z(c),w(d),xyz(a,b,c){};};
#define VOP(t,o) t operator o(t a,t b)
VOP(float2,+){return {a.x+b.x,a.y+b.y};} VOP(float2,*){return {a.x*b.x,a.y*b.y};}
float2 operator+(float2 a,float b){return a+float2(b,b);} float2 operator*(float2 a,float b){return a*float2(b,b);}
VOP(float3,+){return {a.x+b.x,a.y+b.y,a.z+b.z};} VOP(float3,-){return {a.x-b.x,a.y-b.y,a.z-b.z};}
VOP(float3,*){return {a.x*b.x,a.y*b.y,a.z*b.z};} float3 operator*(float3 a,float b){return a*float3(b);}
float3& operator+=(float3 &a,float3 b){return a=a+b;}
float dot(float2 a,float2 b){return a.x*b.x+a.y*b.y;}
float dot(float3 a,float3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float3 normalize(float3 a){return a*(1.f/sqrt(dot(a,a)));}
float mix(float a,float b,float t){return a+(b-a)*t;} float3 mix(float3 a,float3 b,float t){return a+(b-a)*t;}
float smoothstep(float a,float b,float x){float t=clamp((x-a)/(b-a),0.f,1.f);return t*t*(3.f-2.f*t);}
enum class coord{normalized}; enum class address{repeat}; enum class filter{linear};
struct sampler{constexpr sampler(coord,address,filter){}};
float level(float x){return x;}
float wrap(float a){return a-floor(a);}
float4 fixture(float x,float y,float z,bool vol){x=wrap(x);y=wrap(y);z=wrap(z);
  return {.26f+.52f*x,.08f+.74f*y,.17f+.59f*(vol?z:x),.49f+.28f*z};}
template<class T>struct texture2d{float4 sample(sampler,float2 p,float){return fixture(p.x,p.y,0,false);}};
template<class T>struct texture3d{float4 sample(sampler,float3 p,float){return fixture(p.x,p.y,p.z,true);}};
`+body+`
float4 read4(){float r,g,b,a;std::cin>>r>>g>>b>>a;return {r,g,b,a};}
int main(){ FlightSky u[${values.length}]; for(auto &v:u) v={read4(),read4(),read4(),read4(),read4(),read4(),read4(),read4(),read4(),read4()};
 unsigned i;float x,y,z;std::cout<<std::setprecision(12);
 while(std::cin>>i>>x>>y>>z){
  auto q=flightSkyDaylight(normalize(float3(x,y,z)),u[i],texture2d<float>(),texture3d<float>());
  std::cout<<q.x<<' '<<q.y<<' '<<q.z<<'\\n';
 }
}
`);
 execFileSync(process.env.CXX||'c++',['-std=c++17','-O2','-ffp-contract=off',f('sky.cpp'),'-o',f('sky')]);
 const input=values.map(u=>u.flat().join(' ')).concat(cases.map(([k,dir])=>[k,...dir].join(' '))).join('\n');
 const output=execFileSync(f('sky'),{input,encoding:'utf8'}).trim().split('\n').map(row=>row.split(' ').map(Number));
 const {vector,node}=make;
 const shaders=values.map(([camera,sun,solar,zenith,mid,horizon,warm,top,base,wind])=>{
   const color=v=>vector(...v.slice(0,3));
   return make.createSkyRadianceEval({uCameraPos:color(camera),uSunDir:color(sun),uSunColor:color(solar),
      uZenithColor:color(zenith),uMidSkyColor:color(mid),uHorizonColor:color(horizon),
      uHorizonWarmColor:color(warm),uCloudTopAmbient:color(top),uCloudBaseAmbient:color(base),
      uEarthHorizonDip:node(horizon[3]),uSkyCover:node(sun[3]),uSunVisibility:node(solar[3]),uElapsed:node(camera[3]),
      uCirrusStrength:node(wind[2]),uWindOffset:vector(wind[0]/64000,wind[1]/64000),weatherTexture:2,detail3DTexture:3});
 });
 assert.equal(output.length,cases.length);
 let delta=0,cirrusRays=0;
 for(const [i,[k,dir]] of cases.entries()){
   const args=vector(...dir),match=shaders[k](args,node(1),node(1)).v;
   if(shaders[k](args,node(1),node(0)).v.some((x,j)=>x!==match[j]))cirrusRays++;
   for(let c=0;c<3;c++){
    assert(Number.isFinite(output[i][c]));
    const error=Math.abs(match[c]-output[i][c]); delta=Math.max(error,delta);
    assert(error<(i%337===0?3e-4:1.5e-4),'daylight ray mismatch: '+i+' '+error);
   }
 }
 assert(cirrusRays>20);
 console.log(JSON.stringify({rendered:false,rays:cases.length,cirrusRays,linearRGBComponents:cases.length*3,maxAbsoluteRGB:delta}));
} finally {rmSync(W,{recursive:true,force:true});}
