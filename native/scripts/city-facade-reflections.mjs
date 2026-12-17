// Differential: execute pinned Three.js TSL expression bodies, then compile
// and evaluate the actual MSL helper with portable Clang. No provider/UIs/GPU.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const pinned='522c6550e0181cd64bef41434d4a724f6037a105';
const readSource=path=>execFileSync('git',['show',pinned+':'+path],{encoding:'utf8'});
const browser=readSource('src/world/city/city-material.ts');
const dem=readSource('src/world/terrain/terrain-dem-sampler.ts');
const section=(source,begin,end)=>{
  const start=source.indexOf(begin),stop=source.indexOf(end,start);
  assert(start>=0&&stop>start);return source.slice(start,stop);
};
const compare=new Function('v',`
class N {
  constructor(value){this.v=value instanceof N?value.v:value;}
  get x(){return new N(this.v[0])} get y(){return new N(this.v[1])}
  get z(){return new N(this.v[2])} get xz(){return new N([this.v[0],this.v[2]])}
  get w(){return new N(this.v[3])}
  get xy(){return new N(this.v.slice(0,2))}
  get rgb(){return new N(this.v.slice(0,3))}
  apply(o,f) {
    o=new N(o).v;const a=this.v;
    if(Array.isArray(a))return new N(a.map((x,i)=>f(x,Array.isArray(o)?o[i]:o)));
    if(Array.isArray(o))return new N(o.map(x=>f(a,x)));
    return new N(f(a,o));
  }
  add(o){return this.apply(o,(a,b)=>a+b)}
  sub(o){return this.apply(o,(a,b)=>a-b)}
  mul(o){return this.apply(o,(a,b)=>a*b)}
  div(o){return this.apply(o,(a,b)=>a/b)}
  negate(){return this.mul(-1)}
  oneMinus(){return new N(1).sub(this)}
  toVar(){return new N(this)}
  addAssign(o){this.v=this.add(o).v}
  select(a,b){return this.v?a:b}
}
const float=x=>new N(x),abs=x=>x.apply(0,Math.abs),max=(a,b)=>a.apply(b,Math.max);
const dot=(a,b)=>new N(a.v.reduce((sum,x,i)=>sum+x*b.v[i],0));
const reflect=(dir,normal)=>dir.sub(normal.mul(dot(dir,normal).mul(2)));
const length=x=>new N(Math.hypot(...x.v));
const mix=(a,b,t)=>a.add(b.sub(a).mul(t)),pow=(a,b)=>a.apply(b,Math.pow);
const clamp=(x,a,b)=>max(a,x).apply(b,Math.min);
const smoothstep=(a,b,x)=>{const t=clamp(x.sub(a).div(b.sub(a)),float(0),float(1));return t.mul(t).mul(float(3).sub(t.mul(2)))};
const wp=new N(v.slice(0,3)),view=new N(v.slice(3,6)),normal=new N(v.slice(6,9)),height=v[9];
const u={uSunDir:new N(v.slice(10,13)),uSunColor:new N([.83,.61,.37]),uSkyColor:new N([.23,.37,.59]),uHorizonColor:new N([.45,.52,.61])};
u.uMidBounds=u.uDetailBounds=new N([...v.slice(19,22),1]);
const uDetailBounds=u.uDetailBounds,lit=new N([0,0,0]),sun=float(v[13]),bounce=float(v[14]),
      roof=float(v[15]),glazing=float(v[16]),facade=float(v[17]),frame=float(v[18]),visibility=float(v[23]),
      equipment=new N(Boolean(v[24])),positionGeometry={y:float(height)},stone=new N([.24,.18,.12]),
      glass=new N([.021,.075,.14]),roofTone=new N([.14,.20,.11]),taps=[];
const texture=(_,uv)=>({level:l=>{
  const [x,y]=uv.v.map(w=>v[25]===1&&l.v>1 ? w:(w*(v[22]-1)+.5)/v[22]);
  taps.push([l.v,x,y]);
  // Analytic mip-dependent linear RGB tap to detect swapped axes, wrong
  // LOD, missing feather and mixing errors; not a GPU sampler.
  return new N([.15+.3*x+.04*l.v,.22+.28*y+.025*l.v,.45-.15*x+.08*y+.045*l.v,0]);
}});
const Fn=f=>f;
`+section(dem,'  const computeDetailWeightTSL =','  const sampleTerrainDemTSL').replaceAll(": [THREE.Node<'vec2'>]",'')+`
const params={samplers:{computeDetailWeightTSL:p=>computeDetailWeightTSL([p])}};
`+section(browser,'    const sky =','    const lit =')+
section(browser,'    const pane =','    const dusk =')+
section(browser,'    const midUV =','    const parapet =')+
section(browser,'    const top =','    const curtain =')+`
const uv=wp.xz.sub(uDetailBounds.xy).mul(uDetailBounds.z);
const pairedTop=uv.v.some(x=>x<0||x>1)?roofTone:top;
const effective=taps.filter(([lod])=>lod<1?uv.v.every(x=>x>=0&&x<=1)
    :!equipment.v&&roof.v<1&&glazing.v>0&&params.samplers.computeDetailWeightTSL(streets).v>0);
return {rgb:[...lit.v,...pairedTop.v,...sky.v,params.samplers.computeDetailWeightTSL(wp.xz).v],
        taps:effective.flat()};
`);

