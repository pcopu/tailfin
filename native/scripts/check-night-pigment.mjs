import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const original=p=>execFileSync('git',['show',pin+':src/world/terrain/'+p+'.ts'],{encoding:'utf8'});
const piece=(code,first,next)=>{const a=code.indexOf(first),b=code.indexOf(next,a);assert(a>=0&&b>a);return code.slice(a,b);};
const image=piece(original('terrain-imagery'),'  const saturation =','  const footprint =');
const surface=piece(original('terrain-shader'),'    const satLuma =','    const rawSnowMask =');
const night=piece(original('night-lights'),'  const masonry =','  const boundaries =');
const native=readFileSync('native/Sources/TailfinMetal/CaptureAncillaryMetal.swift','utf8');
const kernel=piece(native,'    float2 captureNightPigment','    float3 captureNight(');
const lens=piece(native,'        const float tropical=1.f-smoothstep(24.f,36.f,abs(map.geography.x));','        const float developed=');
assert.match(native,/if\(view.w<\.5f \|\| any\(uv<0.f\) \|\| any\(uv>1.f\)\) return float3\(0.f\);/);
assert.match(lens,/const float2 pigment=captureNightPigment\(photo,tropical\)/);
assert.match(original('terrain-shader'),/luma: satLuma,\s*chroma: satChroma,/);
const run=new Function('row',`
class V {
 constructor(v){this.v=v;}
 zip(b,f){b=b instanceof V?b.v:b;return new V(Array.isArray(this.v)?this.v.map((a,i)=>f(a,Array.isArray(b)?b[i]:b)):f(this.v,b));}
 sub(b){return this.zip(b,(a,z)=>a-z);}
 add(b){return this.zip(b,(a,z)=>a+z);}
 mul(b){return this.zip(b,(a,z)=>a*z);}
 div(b){return this.zip(b,(a,z)=>a/z);}
 oneMinus(){return this.zip(0,a=>1-a);}
 toVar(){return this;}
 get x(){return float(this.v[0]);} get y(){return float(this.v[1]);} get z(){return float(this.v[2]);}
}
const float=x=>new V(x),vec3=x=>new V([x.v,x.v,x.v]);
const min=(a,b)=>a.zip(b,Math.min),max=(a,b)=>a.zip(b,Math.max),mix=(a,b,t)=>a.add(b.sub(a).mul(t));
const dot=(a,b)=>float(a.v.reduce((n,x,i)=>n+x*b.v[i],0));
const smoothstep=(a,b,w)=>{const t=Math.max(0,Math.min(1,(w.v-a.v)/(b.v-a.v)));return float(t*t*(3-2*t));};
const lumaWeights=new V([.2126,.7152,.0722]),rawSat=new V(row.slice(1)),lat=row[0];
const tropical=smoothstep(float(24),float(36),float(Math.abs(lat))).oneMinus();
const params={uniforms:{uTropical:tropical}};
${image}
${surface}
const luma=satLuma,chroma=satChroma;
${night}
return [luma.v,chroma.v,masonry.v];
`);
const d=mkdtempSync(join(tmpdir(),'tailfin-night-pigment-'));
try {
 const cpp=join(d,'fixture.cpp'),binary=join(d,'fixture');
 writeFileSync(cpp,`#include<cmath>
#include<algorithm>
#include<iomanip>
#include<iostream>
using std::abs; using std::max; using std::min;
struct float2 {float x,y;float2(float x,float y):x(x),y(y){}};
struct float3 {
 float x,y,z;float3():x(0),y(0),z(0){}
 float3(float x,float y,float z):x(x),y(y),z(z){}
 explicit float3(float x):x(x),y(x),z(x){}
};
float dot(float3 a,float3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float mix(float a,float b,float t){return a+(b-a)*t;}
float3 mix(float3 a,float3 b,float t){return{mix(a.x,b.x,t),mix(a.y,b.y,t),mix(a.z,b.z,t)};}
float smoothstep(float a,float b,float t){t=std::clamp((t-a)/(b-a),0.f,1.f);return t*t*(3-2*t);}
${kernel}
int main(){
 std::cout<<std::setprecision(11);
 float3 photo;struct {struct {float x;} geography;} map;
 while(std::cin>>map.geography.x>>photo.x>>photo.y>>photo.z){
${lens}
 const float oldLim=dot(photo,float3(.2126f,.7152f,.0722f));
 const float oldChroma=max(photo.x,max(photo.y,photo.z))-min(photo.x,min(photo.y,photo.z));
 const float old=smoothstep(.046f,.25f,oldLim)*(1.f-smoothstep(.24f,.58f,oldChroma));
 std::cout<<pigment.x<<' '<<pigment.y<<' '<<masonry<<' '<<old<<'\\n';
 }
}
`);
 execFileSync(process.env.CXX||'c++',['-O2','-ffp-contract=off','-std=c++17',cpp,'-o',binary]);
 const rows=[];
 for(const lat of [-85,-36,-30,-24,0,24,30,36,85])
  for(const x of [0,.001,.004,.005,.025,.06,.15,.26,.44,.78,1])
   for(const y of [0,.001,.004,.005,.025,.06,.15,.26,.44,.78,1])
    for(const z of [0,.001,.004,.005,.025,.06,.15,.26,.44,.78,1])rows.push([lat,x,y,z]);
 const actual=execFileSync(binary,{encoding:'utf8',input:rows.map(x=>x.join(' ')).join('\n')}).trim().split('\n');
 assert.equal(actual.length,rows.length);
 let max=0,previous=0,changed=0,neutral=0;
 rows.forEach((row,i)=>{
    const out=actual[i].split(' ').map(Number),want=run(row);
    for(let j=0;j<3;j++)max=Math.max(max,Math.abs(out[j]-want[j]));
    previous=Math.max(previous,Math.abs(out[2]-out[3]));
    if(Math.abs(out[2]-out[3])>.01)changed++;
    if(row[1]===row[2]&&row[1]===row[3]){assert(Math.abs(out[2]-out[3])<1e-6);neutral++;}
 });
 assert(max<1.5e-6,max);assert(previous>.3,previous);assert(changed>1000,changed);
 console.log(`${rows.length} compiled float32 pigment/masonry probes vs pinned original, max delta ${max}; previous response up to ${previous} off. ${changed} changed by >.01, ${neutral} neutral-color controls unchanged. No GPU imagery claim.`);
} finally {rmSync(d,{recursive:true,force:true});}
