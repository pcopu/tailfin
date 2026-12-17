// Exact cloud light choice, moon color, and daytime control against pinned source.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
const native=fileURLToPath(new URL('../',import.meta.url)),root=join(native,'..');
const ref='522c6550e0181cd64bef41434d4a724f6037a105';
const git=file=>execFileSync('git',['show',ref+':'+file],{cwd:root,encoding:'utf8'});
const read=file=>readFileSync(join(native,'Sources','TailfinMetal',file+'.swift'),'utf8');
const rig=git('src/atmosphere/atmosphere-rig.ts');
const start=rig.indexOf('    const moonlight ='),end=rig.indexOf('    sunLight.position',start);
assert(start>=0&&end>start);
const celestial=git('src/config/celestial.ts');
const moon=celestial.match(/MOON_DIRECTION = new Vector3\(([^)]+)\)\.normalize\(\)/)[1].split(',').map(Number);
const unit=v=>{const n=Math.sqrt(v.reduce((s,x)=>s+x*x,0));return v.map(x=>x/n);};
const smoothstep=(v,a,b)=>{const x=Math.max(0,Math.min(1,(v-a)/(b-a)));return x*x*(3-2*x);};
const runOriginal=new Function('THREE','MOON_DIRECTION','input','sunDirection','palette',[
 'const out={}; class Channel {copy(v){this.rgb=v.slice();out.color=this.rgb;return this;}setRGB(...x){return this.copy(x);}multiplyScalar(s){return this.copy(this.rgb.map(x=>x*s));}}',
 'const uniforms={uLightColor:{value:new Channel()},uLightDir:{value:{copy:v=>out.direction=v.slice()}}};',
 rig.slice(start,end), 'return {...out,moonlight};'
].join('\n'));
const marcher=git('src/atmosphere/cloud-raymarch-shader.ts');
assert.match(marcher,/const cosTheta = dot\(rdWorld, u\.uLightDir\)/);
assert.match(marcher,/const directSun = u\.uLightColor\s+\.mul\(smoothstep\(float\(-0\.075\), float\(0\.055\), u\.uLightDir\.y\)\)/);
const sky=git('src/atmosphere/cloud-shafts.ts');assert.match(sky,/dot\(rd, u\.uSunDir\)/);
const nativeRaw=read('CloudRawMetal'),startRaw=nativeRaw.indexOf('float3 tailfinVolumeLightDir('),endRaw=nativeRaw.indexOf('float3 tailfinRawView(');
assert(startRaw>=0&&endRaw>startRaw);
const exact=nativeRaw.slice(startRaw,endRaw).replaceAll('constant ','');
const select=nativeRaw.match(/\s+const float3 direct=tailfinVolumeLightColor\(u\)\*smoothstep\(-0\.075f,0\.055f,key\.y\);/)[0];
assert.match(nativeRaw,/cosine=dot\(ray,key\)/);
assert.match(nativeRaw,/const float3 amber=u\.solarColor.xyz/);
assert.match(nativeRaw,/const float cosine=dot\(dir,u\.sun.xyz\)/);
assert.match(nativeRaw,/const float3 entry=p\+float3\(key.x\*tLight,lift,key.z\*tLight\)/);
assert.match(read('CloudScenePipeline'),/let volumeDirection=sourceKey\?\.direction \?\? sun/);
assert.match(read('CloudScenePipeline'),/shape:shape, sun:volumeDirection/);
assert.match(read('CloudScenePipeline'),/weather:weather,volumeKey:sourceKey/);
assert.match(read('CloudScenePipeline'),/caches:baked,volumeKey:baked\.volumeKey/);
assert.match(read('CloudGraphInputs'),/volumeLightDirection:volumeKey\.map \{vec\(\$0\.direction,1\)\} \?\? \.zero/);
const cpp=[
 '#include <iostream>','#include <iomanip>','#include <algorithm>',
 'struct float3 {float x,y,z;}; struct float4 {float3 xyz;float w;};',
 'struct TailfinRawUniforms {float4 sun,solarColor,volumeLightDirection,volumeLightColor;};',
 'float3 operator*(float3 a,float s){return {a.x*s,a.y*s,a.z*s};}',
 'float smoothstep(float a,float b,float x){const float t=std::clamp((x-a)/(b-a),0.f,1.f);return t*t*(3.f-2.f*t);}',
 exact,
 'int main(){TailfinRawUniforms u={};auto pull=[](float3& a){return bool(std::cin>>a.x>>a.y>>a.z);};',
 'std::cout<<std::setprecision(9);while(pull(u.sun.xyz)&&pull(u.solarColor.xyz)&&std::cin>>u.volumeLightDirection.w&&pull(u.volumeLightDirection.xyz)&&pull(u.volumeLightColor.xyz)){',
 'const float3 key=tailfinVolumeLightDir(u);',select,
 'std::cout<<key.x<<" "<<key.y<<" "<<key.z<<" "<<direct.x<<" "<<direct.y<<" "<<direct.z<<"\\n";}}'
].join('\n');
const build=resolve(process.argv[2]??join(native,'.build','debug')), objects=join(build,'TailfinCore.build');
const temp=mkdtempSync(join(tmpdir(),'tailfin-cloud-key-'));
try {
 const swift=join(temp,'policy'),cc=join(temp,'light.cpp'),c=join(temp,'light');
 execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
  '-o',swift,join(native,'scripts','cloud-volume-key-fixture.swift'),
  ...readdirSync(objects).filter(x=>x.endsWith('.swift.o')).map(x=>join(objects,x))],{stdio:'inherit'});
 const rows=JSON.parse(execFileSync(swift,[],{encoding:'utf8',maxBuffer:2*1024*1024}));
 writeFileSync(cc,cpp);execFileSync(process.env.CXX??'c++',['-std=c++17','-O2',cc,'-o',c]);
 const palette=[.55,.34,.23],zero=[0,0,0];
 let eHost=0,eStage=0,night=0,oldConservation=0;
 const expectations=[];
 const input=rows.map(row=>{
   const expected=runOriginal({MathUtils:{smoothstep}},unit(moon),{sunElevation:row.elevation},row.sun,{sunColor:palette});
   const inMoon=expected.moonlight>0;
   assert.equal(row.direction!==undefined,inMoon);
   if(inMoon) {
    night++;
    [row.moonlight,...row.direction,...row.color].forEach((x,i)=>{
      eHost=Math.max(eHost,Math.abs(x-[expected.moonlight,...expected.direction,...expected.color][i]));
    });
   } else oldConservation++;
   const direct=smoothstep(expected.direction[1],-.075,.055);
   expectations.push([...expected.direction,...expected.color.map(x=>x*direct)]);
   return [...row.sun,...palette,inMoon?1:0,...(row.direction??zero),...(row.color??zero)].join(' ');
 }).join('\n')+'\n';
 const actual=execFileSync(c,[],{input,encoding:'utf8',maxBuffer:2*1024*1024}).trim().split('\n');
 assert.equal(actual.length,expectations.length);
 actual.forEach((line,i)=>line.split(' ').map(Number).forEach((x,j)=>{
  assert(Number.isFinite(x));eStage=Math.max(eStage,Math.abs(x-expectations[i][j]));
 }));
 assert(eHost<1e-15&&eStage<1e-6&&night>1000&&oldConservation>1000);
 console.log(JSON.stringify({rendered:false,sourceCases:rows.length,colorAndKeyChannels:rows.length*6,night,solarControl:oldConservation,
                         maxHostError:eHost,maxFloatStageError:eStage,admissionCombinations:16,cacheTransitions:3}));
} finally {rmSync(temp,{recursive:true,force:true});}
