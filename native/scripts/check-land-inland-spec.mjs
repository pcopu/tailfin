import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const pinned=execFileSync('git',['show',
    '522c6550e0181cd64bef41434d4a724f6037a105:src/world/terrain/terrain-shader.ts'],{encoding:'utf8'});
const msl=readFileSync('native/Sources/TailfinMetal/TerrainBiomeMetal.swift','utf8');
const source=pinned.slice(pinned.indexOf('    const fresnelPow5 ='),pinned.indexOf('    const flashDelta ='));
const start=msl.indexOf('        const float wetOrWater=');
const native=msl.slice(start,msl.indexOf('        float3 delta=p-u.flash.xyz;'));
assert.match(source,/clamp\(max\(wetness, inlandWaterMask\)/);
assert.match(native,/wetOrWater=clamp\(max\(wet,inland\)/);
const original=new Function('row',`
class V {
    constructor(v) { this.v=v; }
    add(r) { return float(this.v+r.v); }
    sub(r) { return float(this.v-r.v); }
    mul(r) { return float(this.v*(r instanceof V ? r.v:r)); }
    oneMinus() { return float(1-this.v); }
}
const float=x=>new V(x), max=(a,b)=>float(Math.max(a.v,b.v));
const mix=(a,b,t)=>float(a.v+(b.v-a.v)*t.v), pow=(a,b)=>float(a.v**b.v);
const clamp=(a,b,c)=>float(Math.max(b.v,Math.min(c.v,a.v)));
const smoothstep=(a,b,d)=>{const c=clamp(float((d.v-a.v)/(b.v-a.v)),float(0),float(1)).v;return float(c*c*(3-2*c));};
const [wetness,inlandWaterMask,finalRough,ndv,ndh,snowMask,detailNoiseB,uSunColor,cloudTransmittance]=row.map(float);
${source}
return surfaceSpec.v;
`);
const rows=[];
for(const wet of [0,.08,.37,.75,.98]) for(const inland of [0,.001,.15,.5,.85,1])
 for(const rough of [.07,.22,.57,.96]) for(const ndv of [.02,.15,.53,.99,1])
  for(const [ndh,snow,b] of [[0,0,0],[.83,0,.3],[.965,0,.55],[.992,.16,.91],[.995,.7,.97],[1,1,1],[1,0,.9]])
   rows.push([wet,inland,rough,ndv,ndh,snow,b,.91,.77]);
const d=mkdtempSync(join(tmpdir(),'tailfin-land-inland-'));
try {
 const cpp=join(d,'fixture.cpp'),binary=join(d,'fixture');
 writeFileSync(cpp,`#include<algorithm>
#include<cmath>
#include<iomanip>
#include<iostream>
using std::pow; using std::max; using std::clamp;
float mix(float a,float b,float t){return a+(b-a)*t;}
float smoothstep(float a,float b,float t){t=clamp((t-a)/(b-a),0.f,1.f);return t*t*(3.f-2.f*t);}
int main(){
 std::cout<<std::setprecision(11);
 float wet,inland,rough,ndv,ndh,snow,b,key,sun;
 while(std::cin>>wet>>inland>>rough>>ndv>>ndh>>snow>>b>>key>>sun){
${native}
 const float originalDry=pow(ndh,mix(14.f,180.f,1.f-rough))*
    mix(clamp(mix(.008f,.048f,fifth),.008f,.05f),mix(.02f,.62f,fifth),clamp(wet,0.f,1.f))*
    mix(.012f,2.1f,wet)*(1.f-snow)+snow*smoothstep(.84f,.98f,b)*pow(ndh,240.f)*.14f;
 std::cout<<spec*key*sun<<' '<<originalDry*key*sun<<'\\n';
 }
}
`);
 execFileSync(process.env.CXX||'c++',['-O2','-ffp-contract=off','-std=c++17',cpp,'-o',binary]);
 const actual=execFileSync(binary,{encoding:'utf8',input:rows.map(x=>x.join(' ')).join('\n')}).trim().split('\n');
 assert.equal(actual.length,rows.length);
 let maxDelta=0,maxOld=0,changed=0,dryChecks=0;
 rows.forEach((row,i)=>{
    const [value,old]=actual[i].split(' ').map(Number),want=original(row);
    maxDelta=Math.max(maxDelta,Math.abs(want-value));
    maxOld=Math.max(maxOld,Math.abs(want-old));
    if(Math.abs(value-old)>1e-5)changed++;
    if(row[1]===0 || row[1]<=row[0]) {assert.equal(value,old,i);dryChecks++;}
 });
 assert(maxDelta<1.5e-6,maxDelta); assert(maxOld>.25,maxOld); assert(changed>400,changed);
 console.log(`${rows.length} compiled float32 specular probes, max source delta ${maxDelta}; old response up to ${maxOld} off, ${dryChecks} no-change dry/wet-dominant controls. Water classification and composition untouched. No GPU claim.`);
} finally {rmSync(d,{recursive:true,force:true});}
