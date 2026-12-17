// Execute pinned Tailfin TSL arithmetic and the actual Metal helper body on
// matched linear inputs. Does not create an original screenshot or a Metal result.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../..',import.meta.url));
const read=p=>readFileSync(join(root,p),'utf8');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const original=path=>execFileSync('git',['show',pin+':'+path],{cwd:root,encoding:'utf8'});
const app=original('src/world/terrain/terrain-shader.ts');
assert.match(app,/return applyAerialPerspective\(resolved, wp\)/);
const originalCity=original('src/world/city/city-material.ts');
assert.match(originalCity,/lit\.addAssign\(face\.mul\(u\.uLightningFlash\)\.mul\(0\.34\)\);\s+return params\.applyAerialPerspective\(lit, wp\);/);
const cityShader=read('native/Sources/TailfinMetal/VectorBuildingsMetal.swift');
assert.match(cityShader,/return \(try make\(\.bgra8Unorm,lib\),try make\(\.rgba16Float,hdrLibrary\),facade\)/);
const cityDip=cityShader.match(/const float dip=\(geometryFlags.x>\.5f \|\| geometryFlags.y>\.5f\) \? ([^;]+):0\.f;/)[1]
  .replace('dot(d.xz,d.xz)','(d.x*d.x+d.z*d.z)');
