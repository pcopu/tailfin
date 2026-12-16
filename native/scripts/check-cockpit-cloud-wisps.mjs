// Differential for the actual source post-resolve cockpit shells. The
// texture taps here are controlled inputs, not rendered browser pixels.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes as strip} from 'node:module';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const up=name=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/atmosphere/'+name],{encoding:'utf8'});
const source=up('cloud-composite-shader.ts'),atmosphere=up('atmosphere-system.ts');
const req=source.slice(source.indexOf('u.uLocalInCloud\n'),source.indexOf('        () => {\n          const tunnelActive')).trim().replace(/,$/,'');
const optics=source.slice(source.indexOf('          const tunnelActive'),source.indexOf('\n        },\n      );'));
const sourceShells=optics.match(/const shellOffsets[^=]+= (\[[^]*?\]);/)?.[1];
const shader=readFileSync('native/Sources/TailfinMetal/CloudCockpitWispsMetal.swift','utf8');
const spell=shader.match(/constexpr float3 shells\[3\]=\{([^}]+)\}/)?.[1];
const shapes=[...spell.matchAll(/float3\(([^)]+)\)/g)].map(x=>x[1].split(',').map(s=>Number(s.replaceAll('f',''))));
assert.deepEqual(shapes,JSON.parse(sourceShells.replace(/,\s*\]/g,']')));
assert.match(atmosphere,/const fwdX = horizSpeed > 1\.0 \? velX \/ horizSpeed : -0.25;/);
assert.match(atmosphere,/const fwdZ = horizSpeed > 1\.0 \? velZ \/ horizSpeed : -0.968;/);
assert.match(atmosphere,/uAircraftFwd\.value\.set\(fwdX, 0, fwdZ\)/);
assert.match(shader,/u\.nearSpecial.x>\.16f && u\.nearSpecial.y<6.f && depth>3.2f/);
assert.match(shader,/u\.camera.xyz\+ray\*reach\+drift/);
assert.match(shader,/float3 drift=float3\(u\.weather.z,0.f,u\.weather.w\)/);
assert.match(shader,/repeat3D,p\*v.y,level\(0.f\)/);
assert.match(shader,/target\.write\(float4\(rgb,airframe\),i\)/);
const main=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const graph=readFileSync('native/Sources/TailfinMetal/CloudRenderGraph.swift','utf8');
assert.match(main,/liveCockpitWisps,cockpit,visible.clouds,visualCloud>0.16/);
assert.match(main,/cockpitWispsForward:mistForward/);
assert.match(main,/let v=flight.velocity,speed=hypot\(v.x,v.z\)\s*mistForward=speed>1 \? SIMD3\(Float\(v.x\/speed\),0,Float\(v.z\/speed\)\) : SIMD3\(-0.25,0,-0.968\)/);
assert.match(graph,/notify\(\.composite\)[^]*?if enabled,let forward=cockpitWispsForward/);
const f=x=>x instanceof V?x:new V(x);
class V{
 constructor(x){this.x=x;}
 apply(b,fn){const a=this.x;b=f(b).x;return f(Array.isArray(a)?a.map((c,i)=>fn(c,Array.isArray(b)?b[i]:b)):Array.isArray(b)?b.map(c=>fn(a,c)):fn(a,b));}
 add(b){return this.apply(b,(a,b)=>a+b);}
 sub(b){return this.apply(b,(a,b)=>a-b);}
 mul(b){return this.apply(b,(a,b)=>a*b);}
 greaterThan(b){return this.apply(b,(a,b)=>a>b);}
 lessThan(b){return this.apply(b,(a,b)=>a<b);}
 and(b){return this.apply(b,(a,b)=>a&&b);}
 assign(b){this.x=f(b).x;return this;}
 get r(){return f(this.x[0]);} get g(){return f(this.x[1]);} get a(){return f(this.x[3]);}
 get xcoord(){return this.r;}
}
const choices=[];
for(const cloud of [0,.15999,.16,.16001,.23,.42,.60,.96])for(const start of [3.4,14.8])
 for(const depth of [0.5,3.2,3.21,4.2,5.5,8.2,12.42,23.0,150,115000])
  for(let i=0;i<14;i++){
    const r=[Math.sin(i*.3),.36*Math.cos(i*.31),-Math.cos(i*.3)],mag=Math.hypot(...r);
    choices.push({seq:i,cloud,start,depth,ray:r.map(x=>x/mag),
      forward:[Math.sin(i*.71),0,-Math.cos(i*.71)],
      coords:[3000.2+i*37.37,4200.33+i*.53,-7225.37+i*2.19],wind:[205440.96,-78443.65],
      raw:[.085+i*.112,.22+i*.06,.42+i*.009],bottom:[.20+i*.013,.36,.48],top:[.87,1.2+i*.01,1.4]});
  }
