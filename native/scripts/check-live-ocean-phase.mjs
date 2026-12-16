// Executes native composed Mercator bases and literal emitted MSL receiver
// math. The pinned source gravity waves are evaluated as a numeric control.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const root=fileURLToPath(new URL('../../',import.meta.url));
const native=join(root,'native'),build=resolve(process.argv[2]??join(native,'.build','debug'));
const swift=join(native,'Sources','TailfinMetal','LiveOceanPhaseMetal.swift');
const source=readFileSync(swift,'utf8');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const fromGit=path=>execFileSync('git',['show',pin+':'+path],{cwd:root,encoding:'utf8'});
const terrain=fromGit('src/world/terrain-world.ts'),ocean=fromGit('src/world/terrain/ocean-shader.ts');
const trace=terrain.match(/shaderUniforms\.uOceanOffset\.value\.x \+= delta\.shiftX;\s*shaderUniforms\.uOceanOffset\.value\.y \+= delta\.shiftZ;/)?.[0];
assert(trace && terrain.includes('shaderUniforms.uOceanOffset.value.set(0, 0)') &&
  ocean.includes('const xz = position.xz.add(u.uOceanOffset)'));
const stockShift=new Function('before','delta',`const shaderUniforms={uOceanOffset:{value:before}};${trace};return before;`);
const stock=stockShift({x:0,y:0},{shiftX:31000,shiftZ:-33000});
assert.deepEqual(stock,{x:31000,y:-33000});
const wave=JSON.parse(ocean.match(/const WAVES = (\[[\s\S]+?\]) as const;/)[1].replace(/,\s*\]/g,']'));
const dir=wave.map(([lambda,a])=>[2*Math.PI/lambda*Math.cos(a),2*Math.PI/lambda*Math.sin(a)]);
const temp=mkdtempSync(join(tmpdir(),'tailfin-local-ocean-phase-'));
try{
 const main=join(temp,'main.swift'),program=join(temp,'admit'),cpp=join(temp,'phase.cpp'),emit=join(temp,'phase');
 writeFileSync(main,`
import Foundation
import TailfinCore
var cases=[[Double]](), shifts=0
for latitude in [-66.0,-30.0,0.0,46.0,67.98178,80.0] {
  for lon in [12.90236,179.993,-179.993] {
    for sign in [-1.0,1.0] {
      let old=GeoAnchor(latitude:latitude,longitude:lon)!
      let a=old.rebase(at:SIMD2(32_000*sign,17_905*sign))!
      let b=a.anchor.rebase(at:SIMD2(36_012*sign,-13_299*sign))!
      var basis=TerrainRenderBasis()
      for r in [a,b] {
        basis.shift(r);shifts+=1
        let uniform=LiveOceanPhaseMetal.uniforms(basis)
        precondition(uniform.w==1)
        for i in -5...5 { for j in -4...4 {
          let shift=SIMD2(Double(i)*686.43,Double(j)*517.19)
          let original=basis.source(shift)
          for oldFootprint in [0.02,0.91,16.2,78.0] {
            let view=SIMD2<Float>(shift),size=Float(oldFootprint*basis.scale)
            cases.append([Double(view.x),Double(view.y),Double(size),Double(uniform.x),Double(uniform.y),
              Double(uniform.z),Double(uniform.w),original.x,original.y,oldFootprint])
          }
        }}
      }
    }
  }
}
precondition(shifts==72 && LiveOceanPhaseMetal.uniforms(nil)==SIMD4(0,0,1,0))
for h in [true,false] {for p in [true,false] {for r in [true,false] {for w in [true,false] {for a in [true,false] {
  precondition(LiveOceanPhaseMetal.admits(hdr:h,paired:p,rebased:r,localOcean:w,apron:a)==(h&&p&&r&&w && !a))
}}}}}
FileHandle.standardOutput.write(try JSONEncoder().encode(cases))
`);
 const objects=join(build,'TailfinCore.build');
 execFileSync('swiftc',['-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
  '-o',program,swift,main,...readdirSync(objects).filter(x=>x.endsWith('.swift.o')).map(x=>join(objects,x))]);
 const shader=source.match(/float3 liveOceanReceiver\([^]*?\n    \}/)[0];
 writeFileSync(cpp,`
#include <algorithm>
#include <iostream>
#include <iomanip>
using std::max;
struct float2 {float x,y;};
struct float3 {float x,y,z;};
struct float4 {float x,y,z,w;float2 xy;};
float2 operator*(float2 a,float b){return {a.x*b,a.y*b};}
float2 operator+(float2 a,float2 b){return {a.x+b.x,a.y+b.y};}
${shader}
int main(){float a,b,f,x,y,z,w;std::cout<<std::setprecision(9);
 while(std::cin>>a>>b>>f>>x>>y>>z>>w){
 const auto p=liveOceanReceiver(float2{a,b},f,float4{x,y,z,w,{x,y}});
 std::cout<<p.x<<' '<<p.y<<' '<<p.z<<'\\n';
 }}
`);
 execFileSync(process.env.CXX??'c++',['-std=c++20','-O2','-ffp-contract=off',cpp,'-o',emit]);
 const rows=JSON.parse(execFileSync(program,{encoding:'utf8',maxBuffer:25_000_000}));
 const controls=[[7,18,.25,30001,40001,1.1,0,7,18,.25],[9,31,.4,0,0,1,1,9,31,.4]];
 rows.push(...controls);
 const actual=execFileSync(emit,{input:rows.map(row=>row.slice(0,7).join(' ')).join('\n'),
  encoding:'utf8',maxBuffer:25_000_000}).trim().split('\n').map(l=>l.split(' ').map(Number));
 assert(rows.length===actual.length && rows.length===28_514);
 let metres=0,phase=0,footprint=0,oldGap=0;
 const wrap=p=>Math.abs(Math.atan2(Math.sin(p),Math.cos(p)));
 for(const [i,row] of rows.entries()){
  const [x,y,s]=actual[i],s0=row[9];
  const delta=[x-row[7],y-row[8]],legacy=[row[0]-row[7],row[1]-row[8]];
  metres=Math.max(metres,Math.hypot(...delta));
  footprint=Math.max(footprint,Math.abs(s-s0));
  oldGap=Math.max(oldGap,Math.hypot(...legacy));
  for(const [a,b] of dir) phase=Math.max(phase,wrap(a*delta[0]+b*delta[1]));
 }
 assert(metres<.012 && footprint<1.3e-5 && phase<.007 && oldGap>60_000);
 console.log(JSON.stringify({rendered:false,rebases:72,sourceWaterControls:rows.length,sourceMetres:metres,
   sourcePhaseRadianMax:phase,footprintMetres:footprint,unadjustedCoordinateJumpMetres:oldGap}));
}finally{rmSync(temp,{recursive:true,force:true});}