const header=String.raw`
#include <algorithm>
#include <cmath>
#include <cstdio>
using std::abs; using std::max; using std::min; using std::pow;
using float2=float __attribute__((ext_vector_type(2)));
using float3=float __attribute__((ext_vector_type(3)));
using float4=float __attribute__((ext_vector_type(4)));
float3 make_float3(float v){return {v,v,v};}
float dot(float2 a,float2 b){return a.x*b.x+a.y*b.y;}
float dot(float3 a,float3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float2 abs(float2 a){return {abs(a.x),abs(a.y)};}
float length(float2 a){return std::sqrt(dot(a,a));}
float clamp(float a,float lo,float hi){return std::clamp(a,lo,hi);}
template<class T> T mix(T a,T b,float t){return a+(b-a)*t;}
float smoothstep(float a,float b,float x){float t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t);}
float3 reflect(float3 view,float3 n){return view-2.f*dot(view,n)*n;}
template<class T> bool any(T v){return v.x||v.y;}
enum class coord { normalized };enum class address { clamp_to_edge };
enum class filter { linear };enum class mip_filter { linear };
constexpr int max_anisotropy(int count){return count;}
struct sampler {constexpr sampler(coord,address,filter,mip_filter,int) {}};
float level(float lod) {return lod;}
template<class T> struct texture2d {
    int *n;float *t;
    float4 sample(sampler,float2 uv,float l) {
        t[*n]=l;t[*n+1]=uv.x;t[*n+2]=uv.y;*n+=3;
        return {.15f+.3f*uv.x+.04f*l,.22f+.28f*uv.y+.025f*l,.45f-.15f*uv.x+.08f*uv.y+.045f*l,0};
    }
};
`;
const main=String.raw`
int main() {
    float f[26];
    while (fread(f,sizeof(float),26,stdin)==26) {
        const float3 world={f[0],f[1],f[2]},view={f[3],f[4],f[5]},normal={f[6],f[7],f[8]},sun={f[10],f[11],f[12]};
        const float3 sunlight={.83f,.61f,.37f},skyColor={.23f,.37f,.59f},horizon={.45f,.52f,.61f};
        const float4 bounds={f[19],f[20],f[21],f[22]};
        int count=0;float taps[9]={};texture2d<float> photo{&count,taps};
        const auto sky=cityFacadeSky(horizon,skyColor,f[14],f[15]);
        const auto tint=cityFacadeReflection(world,f[9],view,normal,sun,sunlight,skyColor,horizon,sky,
          float3{.24f,.18f,.12f},float3{.021f,.075f,.14f},f[13],f[14],f[15],f[16],f[17],f[18],f[23],f[24]!=0.f,bounds,photo,f[25]==1.f);
        const auto top=cityFacadeRoof(float3{.14f,.20f,.11f},f[16],world.xz,bounds,photo);
        const float result[11]={tint.x,tint.y,tint.z,top.x,top.y,top.z,sky.x,sky.y,sky.z,
          cityFacadeDetailWeight((world.xz-bounds.xy)*bounds.z),float(count)};
        if (fwrite(result,sizeof(float),11,stdout)!=11 || fwrite(taps,sizeof(float),9,stdout)!=9) return 1;
    }
}
`;
const specimens=[];
const unit=v=>v.map(x=>x/Math.hypot(...v));
const dot=(a,b)=>a.reduce((p,x,i)=>p+x*b[i],0);
for (const [count,covered] of [[129,0],[257,0],[4096,1]]) for (let i=0;i<512;i++) {
  const p=[[-30,72],[0,0],[110,74],[147,24],[158,10],[182,0],[239,101],[300,112]][i%8];
  const roof=i%11===0?1:i%19===0?.3:0;
  const a=i*.81;
  const n=unit([Math.cos(a)*(1-roof),roof,Math.sin(a)*(1-roof)]);
  const view=unit([Math.cos(i*.47),[.92,.38,.01,-.49][i%4],Math.sin(i*.47)]);
  const sun=i%5===0?unit(n.map((x,k)=>-view[k]+2*x*dot(n,view))):unit([.41,.64,.82]);
  specimens.push([p[0],42.5,p[1],...view,...n,[-1,1,15,44,92,375,560][i%7],...sun,
    [0,.15,.49,1][i%4],[.21,.58,.96][i%3],roof,i%13===0?0:.18+(i%31)/100,(i%23)/22,(i%15)/14,
    0,0,1/240,count,(i%17)/16,i%7===0?1:0,covered].map(Math.fround));
}
const swift=readFileSync('native/Sources/TailfinMetal/CityFacadeReflectionMetal.swift','utf8');
const metal=swift.split('"""')[1].replace(/\bfloat3\(0.f\)/g,'make_float3(0.f)');
assert.match(swift,/const float2 roadUV=rawRoadUV \? uv:cityFacadeTexelUV\(uv,bounds.w\);/);
assert.match(swift,/photo.sample\(linearMip,roadUV,level\(1.6f\)\).rgb/);
const facade=readFileSync('native/Sources/TailfinMetal/VectorFacadeMetal.swift','utf8');
assert.match(facade,/cityFacadeReflection\(coveredRoofWorld,local.y,toEye\*rsqrt\(distanceSquared\)/);
assert.match(facade,/equipment,coveredRoof.detail,roofDetail,true\)/);
const rawCases=specimens.filter(row=>row[25]===1);
const changed=rawCases.filter(row=>{
  const raw=compare(row),legacy=compare([...row.slice(0,25),0]);
  return raw.taps.some((v,i)=>Math.abs(v-legacy.taps[i])>.00002);
}).length;
assert(changed>20,changed);
if(process.argv[2]==='--source-only'){
  console.log(`${rawCases.length} pinned covered street cases; ${changed} effective raw-detail UV differences vs legacy endpoint sampling.`);
  process.exit(0);
}
const directory=mkdtempSync(join(tmpdir(),'tailfin-city-facade-'));
let maxError=0,taps=0,highlighted=0,coveredTaps=0;
try {
  const src=join(directory,'compare.cc'),exe=join(directory,'compare');
  writeFileSync(src,header+metal+main);
  execFileSync('clang++',['-std=c++17','-O2','-ffp-contract=off',src,'-o',exe],{stdio:'inherit'});
  const binary=execFileSync(exe,{input:Buffer.from(new Float32Array(specimens.flat()).buffer)});
  assert.equal(binary.length,specimens.length*20*4);
  for (const [index,input] of specimens.entries()) {
    const {rgb,taps:expected}=compare(input);const frame=index*80;
    const same=(actual,wanted)=>{
      const err=Math.abs(actual-wanted);maxError=Math.max(maxError,err);
      assert(err<.000045,`source mismatch ${index}: ${actual} vs ${wanted}`);
    };
    rgb.forEach((x,j)=>same(binary.readFloatLE(frame+4*j),x));
    assert.equal(binary.readFloatLE(frame+40),expected.length);
    expected.forEach((x,j)=>same(binary.readFloatLE(frame+44+4*j),x));
    if (rgb.slice(0,3).some(x=>x>0.15))highlighted++;
    taps+=expected.length/3;
    if(input[25]===1)coveredTaps+=expected.filter((lod,i)=>i%3===0&&lod===1.6).length;
  }
} finally {rmSync(directory,{recursive:true,force:true});}
assert(taps>600&&highlighted>5&&coveredTaps>20);
const app=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const pipeline=readFileSync('native/Sources/TailfinMetal/VectorBuildingsMetal.swift','utf8');
assert.match(app,/case "--city-facades" where !photoFacades && args\[i\+1\]=="experimental"/);
assert.match(app,/if photoFacades && \(worldDirectory==nil \|\| worldInput\?\.hasLocalVectors != true \|\| worldInitial==nil \|\|\s*renderingRequested != true \|\| localOcean \|\| cascades != nil\)/);
assert.match(app,/directedAncillary==nil,let image=photoFacadeStage\.resolved\(for:surface\.color,on:queue\)/);
assert.match(app,/Lighting\(mesh:surface\.snapshot\.mesh,palette:palette,sunScale:scale,flash:flash\)/);
assert.match(app,/else \{encoder\.setRenderPipelineState\(hdrTarget \? building\.hdr:building\.standard\)\}/);
assert.match(swift,/case \.completed: self\.pending=nil\s+case \.error: self\.pending=nil;image=nil\s+default:return nil/);
assert.match(swift,/var bounds,sun,sky,horizon:SIMD4<Float>/);
assert.match(pipeline,/CityFacadeLighting &facadeLight \[\[buffer\(12\)\]\],texture2d<float> photo \[\[texture\(23\)\]\]/);
assert.match(pipeline,/shade=cityShadowAmount\(p\.world,shadow,atlas\)/);
assert.match(pipeline,/shade\*=clamp\(CLOUD_DIRECT_SUN\(p\.world\),\.2f,1\.f\)/);
console.log(`${specimens.length} pinned browser / actual MSL facade cases; ${taps} effective photo taps; ${highlighted} bright pane cases; ${coveredTaps} verified raw covered street taps; maximum absolute delta ${maxError}`);
