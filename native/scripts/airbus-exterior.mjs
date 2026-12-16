// Source-backed exterior journey: execute the shipped MSL math with Clang and
// read optional original decoded stock GLB locally. No raster or asset written.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const source=p=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:'+p],{encoding:'utf8'});
const rig=source('src/atmosphere/atmosphere-rig.ts'),airbus=source('src/aircraft/models/a350/assemble.ts');
assert.match(airbus,/envMapIntensity = group === body \? 0.86 : 0.24/);
assert.match(airbus,/skin.roughness = 0.255 - 0.092 \* wet;[\s\S]*wing.roughness = 0.32 - 0.095 \* wet;/);
assert.match(rig,/hemiLight.color.copy\(palette.midSkyColor\).lerp\(palette.cloudTopAmbient, localInCloud\)/);
assert.match(rig,/lerp\(palette.cloudTopAmbient, localInCloud \* 0.56\)/);
assert.match(rig,/MathUtils.lerp\(palette.hemiIntensity, 2.65, localInCloud\)/);
assert.match(rig,/imcSunAtten = Math.min\(transmission, 1 - localInCloud \* 0.88\)/);
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(host,/stage=originalAirbus && surface.airbusGroup==1 && !surface.decal && prop == .none \? exteriorLighting:nil/);
assert.match(host,/if stage != nil && maps==nil \{\s*pbr.z=surface.airbusRoughness\s*pbr.w=surface.airbusMetalness/);
assert.match(host,/airbusExteriorOptics:Bool=false/);
assert.match(host,/let exteriorAirbus=airbusExteriorOptics && materialOptics/);
assert.match(host,/let wetRough=originalAirbus && !cockpit/);
assert.match(host,/#ifdef TAILFIN_AIRBUS_EXTERIOR\s+if\(optics.slots.w>1.5f\)/);
assert.match(host,/exteriorCoat=stage != nil \? surface.airbusClearcoat:nil/);
assert.match(host,/scalarCoat=deckLamp \? surface.airbusClearcoat:nil/);
assert.match(host,/slots:SIMD4\([^\n]+stage != nil \? 2:circuit \? 1:0/);
assert.match(host,/if\(optics.slots.w>1.5f\)[\s\S]*?airbusExtDirect[\s\S]*?airbusExtHemi[\s\S]*?aircraftIbl[\s\S]*?airbusCoatFinish[\s\S]*?outgoing\+emissive/);
assert.match(host,/deckCool:stage.map \{rgb\(\$0.sky\)\} \?\? cool,deckWarm:stage.map \{rgb\(\$0.ground\)\} \?\? warm/);
const layout=host.match(/struct OpticalMaterial \{float4 ([^;]+);/)[1];
assert.equal(layout.replaceAll(' ',''),host.match(/struct OpticalMaterial \{var ([^:]+):SIMD4<Float>/)[1].replaceAll(' ',''));

const sw=readFileSync('native/Sources/TailfinMetal/AirbusExteriorMetal.swift','utf8');
const stub=String.raw`
#include <cmath>
#include <cstdio>
#include <algorithm>
using std::max;using std::sqrt;
using float2=float __attribute__((ext_vector_type(2)));
using float3=float __attribute__((ext_vector_type(3)));
float dot(float3 a,float3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float3 cross(float3 a,float3 b){return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
float3 normalize(float3 n){return n/sqrt(dot(n,n));}
float clamp(float a,float lo,float hi){return std::clamp(a,lo,hi);}
float mix(float a,float b,float t){return a+(b-a)*t;}
float3 mix(float3 a,float3 b,float t){return a+(b-a)*t;}
`;
const driver=String.raw`
int main() {
 float f[26];
 while (fread(f,sizeof(float),26,stdin)==26) {
   const auto v3=[&](int i){return float3{f[i],f[i+1],f[i+2]};};
   const auto n=normalize(v3(0)),v=normalize(v3(3)),l=normalize(v3(6)),key=v3(9),base=v3(12);
   const auto beam=airbusExtDirect(n,v,l,key,base,f[15],f[16],f[18]+f[19]);
   const auto hemi=airbusExtHemi(n,v3(20),v3(23),base,f[16],f[17],float2{f[18],f[19]});
   const auto coat=airbusExtGGX(n,v,l,.14f,float3(.04f))*key;
   const float out[9]={beam.x,beam.y,beam.z,hemi.x,hemi.y,hemi.z,coat.x,coat.y,coat.z};
   if(fwrite(out,sizeof(float),9,stdout)!=9)return 1;
 }
}
`;
const dot=(a,b)=>a.reduce((s,v,i)=>s+v*b[i],0),len=a=>Math.sqrt(dot(a,a)),unit=a=>a.map(x=>x/len(a)),
  sat=x=>Math.max(0,Math.min(1,x)),mix=(a,b,t)=>a+(b-a)*t,plus=(a,b)=>a.map((x,i)=>x+b[i]);
const weight=x=>2**((-5.55473*x-6.98316)*x),fresnel=(x,f0)=>mix(f0,1,weight(x));
const vectors=(i,phase)=>unit([Math.cos(i*.13+phase),Math.sin(i*.73+.61*phase),Math.cos(i*.32+.42*phase)]);
const rr=[.045,.078,.14,.23,.255,.32,.66,.9,1],mm=[0,.02,.14,.57,.67,.83,1];
const rows=[];
for(let i=0;i<2048;i++){
  const n=vectors(i,1),v=i%29===0?n:vectors(i,4),l=i%29===0?n:i%31===0?v.map(x=>-x):vectors(i,7);
  rows.push([...n,...v,...l,1.61,1.13,.82,.476,.554,.646,rr[i%rr.length],mm[i%mm.length],
    [.21,.6,1][i%3],i%7===0?1:.69,i%7===0?0:.14,.20,.35,.58,.11,.09,.071].map(Math.fround));
}
function oracle(f){
  const n=unit(f.slice(0,3)),v=unit(f.slice(3,6)),l=unit(f.slice(6,9)),key=f.slice(9,12),base=f.slice(12,15);
  const [rough,metal,ao,A,B]=f.slice(15,20), sky=f.slice(20,23),ground=f.slice(23,26);
  const hl=plus(l,v), nl=sat(dot(n,l)), nv=sat(dot(n,v));
  const h=len(hl)>1e-6 ? unit(hl):n, vh=sat(dot(v,h)),nh=sat(dot(n,h));
  function ggx(r){
    if(len(hl)<=1e-6||!nl)return 0;
    const a2=r**4,vis=.5/Math.max(1e-6,nl*Math.sqrt(a2+(1-a2)*nv**2)+nv*Math.sqrt(a2+(1-a2)*nl**2));
    return nl*vis*a2/(Math.PI*(1-nh**2*(1-a2))**2);
  }
  const diffuse=base.map(c=>len(hl)<=1e-6?0:c*(1-metal)*nl*(1-fresnel(vh,.04))/Math.PI);
  const f0=base.map(c=>mix(.04,c,metal));
  const beam=diffuse.map((c,k)=>key[k]*(c+ggx(rough)*fresnel(vh,f0[k])*(1+f0[k]*(1/(A+B)-1))));
  const single=.04*A+B,lost=1-A-B,avg=.04+.96/21,consumed=single+single*avg*lost/(1-lost*avg);
  const hemi=base.map((c,k)=>mix(ground[k],sky[k],sat(n[1]*.5+.5))*c*(1-metal)*ao*(1-consumed)/Math.PI);
  return [...beam,...hemi,...key.map(c=>c*ggx(Math.fround(.14))*fresnel(vh,.04))];
}

const tmp=mkdtempSync(join(tmpdir(),'tailfin-exterior-'));
try{
 const cpp=join(tmp,'exterior.cc'),gpu=join(tmp,'math');
 writeFileSync(cpp,stub+sw.split('"""')[1]+driver);
 execFileSync('clang++',['-std=c++17','-O2','-ffp-contract=off',cpp,'-o',gpu],{stdio:'inherit'});
 const numbers=execFileSync(gpu,{input:Buffer.from(new Float32Array(rows.flat()).buffer)});
 let peak=0;
 rows.forEach((f,i)=>oracle(f).forEach((b,j)=>{
   const a=numbers.readFloatLE((i*9+j)*4),d=Math.abs(a-b)/Math.max(1,Math.abs(b));peak=Math.max(peak,d);
   assert(d<.00035,`${i}/${j}: ${a} !== ${b}`);
 }));

 const build=execFileSync('swift',['build','--package-path','native','--show-bin-path'],{encoding:'utf8'}).trim();
 const objects=readdirSync(join(build,'TailfinCore.build')).filter(f=>f.endsWith('.swift.o')).map(f=>join(build,'TailfinCore.build',f));
 const swift=join(tmp,'main.swift'),exe=join(tmp,'swift-exterior');
 writeFileSync(swift,`import Foundation
import TailfinCore
func vec(_ a:SIMD3<Double>)->[Double] {[a.x,a.y,a.z]}
var light=[[Any]]()
for e in [-12.0,-11,-8,-5,-4,0,14,50] {for h in [0.0,6000] {for c in [0.0,0.37,1] {for t in [0.04,0.88,1] {
  let p=SkyLighting(elevation:e,altitude:h,overcast:0.14,storm:0.31,sunScale:0.92,hemiScale:0.95)
  let sun=Daylight.direction(for:SIMD2(e,238))
  let a=AirbusExteriorLighting(p,elevation:e,sun:sun,sunVisibility:0.81,transmission:t,localCloud:c)
  light.append([e,c,t,vec(sun),vec(p.sun),p.sunIntensity,vec(p.mid),vec(p.ground),vec(p.cloudTop),p.hemiIntensity,
      vec(a.keyDirection),vec(a.key),vec(a.sky),vec(a.ground),a.environment])
}}}}
var model=[[Any]]()
if CommandLine.arguments.count==2 {
 let mesh=try AirframeMesh.read(file:URL(fileURLWithPath:CommandLine.arguments[1]),optics:true)
 guard mesh.admitsSwitch(to:.heavy,optics:true) else { throw AirframeMesh.Issue.geometry }
 model=mesh.surfaces.filter {$0.airbusGroup==1}.map { x in
   [x.count/3,x.airbusRoughness,x.airbusMetalness,(x.airbusClearcoat.map {[$0.x,$0.y]} as Any? ?? NSNull()),x.maps == nil]
 }
}
FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject:[light,model]))
`);
 execFileSync('swiftc',[...(process.platform==='linux'?['-I','native/Sources/CZlib','-lz']:[]),'-I',join(build,'Modules'),swift,...objects,'-o',exe]);
 const [light,model]=JSON.parse(execFileSync(exe,process.argv.slice(2)));
 const v=(a,b)=>assert(a.every((x,i)=>Math.abs(x-b[i])<2e-12));
 const inv=(a,b,t)=>a.map((x,i)=>mix(x,b[i],t));
 for(const [e,c,t,sun,sunColor,intensity,mid,gnd,cloud,h,dir,key,sky,ground,env] of light) {
   const q=sat((e+11)/7),moon=1-q*q*(3-2*q);
   const direct=Math.min(t,1-.88*c),lightColor=moon>0?[.52,.68,1]:sunColor;
   const scale=moon>0?.41*moon*.81*direct:intensity*direct;
   const hemi=mix(h,2.65,c);
   if(!moon)v(dir,sun);
   v(key,lightColor.map(x=>x*scale));v(sky,inv(mid,cloud,c).map(x=>x*hemi));v(ground,inv(gnd,cloud,c*.56).map(x=>x*hemi));
   assert(Math.abs(env-(1-.29*(1-t)-.34*c))<2e-12);
 }
 if(process.argv[2]){
   const bytes=readFileSync(process.argv[2]),length=bytes.readUInt32LE(12);
   const doc=JSON.parse(bytes.subarray(20,20+length).toString().trim());
   const all=[],root=doc.nodes.findIndex(n=>n.name==='Airframe');
   function add(i){
     const n=doc.nodes[i];
     if(n.mesh!=null)for(const p of doc.meshes[n.mesh].primitives){
       const count=doc.accessors[p.indices].count/3,m=doc.materials[p.material];all.push({count,m});
     }
     for(const j of n.children??[])add(j);
   }
   add(root);
   assert.equal(model.length,all.length);
   let coatFaces=0,total=0,count=0,found=new Set();
   all.forEach(({count:n,m},i)=>{
     const p=m.pbrMetallicRoughness??{},coat=m.extensions?.KHR_materials_clearcoat;
     const values=model[i], expected=[n,p.roughnessFactor??1,p.metallicFactor??1];
     assert.deepEqual(values.slice(0,3).map(Math.fround),expected.map(Math.fround));
     assert.deepEqual(values[3]?.map(Math.fround)??null,coat?[coat.clearcoatFactor,coat.clearcoatRoughnessFactor].map(Math.fround):null);
     if(coat){count++;coatFaces+=n}
     assert.equal(values[4],true);
     found.add(m.name);total+=n;
   });
   assert.equal(found.size,19);assert.equal(model.length,81);
   console.log(`Actual local original: ${found.size} exterior materials, ${model.length} draws, ${total} triangles; ${count} authored clearcoat draws (${coatFaces} triangles), all physical factors preserved without data maps.`);
 }
 console.log(`${rows.length} shipped MSL base/coat/hemisphere samples (max scaled delta ${peak}), ${light.length} source solar/hemisphere states matched. No Metal pixels claimed.`);
}finally{rmSync(tmp,{recursive:true,force:true})}
