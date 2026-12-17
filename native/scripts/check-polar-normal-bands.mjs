/* Source packed terrain-normal input, not an Apple render or lighting score. */
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {biomeShader} from './terrain-biome-source.mjs';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const source=read('src/world/streaming/dem-stitcher.ts');
assert.match(read('src/world/world-constants.ts'),/export const MID_DEM_SIZE = 1024;/);
assert.match(read('src/world/world-constants.ts'),/export const BASE_DEM_SIZE = 1024;/);
const demSampler=read('src/world/terrain/terrain-dem-sampler.ts');
assert.match(demSampler,/const uvMid = clamp\(xz\.sub\(uMidBounds\.xy\)\.mul\(uMidBounds\.z\), vec2\(0\.0008\), vec2\(0\.9992\)\);/);
assert.match(demSampler,/texture\(midDemTex, demUv\(uvMid, MID_DEM_SIZE\)\)\.level\(float\(0\)\)/);
assert.match(demSampler,/const farMid = mix\(farSample, midSample, wMid\);/);
const packed=source.slice(source.indexOf('const HEIGHT_LUT_MIN'),source.indexOf('type DemCache'))
 +source.slice(source.indexOf('export function sweepShelfForward'));
const clamp=(x,a,b)=>Math.min(b,Math.max(a,x));
const toHalfFloat=x=>{
 if(x===0)return 0;const a=Math.abs(x),e=Math.floor(Math.log2(a));
 return (x<0?32768:0)+(e+15)*1024+Math.floor((a/2**e-1)*1024);
};
const bake=new Function('THREE','clampCPU','OPEN_OCEAN_BED_Y',strip(packed).replaceAll('export ','')
 +';return (h,out,n,span)=>{if(h.some(x=>x<=0)){const tmp=new Float32Array(h.length);sweepShelfForward(h,tmp,n,span,0,n);sweepShelfBackward(h,tmp,n,span,0,n)}packDemGridToHalfFloat(h,out,n,span)};')({DataUtils:{toHalfFloat}},clamp,-46);
const geo=read('src/world/geo-math.ts');
const shot=geo.slice(geo.indexOf('export function clampCPU'),geo.indexOf('export interface ArchipelagoMasks'))+
 geo.slice(geo.indexOf('export function evaluatePolarElevation'),geo.indexOf('export function classifyRegionFromGeo'));
