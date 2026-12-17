/* Whole procedural holdover origin shifts against pinned original geographic charts. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const code=execFileSync('git',['show',pin+':src/world/geo-math.ts'],{encoding:'utf8'});
const clip=(a,b)=>{const lo=code.indexOf(a),hi=code.indexOf(b,lo+1);assert(lo>=0&&hi>lo);return code.slice(lo,hi);};
const constants='const DEG2RAD=Math.PI/180,EARTH_CIRCUMFERENCE_M=40075016.68557849,METERS_PER_LAT_DEG=EARTH_CIRCUMFERENCE_M/360,MAX_WEB_MERCATOR_LAT=85.05112878,POLAR_FALLBACK_LAT=85.05;';
const source=clip('export function clampCPU','export interface ArchipelagoMasks')+clip('export function wrapLongitudeDeg','export function evaluatePolarElevation');
const {chart,where,reproject}=new Function(constants+strip(source,{mode:'strip'}).replaceAll('export function ','function ')+
 '\nreturn {chart:createGlobalGeoTransform,where:worldToGeo,reproject:createWorldReprojection};')();

const cli='native/.build/debug/TailfinMetal';
const run=(...a)=>JSON.parse(execFileSync(cli,a,{encoding:'utf8'}));
const swift=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(swift,/shiftWide\(chart:chart,flight:flight,holding:coverage\)[^]*surface\.relocated\(shifted\.rings\.far\.surface,gpu:gpu\)[^]*TerrainCascadeMetal\(relocatingPolar:prior,to:shifted\.rings,gpu:gpu\)[^]*polarPatchChangedChart=true/);
assert.match(swift,/kind\.expanded\(point:point,direction:direction,previous:prior,rebuildChart:rebuild,\s*detailIntent:intent,warp:dueToWarp\)[^]*self\.resetGeneration==token,!Task\.isCancelled[^]*self\.polarPatchChangedChart==rebuild,self\.polarDetailWarp==warp[^]*if rebuild \{self\.polarPatchChangedChart=false;self\.polarPackedShelfPhase = \.zero\}\s*if PolarSurface\.invalidatesCloudHistory\(rebuild:rebuild,detail:self\.polarDetailProfile,[^]*original:self\.sourceCloudHistory\) \{\s*self\.invalidateLayerHistory=true/);
let holds=0,renewals=0,bands=0,error=0;
for(const [sign,kind] of [[1,'arctic'],[-1,'antarctic']]){
 const anchor=[sign*88.2,179.97],orig=chart(...anchor),args=['--check-polar-coverage-rebase',kind,anchor.join(',')];
 const replacement=run('--check-polar-coverage',kind,'0','0','0','-1').initial;
 for(const [x,z] of [[-36397.2,2820],[34613.1,-4102]]){
   const proof=run(...args,String(x),String(z),'7000'),loc=where(orig,x,z);
   assert.equal(proof.rendered,false);assert.equal(proof.provider,false);
   assert.equal(proof.shifted,true);assert.equal(proof.unchangedMotion,true);
   assert.deepEqual(proof.position,[0,7000,0]);
   const delta=Math.max(Math.abs(proof.chart[0]-loc.lat),Math.abs(proof.chart[1]-loc.lon));
   assert(delta<1e-11);error=Math.max(error,proof.groundError);assert(proof.groundError<1e-7);
   assert.equal(proof.held.length,3);assert.equal(proof.rebuilt.length,3);
   for(const [i,held] of proof.held.entries()){
     const before=proof.before[i],built=proof.rebuilt[i],start=replacement[i].source;
     assert.equal(held.heightSHA256,before.heightSHA256);
     assert.equal(held.rgbaSHA256,before.rgbaSHA256);
     assert.equal(held.generation,before.generation);
     assert.equal(held.spacing,before.spacing);assert.equal(held.grid,before.grid);
     assert.equal(held.originX,before.originX-x);assert.equal(held.originZ,before.originZ-z);
     assert.equal(built.heightSHA256,start.heightSHA256);assert.equal(built.rgbaSHA256,start.rgbaSHA256);
     assert(built.generation>held.generation);assert.notEqual(built.heightSHA256,held.heightSHA256);
     bands++;
   }
   renewals++;
 }
 for(const [x,z,alt] of [[30000,0,7000],[34000,0,0]]){
   const proof=run(...args,...[x,z,alt].map(String));
   assert.equal(proof.shifted,false);assert.deepEqual(proof.position,[x,alt,z]);
   assert.deepEqual(proof.before,proof.held);assert.equal(proof.rebuilt,undefined);
   holds++;
 }
}
const wrong=spawnSync(cli,['--check-polar-coverage-rebase','arctic','-88.2,180','34000','3000','7000'],{encoding:'utf8'});
assert.equal(wrong.status,1);assert.equal(wrong.stdout,'');
console.log(JSON.stringify({rendered:false,provider:false,shiftedThreeRingSets:renewals,identicalHeldBands:bands,
 coveredRenewals:renewals,heldShortOrLow:holds,maxGroundDifference:error}));
