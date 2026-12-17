/* Source packed terrain-normal input, not an Apple render or lighting score. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const source=read('src/world/streaming/dem-stitcher.ts');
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
let verified=0,normalWords=0;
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
 const flag='--check-polar-atmosphere-option',polar=['--polar-surface',mode,'--renderer','experimental-hdr'],
  wide=['--polar-coverage','original-browser'],option=['--polar-macro-normals','original-browser'];
 assert.equal(JSON.parse(execFileSync(cli,[flag,...polar,...wide,...option])).normals,true);
 assert.equal(JSON.parse(execFileSync(cli,[flag,...polar,...wide])).normals,false);
 assert.equal(spawnSync(cli,[flag,...polar,...option]).status,1);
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
console.log(JSON.stringify({rendered:false,provider:false,originalPackedWords:verified,originalSlopeWords:normalWords,opaqueThreeRingSets:2}));
