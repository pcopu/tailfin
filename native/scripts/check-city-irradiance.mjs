import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';

const src=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/world/city/city-material.ts'],{encoding:'utf8'});
const msl=readFileSync('native/Sources/TailfinMetal/VectorFacadeMetal.swift','utf8');
const building=readFileSync('native/Sources/TailfinMetal/VectorBuildingsMetal.swift','utf8');
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const harbor=readFileSync('native/Sources/TailfinMetal/HarborReflectionMetal.swift','utf8');
assert.match(harbor,/var sun,sky,horizon,flash,thermal:SIMD4<Float>/);
assert.match(harbor,/sun=SIMD4\(SIMD3<Float>\(palette.sun\*sunScale\),0\)/);
assert.match(harbor,/sky=SIMD4\(SIMD3<Float>\(palette.mid\),0\)/);
assert.match(harbor,/horizon=SIMD4\(SIMD3<Float>\(palette.horizon\),0\)/);
assert.match(harbor,/constant CoveredCityLight &mirrorLight \[\[buffer\(13\)\]\]/);
assert.match(harbor,/sourceIrradiance==\(irradiance != nil\)/);
assert.match(harbor,/e.setFragmentBytes\(&irradiance,length:MemoryLayout<Irradiance>.stride,index:13\)/);
assert.match(host,/let reflected=sourcePackedHarborIrradiance==nil \? harborView:try prepareHarbor\(palette:palette\)/);
assert.match(host,/irradiance = \.init\(palette:palette,sunScale:directScale,flash:flash\)/);
assert.match(msl,/struct CoveredCityLight \{float4 sun,sky,horizon,flash,thermal;\}/);
assert.match(host,/struct BiomeUniform \{var sun,sky,horizon,flash,thermal:SIMD4<Float>\}/);
assert.match(host,/setFragmentBytes\(&biome,length:MemoryLayout<BiomeUniform>.stride,index:13\)/);
assert.match(building,/constant CoveredCityLight &coveredCityLight \[\[buffer\(13\)\]\]/);
assert.match(host,/guard hdrTarget,packedGroundLightBound,surface.heights === samples,\s*directedAncillary\?\.buildings === vertices/);
assert.match(host,/expected==current.count,packedCityLitVertices==expected/);

const originals=src.match(/const sky = mix\(u.uHorizonColor,[\s\S]*?const lit = face.mul\(sky.add\(u.uSunColor.mul\(direct\)\)\).toVar\(\);/)[0];
const flash=src.match(/lit.addAssign\(face.mul\(u.uLightningFlash\).mul\(0.34\)\);/)[0];
const oracle=new Function('q',`
class N {
 constructor(v){this.v=v instanceof N?v.v:v}
 mul(x){return new N(this.v*new N(x).v)}
 add(x){return new N(this.v+new N(x).v)}
 toVar(){return new N(this.v)}
 addAssign(x){this.v+=new N(x).v}
}
const float=x=>new N(x),mix=(a,b,t)=>new N(a.v+(b.v-a.v)*t.v);
const u={uHorizonColor:float(q.horizon),uSkyColor:float(q.sky),uSunColor:float(q.sun),uLightningFlash:float(q.flash)};
const face=float(q.face),roof=float(q.roof),bounce=float(q.bounce),direct=float(q.direct);
`+originals+'\n'+flash+'return lit.v;');
const literal=(name)=>msl.match(new RegExp('float3 '+name+'\\([^{}]+\\) \\{([^}]+)\\}'))[1]
 .replace('const float3','const').replaceAll('.xyz','').replace(/(\d)f\b/g,'$1');
const evaluate=new Function('face','roof','bounce','direct','sourceLight','mix',literal('cityCoveredIrradiance'));
const flashLight=new Function('face','sourceLight',literal('cityCoveredFlash'));
const blend=(a,b,t)=>a+(b-a)*t;
let count=0,max=0;
for(const sun of [0,.024,.38,.98])for(const terrainShadow of [0,.27,.82,1])for(const roof of [0,.18,1])
 for(const flash of [0,.03,.65])for(const surface of [0,.25,.63,1]){
  const q={sun,sky:.56-.23*sun,horizon:.12+.61*sun,flash,face:.06+surface*.56,roof,bounce:.21+surface*.75,direct:terrainShadow*surface};
  const params={sun:q.sun,sky:q.sky,horizon:q.horizon,flash:{w:q.flash}};
  const actual=evaluate(q.face,q.roof,q.bounce,q.direct,params,blend)+flashLight(q.face,params);
  const expected=oracle(q);
  max=Math.max(max,Math.abs(actual-expected));count++;
 }
assert(max<1e-12,max);
console.log(`${count} pinned city direct-sun, sky bounce and flash terms match the literal Metal equations (delta ${max}); no photo, reflection or GPU claim.`);
