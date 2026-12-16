// Execute the shipped MSL helper with portable Clang. The independent
// reference uses Three r187 getRoughness, LightUtils, BRDF_GGX and
// PhysicalLightingModel.direct/finish, and original Tailfin light positions.
// Supply private decoded assets locally to confirm material admission.
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,readFileSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const source=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/aircraft/models/a350/assemble.ts'],{encoding:'utf8'});
const lamps=['bounce','lamp'].map(name=>{
  const [,hex,range]=source.match(new RegExp(`const ${name} = bag.track\\(new THREE.PointLight\\((0x[0-9a-f]+), [^,]+, ([^\\)]+)\\)\\)`));
  const position=source.match(new RegExp(`${name}.position.set\\(([^)]+)\\)`))[1].split(',').map(Number);
  return {name,range:Number(range),position,rgb:[16,8,0].map(bit=>{
    const c=((Number(hex)>>bit)&255)/255;return c<.04045 ? c/12.92:((c+.055)/1.055)**2.4;
  })};
});
const roles=[...source.match(/group === deck[\s\S]*?\[([^\]]+)\]\.includes\(mesh.material.name\)/)[1].matchAll(/'([^']+)'/g)].map(m=>m[1]);
const core=readFileSync('native/Sources/TailfinCore/AirframeOptics.swift','utf8');
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(host,/let relative=\(body-eye\)\+rolledRight\*local.x\+rolledUp\*local.y-f\*local.z/);
assert.match(host,/let scalarCoat=deckLamp \? surface.airbusClearcoat:nil/);
assert.match(host,/coatIBL=committedAircraftCube != nil && scalarCoat != nil/);
assert.match(host,/airbusCoatFinish\(under,coat,optics.deckCoat.x,clamp\(dot\(sided,v\),0.f,1.f\)\)\+emissive/);
const [layout]=host.match(/struct OpticalMaterial \{float4 [^;}]+;/);
assert.equal(layout.match(/\w+(?=[,;])/g).join(','),host.match(/struct OpticalMaterial \{var ([^:]+):SIMD4<Float>/)[1]);
for(const [i,name] of ['cool','warm'].entries()){
  const l=lamps[i];
  const pattern=new RegExp(`${name}:SIMD4<Float>\\(([^)]+)\\)`);
  assert.deepEqual(core.match(pattern)[1].split(',').map(Number),[...l.position,l.range]);
}
const d=mkdtempSync(join(tmpdir(),'tailfin-airbus-coat-'));
const swift=readFileSync('native/Sources/TailfinMetal/AirbusCabinCoatMetal.swift','utf8');
const stub=String.raw`
#include <cmath>
#include <cstdio>
#include <algorithm>
using std::abs;using std::max;using std::min;using std::sqrt;
using float3=float __attribute__((ext_vector_type(3)));
float3 abs(float3 n){return {abs(n.x),abs(n.y),abs(n.z)};}
float3 max(float3 a,float3 b){return {max(a.x,b.x),max(a.y,b.y),max(a.z,b.z)};}
float dot(float3 a,float3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float3 cross(float3 a,float3 b){return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
float rsqrt(float v){return 1.f/std::sqrt(v);}
float3 normalize(float3 n){return n*rsqrt(dot(n,n));}
float clamp(float a,float lo,float hi){return std::clamp(a,lo,hi);}
float mix(float a,float b,float t){return a+(b-a)*t;}
`;
const main=String.raw`
int main() {
 float f[26];
 while (fread(f,sizeof(float),26,stdin)==26) {
   const float3 n=normalize(float3{f[0],f[1],f[2]}),v=normalize(float3{f[3],f[4],f[5]}),dx={f[9],f[10],f[11]},dy={f[12],f[13],f[14]};
   const float3 a={f[15],f[16],f[17]},b={f[18],f[19],f[20]},base={f[23],f[24],f[25]};
   const float3 cool={.407240212f,.623960392f,.930110858f},warm={1.f,.597201788f,.313988713f};
   const float r=airbusCoatRoughness(f[6],dx,dy);
   const float ca=airbusCoatDirect(n,v,a,f[7],r),cb=airbusCoatDirect(n,v,b,f[8],r);
   const auto result=airbusCoatFinish(base,cool*(ca*f[21])+warm*(cb*f[22]),f[6]==.125f?0.f:.55f,clamp(dot(n,v),0.f,1.f));
   const float out[6]={r,ca,cb,result.x,result.y,result.z};
   if(fwrite(out,sizeof(float),6,stdout)!=6)return 1;
 }
}
`;
const dot=(a,b)=>a.reduce((s,v,i)=>s+v*b[i],0),len=a=>Math.sqrt(dot(a,a)),unit=a=>a.map(x=>x/len(a)),
  sat=x=>Math.max(0,Math.min(1,x)),add=(a,b)=>a.map((x,i)=>x+b[i]),subtract=(a,b)=>a.map((x,i)=>x-b[i]);
const fresnel=t=>.04*(1-2**((-5.55473*t-6.98316)*t))+2**((-5.55473*t-6.98316)*t);
const direct=(n,v,delta,cut,r)=>{
  const distance=len(delta);if(distance<1e-6||distance>=cut)return 0;
  const l=unit(delta),nv=sat(dot(n,v)),nl=sat(dot(n,l));if(nl===0||len(add(l,v))<1e-6)return 0;
  const h=unit(add(l,v)),nh=sat(dot(n,h)),vh=sat(dot(v,h));
  const a=r**2,a2=a**2;
  const g=(x,y)=>x*Math.sqrt(a2+(1-a2)*y**2);
  const D=a2/(1-nh**2*(1-a2))**2/Math.PI;
  const V=.5/Math.max(1e-6,g(nl,nv)+g(nv,nl));
  const attenuation=sat(1-(distance/cut)**4)**2/Math.max(.01,distance**2);
  return nl*attenuation*fresnel(vh)*V*D;
};
try {
  const rows=[];
  for(let i=0;i<768;i++){
    const position=[-.34+.58*Math.cos(i*.7),1.21+.61*Math.sin(i*.51),-31.41+.86*Math.cos(i*.8)];
    const a=subtract(lamps[0].position,position),b=subtract(lamps[1].position,position);
    const n=i%9===0?unit(a):unit([Math.sin(i*.13),.6*Math.cos(i*.43),Math.sin(i*.77)]);
    const v=i%9===0?n:unit([Math.cos(i*.57),Math.cos(i*.37),.44]);
    const rough=[.14,.125,.02,.65][i%4],dx=[0,.021*(i%8),.017],dy=[.008,0,-.071*(i%3)];
    const t=sat((i%81/2-20+5)/24),day=t*t*(3-2*t);
    const vectors=i%17===0 ? [[0,0,0],[0,0,40]]:[a,b];
    rows.push([...n,...v,rough,lamps[0].range,lamps[1].range,...dx,...dy,...vectors.flat(),
      .08+.64*day,.61+.28*day,.21,.43,.38].map(Math.fround));
  }
  const cpp=join(d,'coat.cc'),exe=join(d,'coat');
  writeFileSync(cpp,stub+swift.split('"""')[1]+main);
  execFileSync('clang++',['-std=c++17','-O2','-ffp-contract=off',cpp,'-o',exe],{stdio:'inherit'});
  const got=execFileSync(exe,{input:Buffer.from(new Float32Array(rows.flat()).buffer)});
  let error=0,positive=0,zero=0;
  for(const [i,f] of rows.entries()){
    const n=unit(f.slice(0,3)),v=unit(f.slice(3,6)),rough=Math.min(1,Math.max(.045,f[6])+Math.max(...f.slice(9,15).map(Math.abs)));
    const a=direct(n,v,f.slice(15,18),f[7],rough),b=direct(n,v,f.slice(18,21),f[8],rough);
    const amount=f[6]===.125?0:.55,nv=sat(dot(n,v)),base=f.slice(23,26);
    const expected=[rough,a,b,...base.map((c,k)=>c*(1-amount*fresnel(nv))+(lamps[0].rgb[k]*a*f[21]+lamps[1].rgb[k]*b*f[22])*amount)];
    expected.forEach((want,k)=>{
      const actual=got.readFloatLE((i*6+k)*4),ratio=Math.abs(want-actual)/Math.max(1,Math.abs(want));
      error=Math.max(error,ratio);assert(ratio<.00035,`${i}/${k}: ${want} vs ${actual}`);
    });
    if(a>0||b>0)positive++;else zero++;
  }
  assert(positive>300&&zero>30);
  console.log(`${rows.length} original-r187 clearcoat evaluations: ${positive} lit, ${zero} dark cases; max scaled delta ${error}`);
  if(process.argv[2]){
    const binary='native/.build/debug/TailfinMetal';
    const input=readFileSync(process.argv[2]),length=input.readUInt32LE(12);
    const doc=JSON.parse(input.subarray(20,20+length).toString().trim()),bin=input.subarray(20+length);
    const materials=[],root=doc.nodes.findIndex(n=>n.name==='FlightDeck');
    const descend=index=>{
      const node=doc.nodes[index];
      if(node.mesh!=null)for(const part of doc.meshes[node.mesh].primitives)materials.push(doc.materials[part.material]);
      for(const child of node.children??[])descend(child);
    };
    descend(root);assert.equal(materials.length,23);
    const query=file=>JSON.parse(execFileSync(binary,['--inspect-airframe-data-maps',file,'0','standard']));
    const expect=['Lamps','Red','Porcelain','Titanium'];
    const check=(all,coats)=>{
      assert.equal(all.length,104);
      assert(all.filter(s=>s.airbusGroup!==2).every(s=>!s.airbusClearcoat&&s.airbusCoating===0));
      const deck=all.filter(s=>s.airbusGroup===2);
      assert.deepEqual(materials.filter((_,i)=>!!deck[i].airbusClearcoat).map(m=>m.name),coats);
      assert.deepEqual(materials.filter((_,i)=>deck[i].airbusCoating>0).map(m=>m.name).sort(),[...roles].sort());
      deck.forEach((s,i)=>{if(s.airbusClearcoat){
        const actual=materials[i].extensions.KHR_materials_clearcoat;
        assert.equal(Math.fround(s.airbusClearcoat[0]),actual.clearcoatFactor);
        assert.equal(Math.fround(s.airbusClearcoat[1]),actual.clearcoatRoughnessFactor);
      }});
      return all;
    };
    check(query(process.argv[2]),expect);
    const mutated=join(d,'candidate.glb');
    function mutation(edit){
      const next=structuredClone(doc);edit(next);
      const json=Buffer.from(JSON.stringify(next));
      const pad=Buffer.alloc((4-json.length%4)%4,32),head=Buffer.from(input.subarray(0,20));
      head.writeUInt32LE(json.length+pad.length,12);head.writeUInt32LE(20+json.length+pad.length+bin.length,8);
      writeFileSync(mutated,Buffer.concat([head,json,pad,bin]));
    }
    const change=(doc,mutate)=>mutate(doc.materials.find(m=>m.name==='Lamps').extensions.KHR_materials_clearcoat);
    for(const texture of ['clearcoatTexture','clearcoatRoughnessTexture','clearcoatNormalTexture']){
      mutation(d=>change(d,coat=>{coat[texture]={index:0};}));
      check(query(mutated),expect.slice(1));
    }
    mutation(d=>change(d,coat=>{coat.clearcoatFactor=1.01;}));
    assert.notEqual(spawnSync(binary,['--inspect-airframe-data-maps',mutated,'0','standard']).status,0);
    mutation(d=>change(d,coat=>{coat.clearcoatRoughnessFactor=-.01;}));
    assert.notEqual(spawnSync(binary,['--inspect-airframe-data-maps',mutated,'0','standard']).status,0);
    if(process.argv[3])assert(query(process.argv[3]).every(s=>!s.airbusClearcoat&&s.airbusCoating===0));
    console.log('Actual local A350 GLB: four original scalar coat slots, five source coatings in one mesh, image-map fallback and out-of-range rejection. No asset distributed.');
  }
} finally {rmSync(d,{recursive:true,force:true});}
