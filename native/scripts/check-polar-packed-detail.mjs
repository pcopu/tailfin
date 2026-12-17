/* Literal pinned source packing and sealed-profile admission, not an Apple draw. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';

const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
function cut(s,a,b){const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);}
const constants=read('src/world/world-constants.ts');
assert.match(constants,/export const DETAIL_DEM_SIZE = 1536;/);
assert.match(constants,/export const DETAIL_WINDOW_LOW_M = 14_000;/);
assert.match(constants,/export const DETAIL_FORWARD_BIAS_LOW_M = 6_000;/);
const sourceSampler=read('src/world/terrain/terrain-dem-sampler.ts');
assert.match(sourceSampler,/return uv.mul\(\(size - 1\) \/ size\).add\(0.5 \/ size\)/);
assert.match(sourceSampler,/texture\(detailDemTex, demUv\(uvDetail, DETAIL_DEM_SIZE\)\)\.level\(float\(0\)\)/);
assert.match(sourceSampler,/return mix\(farMid, detailSample, wDetail\);/);
const originalNormal=read('src/world/terrain/terrain-shader.ts');
assert.match(originalNormal,/const ny = sqrt\(max\(float\(1\.0\)\.sub\(nx\.mul\(nx\)\)\.sub\(nz\.mul\(nz\)\), float\(0\.02\)\)\)/);
const layout=read('src/world/streaming/tile-layout.ts'),pump=read('src/world/streaming/cascade-pump.ts');
assert.match(layout,/window:\s*920/);
const snap=new Function(strip(cut(pump,'export function snapCoord','function overlapsTile'))
 .replace('export ','')+';return snapCoord;')();
const packSource=read('src/world/streaming/dem-stitcher.ts');
const packed=cut(packSource,'const HEIGHT_LUT_MIN','type DemCache')+
 packSource.slice(packSource.indexOf('export function sweepShelfForward'));
const clip=(x,a,b)=>Math.min(b,Math.max(a,x));
// Three r187 DataUtils source conversion truncates, unlike JS f16round.
const half=x=>{
 if(x===0)return 0;const a=Math.abs(x),e=Math.floor(Math.log2(a)),sgn=x<0?32768:0;
 return sgn+(e<-14?Math.floor(a*2**24):(e+15)*1024+Math.floor((a/2**e-1)*1024));
};
const pack=new Function('THREE','clampCPU','OPEN_OCEAN_BED_Y',strip(packed).replaceAll('export ','')
 +';return (h,out,n,span)=>{if(h.some(x=>x<=0)){const tmp=new Float32Array(h.length);sweepShelfForward(h,tmp,n,span,0,n);sweepShelfBackward(h,tmp,n,span,0,n)}packDemGridToHalfFloat(h,out,n,span)};')({DataUtils:{toHalfFloat:half}},clip,-46);
const geo=read('src/world/geo-math.ts');
const analytic=new Function(strip(cut(geo,'export function clampCPU','export interface ArchipelagoMasks')+
 cut(geo,'export function evaluatePolarElevation','export function classifyRegionFromGeo')).replaceAll('export ','')+
 ';return evaluatePolarElevation;')();

const n=1536,cli='native/.build/debug/TailfinMetal',check='--check-polar-atmosphere-option',cases=[];
let words=0,admissions=0,refusals=0,sites=0,maxGeometryDelta=0,drySlopeSites=0,maxSlopeDegrees=0;
for(const [cap,lat] of [['arctic',88],['antarctic',-88]]){
 const launch=['--polar-surface',cap,'--renderer','experimental-hdr','--cloud-field','original','--polar-coverage','original-browser'];
 const opt=['--polar-packed-detail','original-browser'],mid=['--polar-packed-mid','original-browser'],
   profile=['--polar-detail-profile','original-browser'],norm=['--polar-macro-normals','original-browser'],
   land=['--polar-land-material','original-browser'],sun=['--polar-terrain-sun','original-browser'];
 const run=opts=>JSON.parse(execFileSync(cli,[check,...opts]));
 const control=run([...launch,...mid,...profile]);
 assert.equal(control.packedMid,true);assert.equal(control.packedDetail,undefined);
 assert.deepEqual(run([...launch,...mid,...profile,...opt]),{...control,packedDetail:true});admissions++;
 assert.deepEqual(run([...launch,...mid,...profile,...opt,...norm,...sun]),{...control,packedDetail:true,normals:true,terrainSun:true});admissions++;
 for(const opts of [[...launch,...opt],[...launch,...opt,...mid],[...launch,...opt,...profile],
                    [...launch,...opt,...mid,...profile,...opt],
                    [...launch,...opt,...mid,...profile,'--polar-arctic-water','original-browser'],
                    [...launch,...opt,...mid,...profile,...norm,...sun,...land],
                    [...launch,...opt,...mid,...profile,'--polar-origin',lat+',90','--polar-rebase','original-browser']]){
   const t=spawnSync(cli,[check,...opts],{encoding:'utf8'});
   assert.equal(t.status,1);assert.equal(t.stdout,'');refusals++;
 }
 for(const [name,span,center] of [['standard',14000,[0,-6000]],['lens',920,[snap(2175,64),snap(-1725,64)]]]){
   const raw=execFileSync(cli,['--check-polar-packed-detail',cap,name],{maxBuffer:20*1024*1024,timeout:120000});
   assert.equal(raw.length,n*n*8);
   const [ox,oz]=center.map(x=>x-span/2),step=span/(n-1),h=new Float32Array(n*n),out=new Uint16Array(n*n*4);
   for(let j=0;j<n;j++)for(let i=0;i<n;i++)h[j*n+i]=analytic(lat,ox+i*step,oz+j*step);
   pack(h,out,n,span);
   assert(raw.equals(Buffer.from(out.buffer)),cap+' '+name+' source payload');
   words+=out.length;
   const coarse=new Float32Array(256**2),low=new Uint16Array(256**2*4),smallStep=span/255;
   for(let j=0;j<256;j++)for(let i=0;i<256;i++)coarse[j*256+i]=analytic(lat,ox+i*smallStep,oz+j*smallStep);
   pack(coarse,low,256,span);
   const small=new DataView(low.buffer),big=new DataView(raw.buffer,raw.byteOffset,raw.byteLength);
   function sample(data,side,u,v,channel=0){
     const round=Math.fround,pair=t=>round(round(round(clip(t,.0008,.9992))*round((side-1)/side))+round(.5/side));
     const p=round(round(pair(u)*side)-.5),q=round(round(pair(v)*side)-.5),
       x=Math.floor(p),y=Math.floor(q),a=p-x,b=q-y;
     const t=(i,j)=>data.getFloat16(8*(j*side+i)+channel*2,true);
     const sampled=((1-a)*t(x,y)+a*t(x+1,y))*(1-b)+((1-a)*t(x,y+1)+a*t(x+1,y+1))*b;
     return channel===0?Math.max(0,sampled):sampled;
   }
   function normal(data,side,u,v){
     const x=sample(data,side,u,v,1),z=sample(data,side,u,v,2),y=Math.sqrt(Math.max(.02,1-x*x-z*z)),l=Math.hypot(x,y,z);
     return [x/l,y/l,z/l];
   }
   let max=0,changed=0,dry=0,slope=0;
   for(let j=1;j<=49;j++)for(let i=1;i<=49;i++){
     const u=.16+.013*i,v=.16+.013*j,
       d=Math.abs(sample(small,256,u,v)-sample(big,n,u,v));
     changed+=Number(d>.03);max=Math.max(max,d);sites++;
     if(sample(small,256,u,v)>0 && sample(big,n,u,v)>0){
       const a=normal(small,256,u,v),b=normal(big,n,u,v);
       const angle=Math.acos(clip(a.reduce((sum,x,j)=>sum+x*b[j],0),-1,1))*180/Math.PI;
       slope=Math.max(slope,angle);dry++;
     }
   }
   maxGeometryDelta=Math.max(maxGeometryDelta,max);drySlopeSites+=dry;maxSlopeDegrees=Math.max(maxSlopeDegrees,slope);
   cases.push({cap,name,span,center,geometrySitesOver3cm:changed,max,drySlopeSites:dry,maxSlopeDegrees:slope});
 }
}
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const metal=readFileSync('native/Sources/TailfinMetal/PolarPackedDetailBand.swift','utf8');
const slopes=readFileSync('native/Sources/TailfinMetal/PolarMacroNormalMetal.swift','utf8');
assert.match(slopes,/n==1536\.f \? uv\*\(1535\.f\/1536\.f\)\+\(\.5f\/1536\.f\):\(uv\*\(n-1\.f\)\+\.5f\)\/n/);
assert.match(slopes,/packed\.sample\(linear,centered,level\(0\)\)\.yz/);
assert.match(metal,/texture\(23\)/);assert.match(metal,/uv\*\(1535\.f\/1536\.f\)\+\(\.5f\/1536\.f\)/);
assert.match(host,/if\(m>0\.f\) h=mix\(h,polarPackedMidHeight[^]*if\(d>0\.f\) h=mix\(h,polarPackedDetailHeight\(xz,rings\.detail,polarPackedDetailDEM\),d\);/);
assert.match(host,/staged\.matches\(kind,coverage:next,gpu:gpu\)[^]*self\.polarCoverage=next;[^]*self\.polarPackedDetail=packedDetail/);
assert.match(host,/if initialPolarPackedDetail != nil \{[^]*PolarBandReuse\.matches\(near\.surface,ring:actual\),[^]*polarPackedDetail\.matches\(kind,coverage:coverage,gpu:gpu\)[^]*packedDetailTexture=polarPackedDetail\.texture/);
assert.match(host,/if let packedDetailTexture \{\s*encoder\.setVertexTexture\(packedDetailTexture,index:PolarPackedDetailShader\.slot\)/);
assert.match(host,/zip\(\[packedFarTexture \?\? textures\[0\],middleNormal,packedDetailTexture \?\? textures\[2\]\],PolarMacroNormalMetal\.slots\)/);
assert.match(host,/polarPackedDetail=initialPolarPackedDetail\n            polarLiveIntent=nil/);
assert.equal(cases.length,4);assert(maxGeometryDelta>.03);assert(drySlopeSites>2000&&maxSlopeDegrees>.05);
console.log(JSON.stringify({rendered:false,provider:false,admissions,refusals,exactPackedWords:words,geometrySites:sites,maxGeometryDelta,drySlopeSites,maxSlopeDegrees,cases}));
