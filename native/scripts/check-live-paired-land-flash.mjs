import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const dir='native/Sources/TailfinMetal/';
const app=readFileSync(dir+'main.swift','utf8');
const binding=readFileSync(dir+'LivePairedLandFlashMetal.swift','utf8');
const terrain=readFileSync(dir+'TerrainBiomeMetal.swift','utf8');
const source=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/world/terrain/terrain-shader.ts'],{encoding:'utf8'});
assert.match(binding,/PAIRED_LAND_FLASH_ARGS ,constant float4 &pairedLandFlash \[\[buffer\(22\)\]\]/);
assert.match(binding,/PAIRED_LAND_FLASH_VALUE float4\(0\)/);
assert.match(app,/LivePairedLandFlashMetal.admits\(admittedLand:livePairedLand,storm:stormVisual\)/);
assert.match(app,/if livePairedLandFlash,palette != nil \{\s*var flash=LivePairedLandFlashMetal.state\(electrical:electrical,reduced:reducedFlashes,\s*center:lightningCell\?\.center,intensity:thunder.state.intensity\)\s*encoder.setFragmentBytes\(&flash,length:MemoryLayout<SIMD4<Float>>.stride,index:22\)/);
assert.match(app,/const TerrainBiomeUniform pairedPalette=\{p.waterSun,p.waterSky,p.waterHorizon,PAIRED_LAND_FLASH_VALUE,float4\(0\)\}/);
assert.match(app,/land=mix\(land,litLand,livePairedLandWeight\(groundHeight,previousDry,noPositiveWater>=\.9999f,p\.surface.y\)\)/);
assert.match(terrain,/return \(diffuse\+ambient\+spec\*u.sun.xyz\*shadow\+flash\)\*mix\(1.f,micro,.78f\)/);
const actual=terrain.match(/float3 delta=p-u\.flash\.xyz;\s*float3 flash=albedo[^;]+;/)[0];
const pinned=source.slice(source.indexOf('    const flashDelta = wp.sub('),source.indexOf('    const litColor = directDiffuse'));
assert.match(pinned,/const lightning = albedo/);
const original=new Function('p','cell','amplitude','albedoRGB','slope',`
  class N {
    constructor(v){this.v=v}
    zip(b,f){b=b instanceof N?b.v:b;return new N(Array.isArray(this.v)?this.v.map((x,i)=>f(x,Array.isArray(b)?b[i]:b)):f(this.v,b))}
    sub(b){return this.zip(b,(a,b)=>a-b)} mul(b){return this.zip(b,(a,b)=>a*b)} div(b){return this.zip(b,(a,b)=>a/b)} add(b){return this.zip(b,(a,b)=>a+b)}
  }
  const wp=new N(p),params={uniforms:{uLightningPos:new N(cell)}},uLightningFlash=new N(amplitude),albedo=new N(albedoRGB),slopeUp=new N(slope);
  const float=x=>new N(x),dot=(a,b)=>new N(a.v.reduce((s,x,i)=>s+x*b.v[i],0));
  const srgb=x=>x<=.04045?x/12.92:((x+.055)/1.055)**2.4;
  const color=s=>new N([1,3,5].map(i=>srgb(parseInt(s.slice(i,i+2),16)/255)));
  ${pinned}return lightning.v;
`);
const tmp=mkdtempSync(join(tmpdir(),'tailfin-paired-land-flash-'));
try {
  const swift=join(tmp,'main.swift'),replay=join(tmp,'scope');
  writeFileSync(swift,`
for e in [false,true] {for r in [false,true] {for there in [false,true] {
    for center in [SIMD3(1000.0,2800.0,-1000.0),SIMD3(Double.nan,0,0),SIMD3(Double.greatestFiniteMagnitude,1,1)] {
        for x in [0.0,0.25,1.0,3.0,Double.infinity,Double.nan,-0.03] {
            let value=LivePairedLandFlashMetal.state(electrical:e,reduced:r,center:there ? center:nil,intensity:x)
            let admitted=e && !r && there && center.x==1000 && x.isFinite && x>0
            precondition(value==(admitted ? SIMD4(1000,2800,-1000,Float(x)):.zero))
        }
    }
}}}
for land in [false,true] {for storm in [false,true] {
    precondition(LivePairedLandFlashMetal.admits(admittedLand:land,storm:storm)==(land && storm))
}}
`);
  execFileSync('swiftc',[dir+'LivePairedLandFlashMetal.swift',swift,'-o',replay]);execFileSync(replay);
  const cpp=join(tmp,'probe.cpp'),bin=join(tmp,'probe');
  writeFileSync(cpp,`#include<cmath>
#include<iostream>
#include<iomanip>
struct float3{float x,y,z;};struct float4{float3 xyz;float w;};struct U{float4 flash;};
float3 operator-(float3 a,float3 b){return{a.x-b.x,a.y-b.y,a.z-b.z};}
float3 operator*(float3 a,float3 b){return{a.x*b.x,a.y*b.y,a.z*b.z};}
float3 operator*(float3 a,float b){return{a.x*b,a.y*b,a.z*b};}
float dot(float3 a,float3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float srgb(float x){return x<=.04045f?x/12.92f:std::pow((x+.055f)/1.055f,2.4f);}
float3 tbColor(unsigned rgb){return{srgb(((rgb>>16)&255)/255.f),srgb(((rgb>>8)&255)/255.f),srgb((rgb&255)/255.f)};}
int main(){std::cout<<std::setprecision(10);float3 p,albedo;float slope;U u;
  while(std::cin>>p.x>>p.y>>p.z>>u.flash.xyz.x>>u.flash.xyz.y>>u.flash.xyz.z>>u.flash.w>>albedo.x>>albedo.y>>albedo.z>>slope){
    ${actual}
    std::cout<<flash.x<<' '<<flash.y<<' '<<flash.z<<'\\n';
  }
}
`);
  execFileSync(process.env.CXX||'c++',['-O2','-std=c++17','-ffp-contract=off',cpp,'-o',bin]);
  const rows=[];
  for(const xyz of [[-830,600,7130],[1000,2800,-1000],[0,-90,9],[250000,73,-120000]])
    for(const cell of [[1000,2800,-1000],[9220,7300,3100],[0,0,0]])for(const energy of [0,.12,.7,1.5])
      for(const albedo of [[.03,.1,.31],[.29,.04,.19],[.92,.94,.98]])for(const slope of [0,.18,.5,.91,1])
        rows.push({xyz,cell,energy,albedo,slope});
  const coded=execFileSync(bin,{input:rows.map(r=>[...r.xyz,...r.cell,r.energy,...r.albedo,r.slope].join(' ')).join('\n'),encoding:'utf8'}).trim().split('\n');
  let max=0;assert.equal(coded.length,rows.length);
  rows.forEach((r,i)=>{
    const want=original(r.xyz,r.cell,r.energy,r.albedo,r.slope),actual=coded[i].split(' ').map(Number);
    actual.forEach((x,j)=>max=Math.max(max,Math.abs(x-want[j])));
    if(r.energy===0)assert.deepEqual(actual,[0,0,0]);
  });
  assert.ok(max<1e-6,max);
  console.log(`${rows.length} actual MSL land-flash math cases vs executed original, max channel delta ${max}. 168 host state/4 admission cases include no cell, weather off, invalid values and reduced flashes. No Apple output.`);
} finally {rmSync(tmp,{recursive:true,force:true});}
