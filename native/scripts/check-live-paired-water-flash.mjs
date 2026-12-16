// Compare the source local surface flash (not volumetric light) with the
// emitted MSL arithmetic. No external data, scene authority or GPU is involved.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

const root=fileURLToPath(new URL('../../',import.meta.url)),pin='522c6550e0181cd64bef41434d4a724f6037a105';
const original=p=>execFileSync('git',['show',pin+':'+p],{cwd:root,encoding:'utf8'});
const terrain=original('src/world/terrain/terrain-shader.ts');
const water=original('src/world/terrain/ocean-shader.ts');
assert.match(terrain,/flashDelta = wp.sub\(params.uniforms.uLightningPos\);\s*const flash = uLightningFlash.div\(\s*dot\(flashDelta, flashDelta\)\s*\.mul\(1 \/ 40_000_000\)\s*\.add\(1\)/);
assert.match(water,/color\('#b6d6ff'\).mul\(flash\).mul\(fresnel.mul\(0.65\).add\(0.04\)\)/);
const native=join(root,'native','Sources','TailfinMetal');
const path=join(native,'LivePairedWaterFlashMetal.swift');
const msl=readFileSync(path,'utf8').match(/float3 liveWaterFlashTint\([^]*?\n    \}/)[0].replace('flash.xyz','float3(flash.x,flash.y,flash.z)');
const scene=readFileSync(join(native,'main.swift'),'utf8');
assert.match(scene,/case "--ocean-lightning" where !livePairedWaterFlash/);
assert.match(scene,/LivePairedWaterFlashMetal.admits\(classifiedPair:admittedPairedWater,storm:stormVisual\)/);
assert.match(scene,/if livePairedWaterFlash,palette != nil \{\s*let intensity=electrical && !reducedFlashes && lightningCell != nil \? thunder.state.intensity:0/);
assert.match(scene,/encoder.setFragmentBytes\(&sourceFlash,length:MemoryLayout<SIMD4<Float>>.stride,index:21\)/);
assert.match(scene,/if\(wet>\.001f && p.ocean.y>\.5f && liveWaterFlash.w>0.f\) \{\s*litWater\+=liveWaterFlashTint\(s.world,water.fresnel,liveWaterFlash\);\s*\}/);
assert.match(scene,/mix\(land,litWater,mask\)/);
const tmp=mkdtempSync(join(tmpdir(),'tailfin-live-water-flash-'));
try{
  const swift=join(tmp,'main.swift'),admit=join(tmp,'admit');
  writeFileSync(swift,`
for p in [false,true] {for s in [false,true] {
    precondition(LivePairedWaterFlashMetal.admits(classifiedPair:p,storm:s)==(p&&s))
}}
print("4")
`);
  execFileSync('swiftc',[path,swift,'-o',admit]);
  assert.equal(execFileSync(admit,{encoding:'utf8'}).trim(),'4');
  const cpp=join(tmp,'test.cpp'),app=join(tmp,'test');
  writeFileSync(cpp,`
#include <cmath>
#include <iomanip>
#include <iostream>
struct float3 {float x,y,z;};
struct float4 {float x,y,z,w;};
float3 operator-(float3 l,float3 r){return {l.x-r.x,l.y-r.y,l.z-r.z};}
float3 operator*(float3 l,float t){return {l.x*t,l.y*t,l.z*t};}
float3 operator/(float3 l,float t){return {l.x/t,l.y/t,l.z/t};}
float dot(float3 l,float3 r){return l.x*r.x+l.y*r.y+l.z*r.z;}
float3 oceanSRGB(float3 c){
 auto s=[](float v){return v<=.04045f?v/12.92f:std::pow((v+.055f)/1.055f,2.4f);};
 return {s(c.x),s(c.y),s(c.z)};
}
${msl}
int main(){
  std::cout<<std::setprecision(10);
  float3 p;float4 flash;float r;
  while(std::cin>>p.x>>p.y>>p.z>>r>>flash.x>>flash.y>>flash.z>>flash.w){
    auto c=liveWaterFlashTint(p,r,flash);
    std::cout<<c.x<<' '<<c.y<<' '<<c.z<<'\\n';
  }
}
`);
  execFileSync(process.env.CXX??'c++',['-std=c++20','-O2',cpp,'-o',app]);
  const rows=[];
  for(const x of [-50000,-3200,-20,0,700,6400])for(const y of [-130,0,250,1800])for(const z of [-2500,-100,0,400,26000])
  for(const reflect of [0,.02,.33,.62,1])for(const intensity of [0,.025,.32,1]){
    rows.push([x,y,z,reflect,1000,1300,1200,intensity]);
  }
  const actual=execFileSync(app,{input:rows.map(r=>r.join(' ')).join('\n'),encoding:'utf8',maxBuffer:2*1024*1024})
    .trim().split('\n').map(r=>r.split(' ').map(Number));
  const decode=x=>((x/255+.055)/1.055)**2.4;
  const color=[182,214,255].map(decode);
  let max=0;
  assert.equal(actual.length,rows.length);
  for(let i=0;i<rows.length;i++){
    const [x,y,z,r,a,b,c,light]=rows[i];
    const strength=light/(1+((x-a)**2+(y-b)**2+(z-c)**2)/40000000)*(.65*r+.04);
    actual[i].forEach((v,j)=>{
      if(light===0)assert.equal(v,0);
      max=Math.max(max,Math.abs(v-color[j]*strength));
    });
  }
  assert(max<=2e-7);
  console.log(`4 launch scopes; ${rows.length} original flash cases / ${rows.length*3} RGB values, max ${max.toExponential(3)}; zero intensity exactly zero and reduced-flash host gate intact. Not GPU evidence.`);
}finally{rmSync(tmp,{recursive:true,force:true});}
