// Differential source probe. It does not create or imitate a browser/Metal render.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const repo=fileURLToPath(new URL('../..',import.meta.url));
const read=p=>readFileSync(join(repo,p),'utf8');
const pinned=p=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:'+p],{cwd:repo,encoding:'utf8'});
const rig=pinned('src/atmosphere/atmosphere-rig.ts');
const app=pinned('src/app/create-flight.ts');
assert.match(app,/renderer\.toneMapping = THREE\.ACESFilmicToneMapping/);
assert.match(app,/renderOutput\(\s*vec4\(cloudTex\.rgb\.add\(bloomPass\.rgb\), 1\)/);
const expression=rig.match(/renderer\.toneMappingExposure =\s*([^;]+);/)?.[1];
assert(expression);
const referenceExposure=new Function('interior','localInCloud','input','uniforms','THREE',
  'const ceilingCompensation = uniforms.uSkyCover.value * THREE.MathUtils.smoothstep(input.sunElevation, -5, 11); return '+expression);
const THREE={MathUtils:{smoothstep:(v,low,high)=>{
  const t=Math.max(0,Math.min(1,(v-low)/(high-low))); return t*t*(3-2*t);
}}};

const shader=read('native/Sources/TailfinMetal/FlightDisplayMetal.swift').match(/"""\n([^]*?)\n"""/)?.[1];
assert(shader);
const shim=`
#include <iostream>
#include <iomanip>
#include <cmath>
#include <algorithm>
struct float3 {
    float x,y,z;
    float3(float a):x(a),y(a),z(a){}
    float3(float a,float b,float c):x(a),y(b),z(c){}
};
#define VOP(OP) float3 operator OP (float3 a,float3 b){return {a.x OP b.x,a.y OP b.y,a.z OP b.z};}
VOP(+) VOP(-) VOP(*) VOP(/)
float3 operator<=(float3 a,float3 b){return {float(a.x<=b.x),float(a.y<=b.y),float(a.z<=b.z)};}
float3 pow(float3 a,float3 b){return {std::pow(a.x,b.x),std::pow(a.y,b.y),std::pow(a.z,b.z)};}
float3 clamp(float3 a,float lo,float hi){return {std::clamp(a.x,lo,hi),std::clamp(a.y,lo,hi),std::clamp(a.z,lo,hi)};}
float3 select(float3 a,float3 b,float3 m){return {m.x?b.x:a.x,m.y?b.y:a.y,m.z?b.z:a.z};}
`;
const exposureCases=[];
for(const sun of [-35,-11,-10.999,-9,-5,-4,-0.5,4,8,11,14,45])
  for(const local of [0,0.05,0.34,0.68,0.96,1])
    for(const cover of [0,0.03,0.36,0.67,0.98,1])
      for(const cockpit of [false,true]) exposureCases.push([sun,local,cover,cockpit]);

// Independent row-matrix evaluation of Three.js r187 ToneMappingFunctions.js.
// TSLCore.ConvertType passes scalar args to getValueFromType, which makes
// Matrix3 in row-major order. NodeBuilder emits its column-major elements.
const input=[[.59719,.35458,.04823],[.076,.90834,.01566],[.0284,.13383,.83777]];
const output=[[1.60475,-.53108,-.07367],[-.10208,1.10813,-.00605],[-.00327,-.07276,1.07602]];
const vecmult=(m,v)=>m.map(row=>row.reduce((dot,c,i)=>dot+c*v[i],0));
const oetf=(v,p=.41666)=>v<=.0031308?12.92*v:1.055*Math.pow(v,p)-.055;
function original(rgb,e){
  const aces=vecmult(input,rgb.map(x=>x*e/.6)).map(x=>(x*x+.0245786*x-.000090537)/(.983729*x*x+.432951*x+.238081));
  return vecmult(output,aces).map(x=>oetf(Math.max(0,Math.min(1,x))));
}
const rgbValues=[0,.001,.00313,.015,.076,.18,.35,.6,1,1.55,2.2,4];
const colors=[];
for(const r of rgbValues)for(const g of rgbValues)for(const b of rgbValues)for(const e of [1,1.15,1.37,1.68,2.18])
  colors.push([r,g,b,e]);

const temporary=mkdtempSync(join(tmpdir(),'tailfin-display-'));
try {
  const swiftMain=join(temporary,'main.swift');
  const swiftBinary=join(temporary,'exposure');
  writeFileSync(swiftMain,`
for sun in [-35.0,-11,-10.999,-9,-5,-4,-0.5,4,8,11,14,45] {
  for cloud in [0.0,0.05,0.34,0.68,0.96,1] {
    for cover in [0.0,0.03,0.36,0.67,0.98,1] {
      for cockpit in [false,true] {
        print(FlightDisplayTransform.originalBrowser.exposure(sunElevation:sun,cameraInCloud:cloud,skyCover:cover,cockpit:cockpit)!)
      }
    }
  }
}
precondition(FlightDisplayTransform.nativeLinear.exposure(sunElevation:14,cameraInCloud:0,skyCover:0,cockpit:false)==nil)
precondition(FlightDisplayTransform.originalBrowser.exposure(sunElevation:.infinity,cameraInCloud:0,skyCover:0,cockpit:false)==nil)
precondition(FlightDisplayTransform.originalBrowser.exposure(sunElevation:14,cameraInCloud:-0.001,skyCover:0,cockpit:false)==nil)
`);
  execFileSync('swiftc',['-O',join(repo,'native/Sources/TailfinCore/FlightDisplayTransform.swift'),swiftMain,'-o',swiftBinary]);
  const exposures=execFileSync(swiftBinary,{encoding:'utf8'}).trim().split('\n').map(Number);
  assert.equal(exposures.length,exposureCases.length);
  let maxExposure=0;
  for(let i=0;i<exposures.length;i++){
    const [sun,local,cover,cockpit]=exposureCases[i];
    const expect=referenceExposure(cockpit,local,{sunElevation:sun},{uSkyCover:{value:cover}},THREE);
    maxExposure=Math.max(maxExposure,Math.abs(exposures[i]-expect));
  }
  assert(maxExposure<1e-12);
  const cpp=join(temporary,'display.cpp'), executable=join(temporary,'display');
  writeFileSync(cpp,shim+shader+`
int main(){
  std::cout << std::setprecision(10);
  float r,g,b,e;
  while(std::cin >> r >> g >> b >> e){
    auto p=tailfinOriginalDisplay({r,g,b}, e);
    std::cout << p.x << ' ' << p.y << ' ' << p.z << '\\n';
  }
}
`);
  execFileSync(process.env.CXX||'c++',['-std=c++17','-O2','-ffp-contract=off',cpp,'-o',executable]);
  const rows=execFileSync(executable,{input:colors.map(r=>r.join(' ')).join('\n'),encoding:'utf8',maxBuffer:2_000_000})
    .trim().split('\n').map(s=>s.split(' ').map(Number));
  assert.equal(rows.length,colors.length);
  let maxDisplay=0,codeDifferences=0;
  for(let i=0;i<rows.length;i++){
    const expected=original(colors[i].slice(0,3),colors[i][3]);
    rows[i].forEach((v,c)=>{
      maxDisplay=Math.max(maxDisplay,Math.abs(v-expected[c]));
      codeDifferences+=Math.round(v*255)!==Math.round(expected[c]*255);
    });
  }
  for(const e of [1,1.15,1.68,2.18]){
    const p=rows[colors.findIndex(c=>c[0]===.18&&c[1]===.18&&c[2]===.18&&c[3]===e)];
    assert(Math.max(...p)-Math.min(...p)<1e-5,'Neutral gray cannot acquire a tint.');
  }
  assert(maxDisplay<2e-6 && codeDifferences<=1);
  console.log(`${exposures.length} atmosphere exposure rows, max error ${maxExposure}; ${rows.length*3} display components, max error ${maxDisplay}; ${codeDifferences} nearest-byte rounding divergences.`);
  for(const [label,color] of [['neutral gray',[.18,.18,.18]],['synthetic sky radiance',[.09,.22,.53]],['synthetic warm cloud highlight',[1.55,1.1,.6]]]){
    const old=color.map(v=>Math.round(255*oetf(Math.min(1,v),1/2.4)));
    const next=original(color,1).map(v=>Math.round(255*v));
    console.log(label+': native clamp '+old.join('/')+'; original transfer '+next.join('/')+' (reference math only, same linear input).');
  }
} finally {
  rmSync(temporary,{recursive:true,force:true});
}
