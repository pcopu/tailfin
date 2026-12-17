import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const text=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const city=text('src/world/city/city-material.ts'),dem=text('src/world/terrain/terrain-dem-sampler.ts');
const constants=text('src/world/world-constants.ts'),atlas=text('src/world/streaming/atlas-buffers.ts');
assert.match(constants,/MID_COLOR_SIZE = 4096/);assert.match(constants,/DETAIL_COLOR_SIZE = 4096/);
assert.match(atlas,/SRGBColorSpace[\s\S]*?LinearMipmapLinearFilter[\s\S]*?anisotropy = 16/);
const foot=dem.slice(dem.indexOf('  const computeDetailWeightTSL'),dem.indexOf('  const sampleTerrainDemTSL'));
const taps=city.slice(city.indexOf('    const midUV'),city.indexOf('    const parapet'));
const final=city.match(/const top = mix\(photo, roofTone,[^;]+;/)[0];
const rig=`
class N {
 constructor(v){this.v=v instanceof N?v.v:v}
 get x(){return new N(this.v[0])} get y(){return new N(this.v[1])}
 get z(){return new N(this.v[2])} get w(){return new N(this.v[3])}
 get xy(){return new N(this.v.slice(0,2))} get xz(){return this} get rgb(){return this}
 op(o,f){o=new N(o).v;return new N(Array.isArray(this.v)?this.v.map((v,i)=>f(v,Array.isArray(o)?o[i]:o)):f(this.v,o))}
 add(x){return this.op(x,(a,b)=>a+b)} sub(x){return this.op(x,(a,b)=>a-b)}
 mul(x){return this.op(x,(a,b)=>a*b)} oneMinus(){return this.op(1,(a,b)=>b-a)}
}
const float=x=>new N(x),Fn=f=>args=>f(Array.isArray(args)?args:[args]);
const mix=(a,b,t)=>a.add(b.sub(a).mul(t));
const abs=a=>a.op(0,a=>Math.abs(a)),max=(a,b)=>a.op(b,Math.max),length=x=>float(Math.hypot(...x.v));
const smoothstep=(a,b,x)=>{const w=Math.min(1,Math.max(0,(x.v-a.v)/(b.v-a.v)));return float(w*w*(3-2*w));};
const wp=new N(q.world),glazing=float(q.glazing),roofTone=float(q.tint);
const uMidBounds=new N(q.mid),uDetailBounds=new N(q.detail),u={uMidBounds,uDetailBounds};
const seen=[],params={midColorTex:'mid',detailColorTex:'detail',samplers:{computeDetailWeightTSL}};
const texture=(tier,uv)=>({level:l=>{seen.push({tier,uv:uv.v,lod:l.v});return float(sample(tier,uv.v,l.v));}});
`;
const ref=new Function('q','sample',rig.replace(',params={midColorTex', ';const params={midColorTex')
 .replace(',samplers:{computeDetailWeightTSL}}',',samplers:{computeDetailWeightTSL:x=>computeDetailWeightTSL(x)}}')
 +strip(foot,{mode:'strip'})+taps+final+'return {value:top.v,seen};');
const native=readFileSync('native/Sources/TailfinMetal/VectorFacadeMetal.swift','utf8');
const metal=readFileSync('native/Sources/TailfinMetal/VectorBuildingsMetal.swift','utf8');
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const harbor=readFileSync('native/Sources/TailfinMetal/HarborReflectionMetal.swift','utf8');
const originalMirror=text('src/world/city/city-reflections.ts');
assert.match(originalMirror,/eye.position.y \*= -1[\s\S]*?renderer.render\(scene, eye\)/);
assert.match(harbor,/let mirror=LocalHarbor.mirror\(camera\),transform=Self.matrix\(mirror\)/);
assert.match(harbor,/var mirroredEye=SIMD4\(SIMD3<Float>\(mirror.eye\),0\)/);
assert.match(harbor,/e.setFragmentTexture\(photos.mid,index:19\)[\s\S]*?e.setFragmentTexture\(photos.detail,index:20\)/);
assert.match(harbor,/p.world,mirroredEye.xyz,mirrorRoof,mirrorMid,mirrorDetail/);
assert.match(harbor,/sourcePhotography==\(photos != nil\)/);
assert.match(host,/photos = \.init\(bounds:cascade.placement,mid:atlas.values\[1\].value,detail:atlas.values\[2\].value\)/);
assert.match(native,/const float2 midUV=\(world-bounds.mid.xy\)\*bounds.mid.z;/);
assert.match(native,/const float2 nearUV=\(world-bounds.detail.xy\)\*bounds.detail.z;/);
assert.match(native,/const float edge=mix\(max\(centered.x,centered.y\),length\(centered\),.5f\);/);
assert.match(native,/return 1.f-smoothstep\(.72f,.98f,edge\);/);
assert.match(native,/if\(!equipment && roof>0.f\) top=cityCoveredRoofPhoto/);
assert.match(metal,/coveredRoof \[\[buffer\(5\)\]\],[\s\S]*?coveredRoofMid \[\[texture\(19\)\]\],[\s\S]*?coveredRoofDetail \[\[texture\(20\)\]\]/);
assert.match(host,/atlas.matches\(cascade.rings,captureSpan:footprint\)/);
assert.match(host,/expected==current.count,packedCityRoofVertices==expected/);
const weightLine=native.match(/return 1.f-smoothstep\(([^;]+)\);/)[1].replace(/(\d)f\b/g,'$1');
const nativeWeight=new Function('edge','smoothstep','return 1-smoothstep('+weightLine+');');
const nativeBlend=new Function('photo','roofTone','glazing','mix',native.match(/return mix\(photo,roofTone,mix\([^;]+\);/)[0].replace(/(\d)f\b/g,'$1'));
const mips=native.match(/midPhoto.sample\(cityRoofColor,midUV,level\(([^)]+)\)\).rgb,[\s\S]*?detailPhoto.sample\(cityRoofColor,nearUV,level\(([^)]+)\)\)/);
const [midLOD,detailLOD]=mips.slice(1).map(v=>Number(v.replace('f','')));
const mix=(a,b,t)=>a+(b-a)*t;
const step=(a,b,x)=>{const v=Math.min(1,Math.max(0,(x-a)/(b-a)));return v*v*(3-2*v);};
let count=0,max=0;
for(const x of [-36000,-1111,0,8310,39400])for(const z of [-6300,-4300,-100,100,4300,6800])
 for(const glazing of [0,.24,.83,1])for(const channel of [0,1,2]){
  const q={world:[x,z],mid:[-31000,-32900,1/64000,1],detail:[-7150,-6900,1/14000,1],glazing,tint:[.51,.09,.3][channel]};
  const taste=(tier,uv,l)=>{const [x,y]=uv.map(x=>Math.max(0,Math.min(1,x)));
   const c=channel*.19;return tier==='mid'?.05+x*.21+y*.04+c:.14+x*.15+y*.27+c-l*.075;};
  const expected=ref(q,taste);
  const uv=w=>q.world.map((a,i)=>(a-w[i])*w[2]);
  const a=uv(q.mid),b=uv(q.detail),p=b.map(v=>Math.abs(v-.5)*2);
  assert.deepEqual(expected.seen,[{tier:'mid',uv:a,lod:midLOD},{tier:'detail',uv:b,lod:detailLOD}]);
  const w=nativeWeight(mix(Math.max(...p),Math.hypot(...p),.5),step);
  const color=mix(taste('mid',a,midLOD),taste('detail',b,detailLOD),w);
  const actual=nativeBlend(color,q.tint,glazing,mix);
  max=Math.max(max,Math.abs(actual-expected.value));count++;
 }
assert(max<1e-12,max);
console.log(`${count} pinned roof photo UV/mip/feather/mix samples matched the literal Metal math (delta ${max}); hardware filtering and pixels unverified.`);
