import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync,writeFileSync,mkdtempSync,rmSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {stripTypeScriptTypes as strip} from 'node:module';

const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const geom=source('src/world/terrain/terrain-geometry.ts');
const body=geom.slice(geom.indexOf('export function createClipmapGeometry'));
assert.match(body,/geometry\.setAttribute\('position'/);
assert.doesNotMatch(body,/setAttribute\('normal'|computeVertexNormals\(/);
assert.match(source('src/world/terrain/terrain-shader.ts'),/new THREE\.MeshBasicNodeMaterial\(\{\s*side: THREE.FrontSide/);
const bump=source('src/engine/three/procedural-bump.ts');
const nativeRoot=process.env.TAILFIN_SHADER_ROOT ?? 'native/Sources/TailfinMetal/';
const shader=readFileSync(join(nativeRoot,'TerrainBiomeMetal.swift'),'utf8');
const host=readFileSync(join(nativeRoot,'main.swift'),'utf8');
const previous=execFileSync('git',['show','45ebfadb40673288de6a8ab1b373760d696d8a11:native/Sources/TailfinMetal/TerrainBiomeMetal.swift'],{encoding:'utf8'});
const shaderText=x=>x.match(/static let source="""\n([^]*?)\n    """/)[1];
const expanded=(x,macros)=>execFileSync(process.env.CXX||'c++',['-E','-P','-x','c++',
    ...macros.map(m=>'-D'+m+'=1'),'-'],{input:shaderText(x),encoding:'utf8'}).replace(/\s+/g,'');
for(const macros of [[],['TAILFIN_PAIRED_LAND_LIGHT'],['TAILFIN_PAIRED_LAND_LIGHT','TAILFIN_RIDGE_PHOTO_LAND_MATERIAL']]){
    assert.equal(expanded(shader,macros),expanded(previous,macros),'Disabled and previously held source must be preprocessing-equivalent');
}
assert.match(expanded(shader,['TAILFIN_TIER_GEOMETRIC_BUMP']),/constfloat3reliefBase=geometricNormal;/);

assert.match(host,/let biomeSource=tierBumpDefine\+TerrainBiomeMetal\.source/);
assert.match(host,/tierGeometricBump:tierGeometricBump \|\| sourcePackedGeometricBump/);
assert.match(host,/const float3 tierGeometryNormal=normal;[^]*?const float4 packed=packedTerrain/);
assert.match(host,/if sourcePackedGeometricBump \|\| packedThermalTarget != nil \{\s*let sizes=TerrainPackedDEM\.sizes;?[^]*?dem\.textureType == \.type2D[^]*?setFragmentTexture\(values\[index\]\.dem,index:21\+index\)[^]*?drawIndexedPrimitives\(type:\.triangle,indexCount:terrainClipmap\.count[^]*?packedGeometricBumpBound=sourcePackedGeometricBump && boundPackedGeometricBump/);
assert.match(host,/if showcase != nil,sourcePackedGeometricBump,!packedGeometricBumpBound \{throw CloudRenderGraph\.Issue\.layout\}/);
assert.match(host,/const float3 tierGeometryNormal=normal;[^]*?const float4 fixedSlope=packedTerrain/);
assert.match(host,/land=biomeLand\(s\.world,materialHeight,sharpened,normal,[^]*?\n\s*#ifdef TAILFIN_TIER_GEOMETRIC_BUMP\s*,tierGeometryNormal/);
assert.match(host,/guard !tierGeometricBump \|\| TerrainBiomeMetal\.admitsGeometricBump\(fixed:fixedTerrainNormals,rolling:rollingTerrainNormals\)/);
const basis=shader.match(/#if defined\(TAILFIN_PAIRED_LAND_LIGHT\) \|\| defined\(TAILFIN_TIER_GEOMETRIC_BUMP\)\s*(?:\/\/[^\n]*\n\s*)*const float3 reliefBase=geometricNormal;\s*#else\s*const float3 reliefBase=n;\s*#endif/);
assert(basis);
const begin=shader.indexOf('        const float3 px=dfdx(p),py=dfdy(p);'),end=shader.indexOf('        float perturbX=');
assert(begin>=0 && end>begin);
const msl=shader.slice(begin,end);
const evalSource=new Function('row',`
class N {
 constructor(v){this.v=v;}
 zip(a,f){a=a instanceof N?a.v:a;return new N(Array.isArray(this.v)?this.v.map((x,i)=>f(x,Array.isArray(a)?a[i]:a)):Array.isArray(a)?a.map(y=>f(this.v,y)):f(this.v,a));}
 mul(a){return this.zip(a,(x,y)=>x*y);} div(a){return this.zip(a,(x,y)=>x/y);}
 sub(a){return this.zip(a,(x,y)=>x-y);} add(a){return this.zip(a,(x,y)=>x+y);}
}
const f=x=>new N(x),float=f,abs=x=>x.zip(0,Math.abs),min=(a,b)=>a.zip(b,Math.min),max=(a,b)=>a.zip(b,Math.max),sign=x=>x.zip(0,Math.sign);
const dot=(a,b)=>f(a.v.reduce((s,x,i)=>s+x*b.v[i],0));
const cross=(a,b)=>new N([a.v[1]*b.v[2]-a.v[2]*b.v[1],a.v[2]*b.v[0]-a.v[0]*b.v[2],a.v[0]*b.v[1]-a.v[1]*b.v[0]]);
const length=a=>f(Math.hypot(...a.v)),normalize=a=>a.div(length(a));
const camera=new N(row.slice(6,9)),dxWorld=new N(row.slice(0,3)),dyWorld=new N(row.slice(3,6));
const reference=new N(Math.abs(camera.v[1])>.99?[0,0,1]:[0,1,0]);
const right=normalize(cross(reference,camera)),back=normalize(cross(right,camera));
const intoView=v=>new N([dot(v,right).v,dot(v,camera).v,dot(v,back).v]);
const positionView={},height={},faceDirection=f(1),dFdx=x=>x===positionView?intoView(dxWorld):f(row[12]);
// r187 WGSLNodeBuilder maps TSL dFdy to -dpdy. Its basic NodeBuilder
// chooses normalFlat when the input geometry has no normal attribute.
const dFdy=x=>x===positionView?intoView(dyWorld).mul(-1):f(-row[13]);
const normalView=normalize(cross(dFdx(positionView),dFdy(positionView)));
${strip(bump.slice(bump.indexOf('export function proceduralBumpNormal')),{mode:'strip'}).replace('export ','')}
const view=proceduralBumpNormal(height,row[14]).v;
return Math.max(.66,Math.min(1.16,view[1]*.18+.91));
`);
const d=mkdtempSync(join(tmpdir(),'tailfin-tier-bump-'));
try {
 const cpp=join(d,'probe.cpp'),exe=join(d,'probe'),proof=join(d,'main.swift'),policy=join(d,'policy');
 writeFileSync(proof,'for a in [false,true] {for b in [false,true] {precondition(TerrainBiomeMetal.admitsGeometricBump(fixed:a,rolling:b)==(a != b))}}');
 execFileSync('swiftc',[join(nativeRoot,'TerrainBiomeMetal.swift'),proof,'-o',policy]);execFileSync(policy);
 writeFileSync(cpp,`#include<algorithm>
#include<cmath>
#include<iomanip>
#include<iostream>
using std::clamp; using std::max; using std::min; using std::abs;
struct float3 {float x,y,z;};
float3 operator+(float3 a,float3 b){return{a.x+b.x,a.y+b.y,a.z+b.z};}
float3 operator-(float3 a,float3 b){return{a.x-b.x,a.y-b.y,a.z-b.z};}
float3 operator*(float3 a,float b){return{a.x*b,a.y*b,a.z*b};}
float3 operator*(float b,float3 a){return a*b;}
float3 operator/(float3 a,float b){return a*(1.f/b);}
float3& operator*=(float3 &a,float b){a=a*b;return a;}
float3 cross(float3 a,float3 b){return{a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
float dot(float3 a,float3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float length(float3 a){return std::sqrt(dot(a,a));}
float3 normalize(float3 a){return a/length(a);}
float sign(float x){return x>0?1.f:x<0?-1.f:0.f;}
float3 dx,dy; float dhx,dhy;
float3 dfdx(float3){return dx;} float3 dfdy(float3){return dy;}
float dfdx(float){return dhx;} float dfdy(float){return dhy;}
float shade(const float3 up,const float3 geometricNormal,const float3 n,float bump,bool select){
 const float3 p{};const float relief=0;
 ${msl.replace(basis[0],'const float3 reliefBase=select ? geometricNormal:n;')}
 return micro;
}
int main(){
 std::cout<<std::setprecision(10);
 float3 up,n;float bump;
 while(std::cin>>dx.x>>dx.y>>dx.z>>dy.x>>dy.y>>dy.z>>up.x>>up.y>>up.z>>n.x>>n.y>>n.z>>dhx>>dhy>>bump){
    float3 geometricNormal=normalize(cross(dx,dy));
    geometricNormal=geometricNormal*(geometricNormal.y<0?-1.f:1.f);
    std::cout<<shade(up,geometricNormal,normalize(n),bump,true)<<' '<<shade(up,geometricNormal,normalize(n),bump,false)<<'\\n';
 }
}
`);
 execFileSync(process.env.CXX||'c++',['-std=c++17','-O2','-ffp-contract=off',cpp,'-o',exe]);
 const rows=[];
 const norm=v=>v.map(x=>x/Math.hypot(...v));
 for(const sx of [-2.3,-.8,0,.6,1.9])for(const sy of [-1.65,-.25,0,.4,2.8])
  for(const [dx,dz] of [[.04,.11],[.75,1.2],[12,14],[65,90]])
   for(const up of [[0,1,0],norm([.18,.86,.36]),norm([-.3,.65,.48])])
    for(const approx of [[0,1,0],norm([-.25,.8,.6]),norm([.7,.7,-.2])])
     for(const [x,y] of [[0,0],[.01,.03],[-.3,.7],[.28,-.39],[1.1,.5]])
      for(const bump of [.06,.21,.34])rows.push([dx,dx*sx,0,0,dz*sy,dz,...up,...approx,x,y,bump]);
 const lines=execFileSync(exe,{input:rows.map(x=>x.join(' ')).join('\n'),encoding:'utf8'}).trim().split('\n');
 assert.equal(lines.length,rows.length);
 let max=0,oldMax=0,oldChanged=0;
 rows.forEach((r,i)=>{
    const want=evalSource(r),[value,old]=lines[i].split(' ').map(Number);
    assert([want,value,old].every(Number.isFinite),JSON.stringify({i,want,value,old,r}));
    max=Math.max(max,Math.abs(want-value));oldMax=Math.max(oldMax,Math.abs(want-old));
    if(Math.abs(want-old)>.015)oldChanged++;
 });
 assert(max<1e-6,max);assert(oldMax>.05,oldMax);assert(oldChanged>1000,oldChanged);
 console.log(`${rows.length} compiled procedural-bump cases vs the pinned Three view-space derivative; max ${max}, previous material basis differed up to ${oldMax} on synthetic slopes (${oldChanged} > .015), four host admissions and three unchanged preprocessor baselines. Original macro BRDF unaffected. No GPU imagery claim.`);
} finally {rmSync(d,{recursive:true,force:true});}