const elevation=new Function(strip(shot).replaceAll('export ','')+'\nreturn evaluatePolarElevation;')();
const cli='native/.build/debug/TailfinMetal',n=256,words=n*n*4;
let verified=0,normalWords=0,highMidWords=0,maxHeightDelta=0,highLaunches=0,highRefusals=0;
let highNormalLaunches=0,highSunLaunches=0,midSlopeSites=0,maxSlopeAngle=0;
let farWords=0,farLaunches=0,farRefusals=0,packedLandLaunches=0,packedLandRefusals=0;const farQuadrants=[];
for(const [mode,latitude] of [['arctic',88],['antarctic',-88]]) {
 const output=execFileSync(cli,['--check-polar-normal-bands',mode],{maxBuffer:4*1024*1024});
 assert.equal(output.length,words*3*2);
 for(const [i,[span,cx,cz]] of [[220000,0,0],[64000,0,-9000],[32640,0,0]].entries()){
   const heights=new Float32Array(n*n),expected=new Uint16Array(words);
   const a=cx-span/2,b=cz-span/2,step=span/(n-1);
   for(let y=0;y<n;y++)for(let x=0;x<n;x++)heights[y*n+x]=elevation(latitude,a+x*step,b+y*step);
   bake(heights,expected,n,span);
   const got=output.subarray(i*words*2,(i+1)*words*2);
   assert(got.equals(Buffer.from(expected.buffer)),mode+' band '+i);
   assert(expected.some((v,k)=>k%4===1&&v!==0));assert(expected.some((v,k)=>k%4===2&&v!==0));
   verified+=words;normalWords+=words/2;
 }
 const hi=1024,total=hi*hi,span=64000,x0=-32000,z0=-41000,cut=span/(hi-1);
 const input=new Float32Array(total),prediction=new Uint16Array(total*4);
 for(let y=0;y<hi;y++)for(let x=0;x<hi;x++)input[y*hi+x]=elevation(latitude,x0+x*cut,z0+y*cut);
 bake(input,prediction,hi,span);
 const packedMid=execFileSync(cli,['--check-polar-packed-mid',mode],{maxBuffer:10*1024*1024,timeout:120000});
 assert(packedMid.equals(Buffer.from(prediction.buffer)),mode+' whole source-resolution mid');
 highMidWords+=prediction.length;
 const extent=220000,step=extent/(hi-1);
 for(let j=0;j<hi;j++)for(let i=0;i<hi;i++)input[j*hi+i]=elevation(latitude,-extent/2+i*step,-extent/2+j*step);
 bake(input,prediction,hi,extent);
 const packedFar=execFileSync(cli,['--check-polar-packed-far',mode],{maxBuffer:10*1024*1024,timeout:120000});
 assert(packedFar.equals(Buffer.from(prediction.buffer)),mode+' whole source-resolution far');
 farWords+=prediction.length;
 const old=output.subarray(words*2,words*4);
 const decoded=(v)=>{const f=(v&1023)/1024,e=(v>>>10)&31;return (v&32768?-1:1)*(e===0?f/16384:(1+f)*2**(e-15));};
 function at(bytes,side,u,v,channel=0){
   const p=u*(side-1),q=v*(side-1),x=Math.floor(p),z=Math.floor(q),fx=p-x,fz=q-z;
   const read=(i,j)=>decoded(bytes.readUInt16LE((j*side+i)*8+channel*2));
   const a=read(x,z)*(1-fx)+read(x+1,z)*fx,b=read(x,z+1)*(1-fx)+read(x+1,z+1)*fx;
   const h=a*(1-fz)+b*fz;
   return channel===0?Math.max(0,h):h;
 }
 const quad=[];
 for(const v of [.25,.75])for(const u of [.25,.75]){
   const x=Math.floor(u*hi-.5),z=Math.floor(v*hi-.5);
   quad.push(([0,1,hi,hi+1].reduce((sum,offset)=>sum+decoded(packedFar.readUInt16LE((z*hi+x+offset)*8)),0))/4);
 }
 farQuadrants.push({mode,minElevation:Math.min(...quad),quadrants:quad});
 const normal=(bytes,side,u,v)=>{
   const x=at(bytes,side,u,v,1),z=at(bytes,side,u,v,2),y=Math.sqrt(Math.max(.02,1-x*x-z*z));
   const len=Math.hypot(x,y,z);return [x/len,y/len,z/len];
 };
 for(let z=1;z<49;z++)for(let x=1;x<49;x++) {
   const u=.16+x*.013,v=.16+z*.013;
   maxHeightDelta=Math.max(maxHeightDelta,Math.abs(at(old,n,u,v)-at(packedMid,hi,u,v)));
   const a=normal(old,n,u,v),b=normal(packedMid,hi,u,v);
   const d=a.reduce((sum,x,k)=>sum+x*b[k],0),angle=Math.acos(clamp(d,-1,1))*180/Math.PI;
   maxSlopeAngle=Math.max(maxSlopeAngle,angle);midSlopeSites++;
 }
 const flag='--check-polar-atmosphere-option',polar=['--polar-surface',mode,'--renderer','experimental-hdr'],
  wide=['--polar-coverage','original-browser'],option=['--polar-macro-normals','original-browser'];
 assert.equal(JSON.parse(execFileSync(cli,[flag,...polar,...wide,...option])).normals,true);
 assert.equal(JSON.parse(execFileSync(cli,[flag,...polar,...wide])).normals,false);
 assert.equal(spawnSync(cli,[flag,...polar,...option]).status,1);
 const high=['--polar-packed-mid','original-browser'],cloud=['--cloud-field','original'],sun=['--polar-terrain-sun','original-browser'];
 assert.equal(JSON.parse(execFileSync(cli,[flag,...polar,...wide,...cloud])).packedMid,undefined);
 const highOnly=JSON.parse(execFileSync(cli,[flag,...polar,...wide,...cloud,...high]));
 assert.equal(highOnly.packedMid,true);assert.equal(highOnly.normals,false);highLaunches++;
 assert.deepEqual(JSON.parse(execFileSync(cli,[flag,...polar,...wide,...cloud,...high,...option])),{...highOnly,normals:true});
 highNormalLaunches++;
 assert.deepEqual(JSON.parse(execFileSync(cli,[flag,...polar,...wide,...cloud,...high,...option,...sun])),{...highOnly,normals:true,terrainSun:true});
 highSunLaunches++;
 const profile=['--polar-detail-profile','original-browser'],detail=['--polar-packed-detail','original-browser'],far=['--polar-packed-far','original-browser'];
 const base=[...polar,...wide,...cloud,...high,...profile,...detail,...option];
 const res={...highOnly,normals:true,detailProfile:true,packedDetail:true,packedFar:true};
 assert.deepEqual(JSON.parse(execFileSync(cli,[flag,...base,...far])),res);farLaunches++;
 const land=['--polar-land-material','original-browser'];
 if(mode==='antarctic') {
   assert.deepEqual(JSON.parse(execFileSync(cli,[flag,...base,...far,...sun,...land])),{...res,terrainSun:true,landMaterial:true});
   packedLandLaunches++;
 } else {
   const r=spawnSync(cli,[flag,...base,...far,...sun,...land],{encoding:'utf8'});
   assert.equal(r.status,1);assert.equal(r.stdout,'');packedLandRefusals++;
 }
 for(const invalid of [[...base,...far,...land],[...base,...far,...sun,...land,...land],[...base,...sun,...land]]) {
   const r=spawnSync(cli,[flag,...invalid],{encoding:'utf8'});assert.equal(r.status,1);assert.equal(r.stdout,'');packedLandRefusals++;
 }
 for(const opts of [[...base,...far,...far],[...polar,...wide,...cloud,...far],[...polar,...wide,...cloud,...high,...profile,...far],
  [...base,...far,'--polar-rebase','original-browser'],
  [...base,...far,'--polar-arctic-water','original-browser']]){
   const r=spawnSync(cli,[flag,...opts],{encoding:'utf8'});assert.equal(r.status,1);assert.equal(r.stdout,'');farRefusals++;
 }
 for(const invalid of [[...polar,...wide,...high],[...polar,...cloud,...high],
   [...polar,...wide,...cloud,...high,...high],[...polar,...wide,...cloud,...high,...sun],
   [...polar,...wide,...cloud,...high,...option,...sun,'--polar-land-material','original-browser'],
   [...polar,...wide,...cloud,...high,'--polar-origin',(latitude>0?'88':'-88')+',90','--polar-rebase','original-browser'],
   [...polar,...wide,...cloud,...high,'--polar-arctic-water','original-browser']]){
   const r=spawnSync(cli,[flag,...invalid],{encoding:'utf8'});assert.equal(r.status,1);assert.equal(r.stdout,'');highRefusals++;
 }
}
const original=read('src/world/terrain/terrain-shader.ts');
assert.match(original,/const ny = sqrt\(max\(float\(1\.0\)\.sub\(nx\.mul\(nx\)\)\.sub\(nz\.mul\(nz\)\), float\(0\.02\)\)\)/);
const shader=readFileSync('native/Sources/TailfinMetal/PolarMacroNormalMetal.swift','utf8');
assert.match(shader,/normalize\(float3\(slope\.x,sqrt\(max\(1\.f-dot\(slope,slope\),\.02f\)\),slope\.y\)\)/);
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(host,/if polarNormals,palette != nil \{[^]*surface\.heights === samples,blend==nil[^]*terrainCascade\.sourceNormalTextures/);
assert.match(host,/const float3 landNormal=polarMacroNormal\(polarSlope\);/);
const metal=readFileSync('native/Sources/TailfinMetal/TerrainCascadeMetal.swift','utf8');
assert.match(metal,/init\(relocatingPolar old:[^]*sourceNormalTextures=old\.sourceNormalTextures/);
const highSource=readFileSync('native/Sources/TailfinMetal/PolarPackedMidBand.swift','utf8');
assert.match(highSource,/dem\.sample\(linear,\(uv\*1023\.f\+\.5f\)\/1024\.f,level\(0\)\)\.r/);
assert.match(host,/if\(m>0\.f\) h=mix\(h,polarPackedMidHeight\(xz,rings\.mid,polarPackedMidDEM\),m\);[^]*if\(d>0\.f\) h=mix\(h,ringHeight/);
assert.match(host,/staged\.matches\(kind:kind,mid:mid,gpu:gpu\)[^]*self\.polarPackedMid=packedMid/);
assert.match(host,/encoder\.setVertexTexture\(polarPackedMid\.texture,index:PolarPackedMidShader\.slot\)/);
assert.match(host,/var middleNormal=textures\[1\][^]*polarPackedMid\.matches\(kind:kind,mid:mid,gpu:gpu\)[^]*middleNormal=polarPackedMid\.texture/);
assert.match(host,/zip\(\[packedFarTexture \?\? textures\[0\],middleNormal,packedDetailTexture \?\? textures\[2\]\],PolarMacroNormalMetal\.slots\)/);
const farShader=readFileSync('native/Sources/TailfinMetal/PolarPackedFarBand.swift','utf8');
const oldBiome=biomeShader(readFileSync('native/Sources/TailfinMetal/TerrainBiomeMetal.swift','utf8'));
assert.equal(createHash('sha256').update(oldBiome).digest('hex'),'f56f64621c00350bfab75ed28023465e137d6f54a06c604f45176b0ee877c9c8');
assert.match(demSampler,/const baseRaw = texture\(baseDemTex, demUv\(uvBase, BASE_DEM_SIZE\)\)\.level\(float\(0\)\)/);
assert.match(demSampler,/const outerShelfH = mix\(float\(14\.0\), float\(18\.0\)\.add\(outerFbm\.mul\(135\.0\)\), outerDecay\)/);
assert.match(farShader,/uv\*\(1023\.f\/1024\.f\)\+\(\.5f\/1024\.f\)/);
assert.match(farShader,/const float inland=smoothstep\(-12\.f,4\.f,min\(min\(q00,q10\),min\(q01,q11\)\)\);/);
assert.match(farShader,/const float outer=mix\(-46\.f,outerShelf,inland\);\s*return mix\(float4\(outer,0\.f,0\.f,smoothstep\(-1\.f,1\.f,outer\)\),base,inBase\);/);
assert.match(host,/polarPackedFarHeight\(xz,p.grid,polarPackedFarDEM,polarShelfPhase\)/);
assert.match(host,/const float farH=polarPackedFarHeight\(mapXZ,p.grid,polarNormalFar,polarShelfPhase\);/);
assert.match(host,/const float polarHeight=mix\(mix\(farH,midH,polarMidWeight\),nearH,polarNearWeight\);/);
assert.match(host,/polarPackedFar && !polarLandMaterial \? TerrainBiomeMetal\.noise/);
const landHeight=readFileSync('native/Sources/TailfinMetal/PolarLandMaterialMetal.swift','utf8');
assert.match(landHeight,/n==1536\.f \? uv\*\(1535\.f\/1536\.f\)\+\(\.5f\/1536\.f\):\(uv\*\(n-1\.f\)\+\.5f\)\/n/);
assert.match(host,/guard let staged,staged.matches\(kind,coverage:next,gpu:gpu\)[^]*self.polarPackedFar=packedFar/);
assert.match(host,/encoder\.setVertexTexture\(packedFarTexture,index:PolarPackedFarShader\.slot\)/);
assert.equal(farWords,8388608);assert(farQuadrants[0].minElevation<0);assert(farQuadrants[1].minElevation>4);
assert(maxHeightDelta>1);assert(maxSlopeAngle>.1);assert.equal(midSlopeSites,4608);
console.log(JSON.stringify({rendered:false,provider:false,originalPackedWords:verified,originalSlopeWords:normalWords,
  opaqueThreeRingSets:2,highMidWords,maxHeightDeltaMetres:maxHeightDelta,highLaunches,highRefusals,highNormalLaunches,highSunLaunches,midSlopeSites,maxMiddleSlopeDifferenceDegrees:maxSlopeAngle,farWords,farLaunches,farRefusals,packedLandLaunches,packedLandRefusals,farQuadrants}));
