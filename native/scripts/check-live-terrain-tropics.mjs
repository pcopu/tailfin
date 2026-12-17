import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const source=path=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:'+path],{encoding:'utf8'});
const land='native/Sources/TailfinMetal/';
const world=source('src/world/terrain-world.ts');
const imagery=source('src/world/terrain/terrain-imagery.ts');
const atmosphere=source('src/atmosphere/atmosphere-system.ts');
const directSource=atmosphere.match(/surfaceSun\s*\.copy\(palette.sunColor\)\s*\.multiplyScalar\(\s*(THREE\.MathUtils\.smoothstep\(input.sunElevation, -0\.5, 3\) \* currentStyle.sunIntensityScale),/)[1];
const incidentSun=new Function('THREE','input','currentStyle','return '+directSource);
const styles=[...source('src/config/weather.presets.ts').matchAll(/sunVisibility: ([0-9.]+),[\s\S]*?sunIntensityScale: ([0-9.]+),/g)].map(m=>[+m[1],+m[2]]);
assert.equal(styles.length,6);
const actual=readFileSync(land+'TerrainBiomeMetal.swift','utf8').match(/const float3 lumaW[^;]*;\s*float3 raw[^;]*;\s*float3 rgb[^;]*;/)[0];
const app=readFileSync(land+'main.swift','utf8');
assert.match(source('src/app/create-flight.ts'),/const point = session.step\(dt, elapsed\);[\s\S]+?latitude: point.lat,/);
assert.match(app,/let liveLandGeography=\(livePairedLand \|\| terrainBiome\) && scenery==nil && framedWarmup==nil && showcase==nil/);
assert.match(app,/let latitude=\(localOcean \|\| liveLandGeography\) \? surfaceViewAnchor\?\.coordinates\(at:SIMD2\(flight.position.x,flight.position.z\)\)\?\.x : nil/);
assert.match(app,/#ifdef TAILFIN_LIVE_PAIRED_LAND_LIGHT\s+const float landTropical=p.waterHorizon.w;\s+#else\s+const float landTropical=0.f;/);
assert.match(app,/landTropical,p.ocean.w,solar,clamp\(tap.grad/);
assert.match(app,/if sourcePackedLandClimate \{\s*guard showcase != nil,let latitude=geoAnchor\?\.coordinates\(at:SIMD2\(flight.position.x,flight.position.z\)\)\?\.x,\s+let weight=OceanReef.admittedLandClimate\(latitude:latitude\)/);
assert.match(app,/if let packedClimate \{map.geography.x=Float\(packedClimate.latitude\)\}/);
assert.match(app,/terrainUniform.waterHorizon.w==Float\(packedClimate.weight\)/);
assert.match(app,/let directScale=sourcePackedGroundLight \?\s*OceanReef.sunScale\(elevation:solarAngles.x,styleScale:style.sunIntensityScale\)/);
assert.match(app,/let direct=sourcePackedGroundLight \? palette.sun\*directScale :\s*palette.sun\*style.sunIntensityScale\*style.sunVisibility/);
assert.match(app,/waterHorizon:SIMD4\(SIMD3<Float>\(oceanPalette\?\.horizon \?\? \.zero\),Float\(landTropical\)\),\s+waterWarm:SIMD4\(SIMD3<Float>\(oceanPalette\?\.warm \?\? \.zero\),Float\(climates.water\)\)/);
const formula=world.match(/shaderUniforms.uTropical.value\s*=\s*([^;]+);/)[1];
const tropical=new Function('input','THREE','return '+formula);
const clamp=(v,a=0,b=1)=>Math.min(b,Math.max(a,v));
const smooth=(x,a,b)=>{const t=clamp((x-a)/(b-a));return t*t*(3-2*t)};
const [cold,warm]=imagery.match(/const saturation = mix\(float\(([^)]+)\), float\(([^)]+)\), params.uniforms.uTropical\)/).slice(1).map(Number);
const multipliers=imagery.match(/sharpBlended.mul\(vec3\(([^)]+)\)\)/)[1].split(',').map(Number);
const yWeights=imagery.match(/const lumaWeights = vec3\(([^)]+)\);/)[1].split(',').map(Number);
const latitudes=[null,...Array.from({length:361},(_,i)=>i*.5-90),-35.999999,-24.000001,24.000001,35.999999];
const states=latitudes.flatMap(lat=>[0,1].flatMap(water=>[-1,0,.2,1].map(override=>[lat,water,override])));
const temp=mkdtempSync(join(tmpdir(),'tailfin-terrain-climate-'));
try {
  const main=join(temp,'main.swift'),swift=join(temp,'climate'),cpp=join(temp,'probe.cpp'),native=join(temp,'tint');
  writeFileSync(main,`let invalidLatitudes:[Double?]=[nil,.nan,.infinity,-90.00001,90.00001]
  for bad in invalidLatitudes {
    precondition(OceanReef.admittedLandClimate(latitude:bad)==nil)
  }
  while let row=readLine(){
    let a=row.split(separator:" ")
    if a[0]=="sun" {
      print(OceanReef.sunScale(elevation:Double(a[1])!,styleScale:Double(a[2])!))
      continue
    }
    let override=Double(a[2])!
    let out=OceanReef.opticalTropics(latitude:Double(a[0]),localWater:a[1]=="1",waterOverride:override<0 ? nil:override)
    let covered=OceanReef.admittedLandClimate(latitude:Double(a[0]))
    print("\\(out.land) \\(out.water) \\(covered ?? -1)")
  }`);
  const core='native/Sources/TailfinCore/';
  execFileSync('swiftc',[core+'OceanSurface.swift',core+'OceanReef.swift',main,'-o',swift]);
  const out=execFileSync(swift,{input:states.map(([lat,w,o])=>`${lat??'none'} ${w} ${o}`).join('\n')}).toString().trimEnd().split('\n');
  let max=0;
  const rows=[];
  states.forEach(([lat,water,override],i)=>{
    const [a,b,covered]=out[i].split(' ').map(Number);
    const expected=lat===null?0:tropical({latitude:lat},{MathUtils:{smoothstep:smooth}});
    assert.equal(covered,lat===null?-1:expected);
    max=Math.max(max,Math.abs(a-expected),Math.abs(b-(override>=0?override:water?expected:0)));
    for(const rgb of [[.025,.25,.055],[.1,.065,.025],[.8,.9,1.23],[.4,.4,.4]])rows.push({a,expected,rgb});
  });
  assert.equal(max,0);
  const sunCases=styles.flatMap(([visibility,scale])=>Array.from({length:721},(_,i)=>[i*.25-90,visibility,scale]));
  const incident=execFileSync(swift,{input:sunCases.map(([e,_,s])=>'sun '+e+' '+s).join('\n')}).toString().trimEnd().split('\n').map(Number);
  assert.equal(incident.length,sunCases.length);
  let sunMax=0;
  sunCases.forEach(([sunElevation,_,sunIntensityScale],i)=>{
    const stock=incidentSun({MathUtils:{smoothstep:smooth}},{sunElevation},{sunIntensityScale});
    sunMax=Math.max(sunMax,Math.abs(stock-incident[i]));
  });
  assert.equal(sunMax,0);
  assert.equal(incident[sunCases.findIndex(([e,v,s])=>e===14&&v===.5&&s===.56)],.56);
  assert.equal(incident[sunCases.findIndex(([e,v,s])=>e===14&&v===.04&&s===.14)],.14);
  assert.equal(incident[sunCases.findIndex(([e,v,s])=>e===-1&&v===1&&s===1.06)],0);
  console.log(sunCases.length+' packed ground illuminant coefficients equal original source, max delta '+sunMax+'; dusk/rain controls are independent of camera sun visibility.');
  writeFileSync(cpp,`#include<algorithm>
#include<iostream>
#include<iomanip>
struct float3{float x,y,z;float3(float a):x(a),y(a),z(a){}float3(float a,float b,float c):x(a),y(b),z(c){}};
float3 operator*(float3 a,float3 b){return{a.x*b.x,a.y*b.y,a.z*b.z};}
float3 clamp(float3 v,float a,float b){return{std::clamp(v.x,a,b),std::clamp(v.y,a,b),std::clamp(v.z,a,b)};}
float mix(float a,float b,float t){return a+(b-a)*t;}
float3 mix(float3 a,float3 b,float t){return{mix(a.x,b.x,t),mix(a.y,b.y,t),mix(a.z,b.z,t)};}
float dot(float3 a,float3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
int main(){std::cout<<std::setprecision(10);float tropical;float3 photo(0);
  while(std::cin>>tropical>>photo.x>>photo.y>>photo.z){${actual}std::cout<<rgb.x<<' '<<rgb.y<<' '<<rgb.z<<'\\n';}}
`);
  execFileSync(process.env.CXX||'c++',['-std=c++17','-O2','-ffp-contract=off',cpp,'-o',native]);
  const tints=execFileSync(native,{input:rows.map(({a,rgb})=>[a,...rgb].join(' ')).join('\n'),maxBuffer:2_000_000}).toString().trimEnd().split('\n');
  assert.equal(tints.length,rows.length);
  rows.forEach(({rgb,expected},i)=>{
    const adjusted=rgb.map((x,j)=>clamp(x*multipliers[j])), y=adjusted.reduce((s,x,k)=>s+x*yWeights[k],0);
    const w=cold+(warm-cold)*expected;
    tints[i].split(' ').map(Number).forEach((v,j)=>max=Math.max(max,Math.abs(v-(adjusted[j]+(y-adjusted[j])*w))));
  });
  assert.ok(max<1.1e-7,max);
  console.log(`${states.length} exact geographic/water climate states, ${rows.length} source-vs-MSL terrain tints, max channel delta ${max}. Covered path refuses missing/invalid latitude. Frozen and water override paths preserved; no Apple GPU evidence.`);
} finally {rmSync(temp,{recursive:true,force:true});}