function tapAt(p,i) {
 const a=(Math.sin(p[0]*.57+p[1]*.21-p[2]*.09)*.5+.5);
 const b=(Math.cos(p[1]*.93-i*.15)*.5+.5);
 const q=(Math.sin(p[2]*.24+p[0]*.37)*.5+.5);
 return [a,b,q,(Math.sin(p[1]*.142+p[2]*.26)*.5+.5)];
}
const ops={
 float:f,vec3:(...x)=>f(x.map(v=>f(v).x)),abs:x=>f(Math.abs(f(x).x)),pow:(a,b)=>f(Math.pow(f(a).x,f(b).x)),
 dot:(a,b)=>f(f(a).x.reduce((s,x,i)=>s+x*f(b).x[i],0)),
 clamp:(v,a,b)=>f(Math.max(f(a).x,Math.min(f(b).x,f(v).x))),
 smoothstep:(a,b,v)=>{const t=Math.max(0,Math.min(1,(f(v).x-f(a).x)/(f(b).x-f(a).x)));return f(t*t*(3-2*t));},
 mix:(a,b,t)=>f(a).add(f(b).sub(a).mul(t)),
};
const evaluate=new Function('q','ops','tapAt',`
 const {float,vec3,abs,pow,dot,clamp,smoothstep,mix}=ops;
 const outRgb=float(q.raw),rdW=float(q.ray),sceneDist=float(q.depth);
 const scalar=float,WEATHER_WORLD_SPAN=64000;
 const vector=x=>{const a=float(x); const times=a.mul.bind(a);a.mul=b=>{
   const v=times(b);return Object.assign(v,{wx:v.x[0],wy:v.x[1]});};return a;};
 const u={uLocalInCloud:scalar(q.cloud),uImcNearStart:scalar(q.start),uAircraftFwd:float(q.forward),
 uWindOffset:vector(q.wind.map(v=>v/WEATHER_WORLD_SPAN)),uCameraPos:float(q.coords),
 uCloudBaseAmbient:float(q.bottom),uCloudTopAmbient:float(q.top)};
 const taps=[];
 const texture3DLevel=(tex,coords,lod)=> {
   const value=tapAt(coords.x,q.seq);
   taps.push(value);return float(value);
 };
 if ((${req}).x){
   ${strip(optics.replace('vec3(drift.x, 0, drift.y)','vec3(drift.wx, 0, drift.wy)'))}
 }
 return [outRgb.x,taps];
`);
const ms=shader.slice(shader.indexOf('    float tailfinWispPeriphery'),shader.indexOf('    kernel void'));
const shim=`
#include <cmath>
#include <iostream>
#include <iomanip>
#include <algorithm>
using std::pow;using std::abs;
struct float3{float x,y,z;};
struct float4{float r,g,b,a;};
float3 operator*(float3 a,float k){return {a.x*k,a.y*k,a.z*k};}
float dot(float3 a,float3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float clamp(float x,float a,float b){return std::min(b,std::max(a,x));}
float smoothstep(float a,float b,float x){float t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t);}
float mix(float a,float b,float t){return a+(b-a)*t;}
float3 mix(float3 a,float3 b,float t){return {mix(a.x,b.x,t),mix(a.y,b.y,t),mix(a.z,b.z,t)};}
`;
const tmp=mkdtempSync(join(tmpdir(),'tailfin-wisps-'));
try{
 const file=join(tmp,'main.cpp'),binary=join(tmp,'wisps');
 writeFileSync(file,shim+ms+`
int main(){
  std::cout<<std::setprecision(9);
  float3 rgb,ray,air,bottom,top; float depth,near,cloud;
  const float offset[]={2,8.2f,18.5f},weights[]={.14f,.17f,.14f};
  while(std::cin>>depth>>near>>cloud>>rgb.x>>rgb.y>>rgb.z>>ray.x>>ray.y>>ray.z
        >>air.x>>air.y>>air.z>>bottom.x>>bottom.y>>bottom.z>>top.x>>top.y>>top.z){
    int live=cloud>.16f && near<6.f && depth>3.2f;
    for(int i=0;i<3;++i){float4 tap;std::cin>>tap.r>>tap.g>>tap.b>>tap.a;
      if(live)rgb=tailfinWispLayer(rgb,depth,cloud,near+offset[i],tailfinWispPeriphery(ray,air),weights[i],tap,bottom,top);}
    std::cout<<rgb.x<<' '<<rgb.y<<' '<<rgb.z<<' '<<live<<'\\n';
  }
}
`);
 execFileSync(process.env.CXX??'c++',['-O2','-ffp-contract=off','-std=c++17',file,'-o',binary]);
 const reference=choices.map(q=>evaluate(q,ops,tapAt));
 const rows=choices.map((q,i)=>[q.depth,q.start,q.cloud,...q.raw,...q.ray,...q.forward,...q.bottom,...q.top,
  ...(reference[i][1].length?reference[i][1].flat():Array(12).fill(0))].join(' '));
 const actual=execFileSync(binary,[],{input:rows.join('\n'),encoding:'utf8',maxBuffer:1e6}).trim().split('\n').map(x=>x.split(' ').map(Number));
 let max=0,active=0,changed=0;
 for(let i=0;i<choices.length;i++){
   const [want,taps]=reference[i];
   assert.equal(actual[i][3],taps.length===3?1:0);
   active+=actual[i][3];
   for(let j=0;j<3;j++)max=Math.max(max,Math.abs(actual[i][j]-want[j]));
   if(want.some((v,j)=>Math.abs(v-choices[i].raw[j])>0.01))changed++;
 }
 assert(actual.length===choices.length&&active>0&&changed>0&&max<8e-7);
 console.log(`${actual.length} pinned browser shell/depth cases, ${active} admitted and ${changed} materially tinted scalar controls, max linear delta ${max}. No GPU render.`);
} finally {rmSync(tmp,{recursive:true,force:true});}