const cityPoint=cityShader.match(/,(float3\(v.point.x,v.point.y-dip,v.point.z\))/)[1].replaceAll('v.point','p');
assert.match(cityShader,/TerrainAerial &cityAerial \[\[buffer\(17\)\]\]/);
assert.match(cityShader,/#ifdef TAILFIN_CITY_AERIAL\s+return half4\(half3\(terrainAerial\(rgb,p\.aerialPoint,cityAerial,0\.f\)\),1\);\s+#else\s+float fade=/);
const cityHost=read('native/Sources/TailfinMetal/main.swift');
assert.match(cityHost,/if hdrTarget,liveCityAerial \|\| sourcePackedCityAerial != nil \{[\s\S]+?guard admittedAerial,surface.heights === samples,\s+sourcePackedCityAerial==nil \|\| \(directedAncillary\?\.buildings === vertices\)/);
assert.match(cityHost,/sourceAerial:liveCityAerial \|\| sourcePackedCityAerial != nil/);
assert.match(cityHost,/expected==current.count,packedCityAerialVertices==expected/);
assert.match(cityHost,/if liveTerrainAerial,actualHDR,rollingCascade != nil \{[\s\S]+?guard hasPairedBuffer,terrainCascade\?\.mid != nil,terrainCascade\?\.detail != nil,[\s\S]+?opacity==1,blend==nil else/);
assert.match(cityHost,/sealedRolling:cascadeMotion && cascadeCohesion && rollingCascade\?\.sealedCohesive==true/);
const realCityShadow=original('src/world/city/city-shadows.ts');
assert.match(realCityShadow,/const curvature = dot\(offset, offset\)\.div\(2 \* 6_371_000\)/);
assert.match(realCityShadow,/eye\.value\.set\(viewpoint.x, viewpoint.z\)/);
const nativeCityShadow=read('native/Sources/TailfinMetal/CityShadowMetal.swift');
assert.match(nativeCityShadow,/if\(map.curvedEye.z>\.5f\)\s*\{\s*const float2 d=p.xz-map.curvedEye.xy;\s*p.y-=dot\(d,d\)\/\(2.f\*6371000.f\)/);
const harborCity=read('native/Sources/TailfinMetal/HarborReflectionMetal.swift');
assert.match(harborCity,/const float2 delta=point.xz-eye.xy;\s*point.y-=dot\(delta,delta\)\/\(2.f\*6371000.f\)/);
assert.match(cityShader,/geometryFlags.y>\.5f \? float3\(v.point.x,v.point.y-dip,v.point.z\):v.point.xyz/);
assert.match(cityHost,/shadow.curvedEye != SIMD4\(eye.x,eye.z,1,0\)/);
assert.match(cityHost,/expected==current.count,packedCityCurvedVertices==expected/);
const harborRef=original('src/world/city/city-reflections.ts');
assert.match(harborRef,/eye.position.y \*= -1[\s\S]+?renderer.render\(scene, eye\)/);
const atmospheric=original('src/atmosphere/atmosphere-system.ts');
assert.match(atmospheric,/uniforms.uCameraPos.value.copy\(_camPos\)/);
assert.match(harborCity,/aerial.map\(\{\$0.camera==camera.eye\}\)/);
assert.match(harborCity,/if let aerial \{TerrainAerialMetal.bind\(e,sky:aerial\)\}/);
assert.match(harborCity,/p.world,mirroredEye.xyz,mirrorRoof,mirrorMid,mirrorDetail[\s\S]+?terrainAerial\(light,p.world,mirrorAerial,0\.f\)/);
assert.match(cityHost,/sourcePackedHarborAerial==nil \? nil:cameraAerialSky\(\)/);
assert.match(cityHost,/TerrainAerialMetal.bind\(encoder,sky:sharedHarborAerial \?\? cameraAerialSky\(\)\)/);
assert.match(cityHost,/sharedHarborAerial.camera==bridge.eye/);
const dryFlags=cityHost.slice(cityHost.indexOf('let flags:Set<String>=["--director-cloud-phase"'),cityHost.indexOf('let rendering=try ShowcaseRendering(options:([archive.path]+extras)'));
assert.match(dryFlags,/"--director-harbor-aerial"/);
const sky=original('src/atmosphere/sky-shader.ts');
assert.match(sky,/const toFrag = worldPos.sub\(uniforms.uCameraPos\)/);
const graph=stripTypeScriptTypes(sky.slice(sky.indexOf('export function createSkyRadianceEval')),{mode:'strip'}).replaceAll('export ','');
const support=read('native/scripts/replay-parity.mjs');
const shim=support.slice(support.indexOf('class N {'),support.indexOf('const sampleTexture='));
const oracle=new Function(shim+`
N.prototype.toVar=function(){return new N(this.v.slice());};
N.prototype.addAssign=function(x){this.v=this.add(x).v;};
N.prototype.assign=function(x){this.v=node(x).v.slice();};
N.prototype.negate=function(){return this.mul(-1);};
N.prototype.greaterThan=function(x){return this.zip(x,(a,b)=>a>b);};
N.prototype.and=function(x){return this.zip(x,(a,b)=>a&&b);};
const Fn=f=>(...x)=>f(x),float=node,vec2=vector,vec3=vector,exp=unary(Math.exp);
const pow=(a,b)=>node(a).zip(b,Math.pow),max=(a,b)=>node(a).zip(b,Math.max),mix=mixNode,clamp=clampNode;
const smoothstep=smoothNode,dot=dtNode,length=v=>node(Math.hypot(...v.v)),normalize=v=>v.div(length(v));
const If=(test,f)=>{if(test.v[0])f();};
`+graph+';return {createAerialPerspectiveFn,vector,node};')();
const radiance=read('native/Sources/TailfinMetal/TerrainAerialMetal.swift').match(/static let math = """\n([^]*?)\n"""/)[1]
  .replace(/\bconstant\b/g,'const');
let inspected=read('native/Sources/TailfinMetal/main.swift');
inspected=inspected.slice(inspected.indexOf('fragment half4 hdrHarborLandscape'),inspected.indexOf('fragment half4 landscape'));
// Account for all explicit fragment exits. The fixed Ridge experiment
// adds a shaded interior and a retained-original receiver, both after fog.
const fragments=[['hdrHarborLandscape',2],['hdrReflectiveLandscape',2],['hdrLandscape',16]];
for(const [name,expected] of fragments) {
  const start=inspected.indexOf('fragment half4 '+name+'(');
  assert(start>=0,name);
  const next=inspected.indexOf('fragment half4 ',start+1);
  const part=inspected.slice(start,next<0?undefined:next);
  assert.match(part.slice(0,part.indexOf('{')),/TERRAIN_AERIAL_ARGS(?: [A-Z][A-Z_]+)*\)\s*$/);
  const returns=[...part.matchAll(/\breturn\s+[^;]+;/g)];
  assert.equal(returns.length,expected,name+' color exits');
  for(const [line] of returns)assert.match(line,/^return half4\(half3\(TERRAIN_AERIAL\(/,name);
}
assert.equal((inspected.match(/TERRAIN_AERIAL_ARGS(?: [A-Z][A-Z_]+)*\)/g)||[]).length,3);
assert(!inspected.includes('skyFragment'));
const ridge=inspected.split('#elif defined(TAILFIN_RIDGE_CLEAR_WATER)')[1]?.split('#else')[0];
assert(ridge,'fixed Ridge branch');
assert.match(ridge,/if\(ridgeMayReplaceWater\(sealed,observed,originalWeight,vote\.x,h\)\) \{[^]*?TERRAIN_AERIAL\(mix\(land,oceanComposite\(fromSource,fromSource\.sky\),originalWeight\),s\)/);
assert.match(ridge,/TERRAIN_AERIAL\(originalWeight<=\.001f \? land\s*:\s*mix\(land,oceanComposite\(original,original\.sky\),originalWeight\),s\)/);


// The main-eye choice is observable: using the reflected optical eye
// instead changes the pinned source's height-integrated haze.
const eyeDiagnostic=(height)=>{
  const v=oracle.vector,f=oracle.node;
  const point=v(8500,70,2400),rgb=v(.24,.17,.12);
  const sky=oracle.createAerialPerspectiveFn({uCameraPos:v(0,height,0),uSunDir:v(-.5,.707,.5),uSunColor:v(1,.9,.7),
    uZenithColor:v(.12,.23,.5),uMidSkyColor:v(.3,.47,.68),uHorizonColor:v(.62,.72,.86),uHorizonWarmColor:v(.9,.54,.44),
    uCloudBaseAmbient:v(.25,.27,.31),uEarthHorizonDip:f(.038),uSkyCover:f(.33),uSunVisibility:f(.78),
    uCirrusStrength:f(0),uAerialExtinction:f(.000035)});
  return sky(rgb,point).v;
};
const eyeError=Math.max(...eyeDiagnostic(4700).map((x,i)=>Math.abs(x-eyeDiagnostic(-4700)[i])));
assert(eyeError>.04,eyeError);
if(process.argv[2]==='--alpine-source-only') {

const f=oracle.node,v=oracle.vector;
const normalized=(a)=>a.map(x=>x/Math.hypot(...a));
const cases=[];let changed=0,unchanged=0,maxChannel=0;
for(const weather of [0,.27,.63,.94])for(const ground of [[.1,.18,.052],[.028,.19,.23]])for(const groundY of [0,2500,4158]){
  const eye=v(1900,7000,-4500);
  const shade=oracle.createAerialPerspectiveFn({uCameraPos:eye,uSunDir:v(...normalized([.65,.208,-.622])),
    uSunColor:v(1,.76,.47),uZenithColor:v(.1,.2,.47),uMidSkyColor:v(.3,.44,.65),uHorizonColor:v(.62,.71,.83),
    uHorizonWarmColor:v(.86,.49,.33),uCloudBaseAmbient:v(.24,.27,.35),uEarthHorizonDip:f(.04685),
    uSkyCover:f(weather),uSunVisibility:f(1-.3*weather),uCirrusStrength:f(0),uAerialExtinction:f(.000024+.000021*weather)});
  for(const distance of [250,2500,6500,14000,28000,64000,120000]) {
    const target=v(1900+distance*.61,groundY,-4500+distance*.7924);
    const mixed=shade(v(...ground),target).v;
    const difference=Math.max(...mixed.map((c,i)=>Math.abs(c-ground[i])));
    maxChannel=Math.max(maxChannel,difference);
    if(difference>=.01)changed++;else unchanged++;
    cases.push(difference);
  }
}
assert.equal(cases.length,168);assert(changed>100);
console.log(JSON.stringify({sourceOnly:true,rendered:false,rows:cases.length,changedAtLeastPoint01:changed,other:unchanged,maxFromNoHaze:maxChannel}));

  process.exit(0);
}
if(process.argv[2]==='--source-only'){
  console.log('Pinned reflected city uses the unmirrored atmosphere eye. Wrong optical eye differs by '+eyeError.toFixed(6)+' linear in a synthetic source witness.');
  process.exit(0);
}
const work=mkdtempSync(join(tmpdir(),'tailfin-terrain-aerial-'));
const f=(...p)=>join(work,...p);
try {
  writeFileSync(f('main.swift'),`
import Foundation
let eye = SIMD3(-203.17769,6153.2583,-46.086838)
let all:[(Weather,Double,Double,Double)] = [(.goldenCumulus,14,238,eye.y),(.skyClear,24,254,6000),
    (.overcastRain,8,211,2200),(.thunderstorm,8,155,5100),(.skyClear,-8,251,10250),(.skyClear,45,20,3200)]
let clearEye=SIMD3(-203.91669979989248,6103.541139835503,-329.99585481720624)
let rows=all.enumerated().map {index,row -> [[Double]] in
    let (weather,elevation,azimuth,altura)=row
    let camera=index==1 ? clearEye:SIMD3(eye.x,altura,eye.z)
    let env=FlightAtmosphere(weather:weather,cloudsVisible:true,weatherEffects:true,cockpit:false,
        rawCoverage:0.51,altitude:camera.y,sunElevation:elevation)
    let p=env.palette
    func v(_ x:SIMD3<Double>,_ w:Double=0)->[Double] {[x.x,x.y,x.z,w]}
    return [v(camera,weather.style.aerialExtinction),v(Daylight.direction(for:SIMD2(elevation,azimuth)),env.skyCover),
            v(p.sun,env.sunVisibility),v(p.zenith),v(p.mid),v(p.horizon,env.horizonDip),v(p.warm),v(p.cloudBase)]
}
for flags in 0..<32 {
    let far = (flags & 1) != 0, mid = (flags & 2) != 0, detail = (flags & 4) != 0
    let rolling = (flags & 8) != 0, clip = (flags & 16) != 0
    let cascade=TerrainAerialMetal.admitsFixedCascade(farPair:far,midPair:mid,detailPair:detail,rolling:rolling,clipmap:clip)
    precondition(cascade==(flags==7))
    let sealed = TerrainAerialMetal.admitsCohesiveCascade(farPair:far,midPair:mid,detailPair:detail,
        sealedRolling:rolling,clipmap:clip)
    precondition(sealed==(flags==15))
    for option in 0..<16 {
        let hdr = (option & 1) != 0, original = (option & 2) != 0
        let pair = (option & 4) != 0, horizon = (option & 8) != 0
        let use=TerrainAerialMetal.admitsLive(hdr:hdr,originalClouds:original,localPair:pair,
            proceduralHorizon:horizon,fixedCascade:cascade)
        precondition(use==(hdr && original && !horizon && (pair || flags==7)))
        let rolled=TerrainAerialMetal.admitsLive(hdr:hdr,originalClouds:original,localPair:pair,
            proceduralHorizon:horizon,fixedCascade:cascade,cohesiveCascade:sealed)
        precondition(rolled==(hdr && original && !horizon && (pair || flags==7 || flags==15)))
    }
}
for flags in 0..<16 {
    let terrain = (flags & 1) != 0, vectors = (flags & 2) != 0
    let buildings = (flags & 4) != 0, draws = (flags & 8) != 0
    precondition(TerrainAerialMetal.admitsCity(liveAerial:terrain,localVectors:vectors,
        hasBuildings:buildings,drawsBuildings:draws)==(flags==15))
}
precondition(TerrainAerialMetal.admission(live:true,hdr:false,paired:false,visibleLand:true,blending:false) == .inactive)
precondition(TerrainAerialMetal.admission(live:true,hdr:true,paired:false,visibleLand:true,blending:false) == .refuse)
precondition(TerrainAerialMetal.admission(live:false,hdr:true,paired:true,visibleLand:true,blending:true) == .refuse)
FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
`);
  const dir='native/Sources/TailfinCore/';
  const swifts=['Atmosphere','WeatherStyle','FlightLayers','FlightAtmosphere','SkyLighting'].map(n=>join(root,dir+n+'.swift'));
  execFileSync('swiftc',[...swifts,join(root,'native/Sources/TailfinMetal/TerrainAerialMetal.swift'),f('main.swift'),'-o',f('swift')]);
  const uniforms=JSON.parse(execFileSync(f('swift')));
  const probes=[];
  for(const [k,block] of uniforms.entries()){
    const p=block[0];
    // Case zero uses the verified frozen Golden eye. The clear control uses
    // the independently replayed showcase frame 90 eye, not a captured image.
    for(const d of [300,1930,4700,7370,9800,11300,14000,24500,44400,65000,101000,142000,180000]){
      for(const h of [-20,0,680,3200,6200]){
        for(const a of [0.41,1.16,1.71,2.64,4.82]){
          const xyz=[p[0]+d*Math.cos(a),h,p[2]+d*Math.sin(a)];
          for(const rgb of [[.03,.07,.018],[.07,.24,.48],[.91,.85,.62]])probes.push({k,xyz,rgb,apron:0});
        }
      }
    }
    probes.push({k,xyz:[p[0]+12000,18,p[2]+27000],rgb:[.125,.375,.75],apron:1});
  }
  const terrainPoints=probes.length;
  for(const [k,[cam]] of uniforms.entries()){
    for(const d of [170,2700,9800,18700,48800,127000]) for(const h of [2,164,730,1655]) {
      for(const rgb of [[.03,.044,.041],[.48,.32,.21],[3.18,1.72,.6]]) {
        for(const curved of [0,1]) probes.push({k,xyz:[cam[0]+d*.8,h,cam[2]+d*.6],rgb,apron:0,city:curved+1});
      }
    }
  }
  writeFileSync(f('aerial.cpp'),`
#include <cmath>
#include <iostream>
#include <iomanip>
#include <algorithm>
using std::min;using std::max;using std::clamp;using std::exp;using std::pow;
struct float2{float x,y;float2(float a,float b):x(a),y(b){}};
struct float3{float x,y,z;float3(float a=0):x(a),y(a),z(a){};float3(float a,float b,float c):x(a),y(b),z(c){}};
struct float4{float x,y,z,w;float3 xyz;float4(float a=0,float b=0,float c=0,float d=0):x(a),y(b),z(c),w(d),xyz(a,b,c){}};
#define OP(o) float3 operator o(float3 a,float3 b){return {a.x o b.x,a.y o b.y,a.z o b.z};}
OP(+) OP(-) OP(*) OP(/)
float3 operator-(float3 a){return {-a.x,-a.y,-a.z};}
float dot(float3 a,float3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float length(float3 a){return std::sqrt(dot(a,a));}
float length(float2 a){return std::hypot(a.x,a.y);}
float3 normalize(float3 a){return a/length(a);}
float3 exp(float3 a){return {exp(a.x),exp(a.y),exp(a.z)};}
float3 mix(float3 a,float3 b,float3 t){return a+(b-a)*t;}
float mix(float a,float b,float t){return a+(b-a)*t;}
float smoothstep(float a,float b,float x){const auto t=clamp((x-a)/(b-a),0.f,1.f);return t*t*(3.f-2.f*t);}
`+radiance+`
float4 read4(){float r,g,b,a;std::cin>>r>>g>>b>>a;return {r,g,b,a};}
int main(){
  unsigned k;std::cout<<std::setprecision(10);
  TerrainAerial u[${uniforms.length}];
  for(auto &t:u)t={read4(),read4(),read4(),read4(),read4(),read4(),read4(),read4()};
  while(std::cin>>k){
    float3 p,c;float apron;int city;
    std::cin>>p.x>>p.y>>p.z>>c.x>>c.y>>c.z>>apron>>city;
    const float3 d=p-u[k].camera.xyz;
    const float dip=city==2 ? ${cityDip}:0.f;
    auto output=terrainAerial(c,city ? ${cityPoint}:p,u[k],apron);
    std::cout<<output.x<<' '<<output.y<<' '<<output.z<<'\\n';
  }
}
`);
  execFileSync(process.env.CXX||'c++',['-std=c++17','-O2','-ffp-contract=off',f('aerial.cpp'),'-o',f('aerial')]);
  const input=uniforms.map(x=>x.flat().join(' ')).concat(probes.map(p=>[p.k,...p.xyz,...p.rgb,p.apron,p.city||0].join(' '))).join('\n');
  const result=execFileSync(f('aerial'),{input,encoding:'utf8',maxBuffer:2_000_000}).trim().split('\n').map(s=>s.split(' ').map(Number));
  const {vector,node}=oracle;
  const source=uniforms.map(([camera,sun,solar,zenith,mid,horizon,warm,base])=>{
    const color=v=>vector(...v.slice(0,3));
    return oracle.createAerialPerspectiveFn({uCameraPos:color(camera),uSunDir:color(sun),uSunColor:color(solar),
      uZenithColor:color(zenith),uMidSkyColor:color(mid),uHorizonColor:color(horizon),uHorizonWarmColor:color(warm),
      uCloudBaseAmbient:color(base),uEarthHorizonDip:node(horizon[3]),uSkyCover:node(sun[3]),
      uSunVisibility:node(solar[3]),uCirrusStrength:node(0),uAerialExtinction:node(camera[3])});
  });
  assert.equal(result.length,probes.length);
  let delta=0,cityDelta=0,apronCases=0;
  for(const [i,{k,xyz,rgb,apron,city}] of probes.entries()){
    const cam=uniforms[k][0];
    const curvature=city===2 ? ((xyz[0]-cam[0])**2+(xyz[2]-cam[2])**2)/(2*6371000):0;
    const expected=apron?rgb:source[k](vector(...rgb),vector(xyz[0],xyz[1]-curvature,xyz[2])).v;
    if(apron){apronCases++;assert.deepEqual(result[i],rgb);}
    result[i].forEach((v,j)=>{
      assert(Number.isFinite(v));
      if(city)cityDelta=Math.max(cityDelta,Math.abs(v-expected[j]));
      else delta=Math.max(delta,Math.abs(v-expected[j]));
    });
  }
  assert(delta<3e-5,delta);assert(cityDelta<3e-5,cityDelta);
  console.log(terrainPoints+' terrain/water sample points / '+(3*terrainPoints)+' color components compared to executed original TSL, max delta '+delta+'.');
  console.log((probes.length-terrainPoints)+' lit city sample points, projected or planar; original final transfer max delta '+cityDelta+'. This does not compare building meshes/materials.');
  for (const [k,label] of ['frozen Golden camera altitude','clear showcase frame 90 replay eye'].entries()){
    const i=probes.findIndex(p=>p.k===k && Math.abs(Math.hypot(p.xyz[0]-uniforms[k][0][0],p.xyz[2]-uniforms[k][0][2])-9800)<1e-7
      && p.xyz[1]===680 && p.rgb[0]===.03);
    const p=probes[i],baseline=p.rgb.map(x=>x.toFixed(4)),next=result[i].map(x=>x.toFixed(4));
    console.log(label+' example 9.8 km dark land: '+baseline.join('/')+' → '+next.join('/')+' linear RGB; not observed imagery.');
  }
  console.log(apronCases+' synthetic apron passthroughs unchanged; 1,024 single-pair/fixed/cohesive-tier and 16 city admission cases. No Apple shader or GPU pixel claims.');
} finally {
  rmSync(work,{recursive:true,force:true});
}
