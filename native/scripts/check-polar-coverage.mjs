/* Actual procedural far/mid materialization against pinned original geometry and color. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {stripTypeScriptTypes} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=path=>execFileSync('git',['show',pin+':'+path],{encoding:'utf8'});
const geo=source('src/world/geo-math.ts'),atlas=source('src/world/streaming/atlas-compositor.ts');
const world=source('src/world/world-constants.ts'),pump=source('src/world/streaming/cascade-pump.ts');
const portion=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i+1);assert(i>=0&&j>i);return s.slice(i,j);};
const ref=portion(geo,'export function clampCPU','export interface ArchipelagoMasks')
  +portion(geo,'export function wrapLongitudeDeg','export function evaluatePolarElevation')
  +portion(geo,'export function evaluatePolarElevation','export function classifyRegionFromGeo')
  +portion(atlas,'function paintPolarFallbackAtlas','// Fade only the boundaries')
  +portion(pump,'export function snapCoord','function overlapsTile');
const constants='const DEG2RAD=Math.PI/180,EARTH_CIRCUMFERENCE_M=40075016.68557849,METERS_PER_LAT_DEG=EARTH_CIRCUMFERENCE_M/360,MAX_WEB_MERCATOR_LAT=85.05112878,POLAR_FALLBACK_LAT=85.05;';
const {elevation,paint,snap}=new Function('TILE_PX',constants+stripTypeScriptTypes(ref,{mode:'strip'}).replaceAll('export function ','function ')
  +'\nreturn {elevation:evaluatePolarElevation,paint:paintPolarFallbackAtlas,snap:snapCoord};')(256);
const number=k=>Number(world.match(new RegExp('export const '+k+' = ([\\d_]+);'))[1].replaceAll('_',''));
const FS=number('FAR_WINDOW_METERS'),MS=number('MID_WINDOW_METERS'),BT=number('MID_FORWARD_BIAS_M');
const MT=number('MID_RECENTER_THRESHOLD_M'),FT=number('FAR_RECENTER_THRESHOLD_M');
const cli='native/.build/debug/TailfinMetal';
const run=(...a)=>JSON.parse(execFileSync(cli,a,{encoding:'utf8'}));
const hash=b=>createHash('sha256').update(b).digest('hex');
const side=256,nearStep=8192;
const swift=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const transition=portion(swift,'    private func preparePolarCoverage(','    private func prepareWorldSurface(');
assert.match(transition,/self\.resetGeneration==token,!Task\.isCancelled[^]*next\.rings\.flightHeight\(at:here\)[^]*self\.flight\.position\.y>max\(0,ground\)[^]*prior\.rings\.flightHeight\(at:here\) != nil[^]*try TerrainCascadeMetal\(next\.rings,gpu:gpu,polarNormals:self\.polarNormals\)[^]*self\.terrainCascade=cascade/);
assert.match(swift,/adaptiveCascades:adaptiveCascades,clipmap:clipmap \|\| polarWide != nil \|\| mapzenWidePolar,nasaNight:nasaNight/);
assert.match(swift,/if\(outsideClipmapData\(s\.world\.xz,p\)\) discard_fragment\(\);/);
let heights=0,colors=0;const seen=new Set();
function check(vis,center,span,latitude) {
  const key=[...center,span,latitude].join(',');
  const grid=vis.source;
  assert.equal(grid.grid,side);assert.equal(vis.span,span);assert.equal(grid.demZoom,0);assert.equal(grid.colorZoom,0);
  const [cx,cz]=center,r={minX:cx-span/2,maxX:cx+span/2,minZ:cz-span/2,maxZ:cz+span/2};
  assert.equal(grid.spacing,span/(side-1));
  assert.equal(grid.originX,r.minX);assert.equal(grid.originZ,r.minZ);
  if(seen.has(key))return;
  const dem=Buffer.alloc(side*side*4),data=new Uint8ClampedArray(dem.length);
  paint({drawImage(){}},side,r,latitude,{ctx:{putImageData(){}},img:{data},canvas:{}});
  for(let y=0;y<side;y++)for(let x=0;x<side;x++)
    dem.writeFloatLE(elevation(latitude,r.minX+x*grid.spacing,r.minZ+y*grid.spacing),4*(y*side+x));
  assert.equal(grid.heightSHA256,hash(dem));
  assert.equal(grid.rgbaSHA256,hash(data));
  seen.add(key);heights+=side*side;colors+=data.length;
}
const origin=(x,z,p)=>[snap(x,p),snap(z,p)];
for(const [mode,latitude] of [['arctic',88],['antarctic',-88]]) {
 const start=[0,0],oldMid=[0,-BT];
 for(const [x,z,vx,vz] of [[0,0,0,-1],[24_000,0,1,0],[-31_000,18_000,-.4,.3],[98_000,0,0,-1]]) {
   const result=run('--check-polar-coverage',mode,...[x,z,vx,vz].map(String));
   const d=Math.max(.68,Math.hypot(vx,vz)),m=[x+vx/d*BT,z+vz/d*BT];
   const expected=[
     Math.hypot(x,z)>FT ? origin(x,z,number('FAR_SNAP_METERS')):start,
     Math.hypot(m[0]-oldMid[0],m[1]-oldMid[1])>MT ? origin(...m,number('MID_SNAP_METERS')):oldMid,
     origin(x,z,nearStep),
   ];
   assert.deepEqual(result.centers,expected);
   assert.equal(result.rendered,false);assert.equal(result.provider,false);
   check(result.initial[0],start,FS,latitude);check(result.initial[1],oldMid,MS,latitude);
   check(result.result[0],expected[0],FS,latitude);check(result.result[1],expected[1],MS,latitude);
   const originalNear=run('--check-polar-surface',mode,String(x),String(z)).surface;
   assert.equal(result.result[2].source.heightSHA256,originalNear.heightSHA256);
   assert.equal(result.result[2].source.rgbaSHA256,originalNear.rgbaSHA256);
   assert(Number.isFinite(result.flightHeight));
   assert(Number.isFinite(result.previousHeight)); // still physically covered at 98 km in the held far ring
   if(x===0&&z===0){assert.equal(result.wider,false);assert.deepEqual(result.result,result.initial);}
   else assert.equal(result.wider,true);
   if(x===24_000)assert.deepEqual(result.result[0],result.initial[0]); // strict source boundary
 }
}
for(const r of [['arctic',0,0,2,0],['arctic',160001,0,0,1],['unknown',0,0,0,1]]) {
 const outcome=spawnSync(cli,['--check-polar-coverage',...r.map(String)],{encoding:'utf8'});
 assert.equal(outcome.status,1);assert.equal(outcome.stdout,'');
}
// Generation may prepare farther ahead, but cannot install an out-of-old-coverage jump.
const onlyPrepared=run('--check-polar-coverage','arctic','115000','0','0','-1');
assert.equal(onlyPrepared.rendered,false);assert.equal(onlyPrepared.previousHeight,undefined);
assert(Number.isFinite(onlyPrepared.flightHeight));
console.log(JSON.stringify({rendered:false,provider:false,windows:seen.size,exactHeightCells:heights,exactScratchBytes:colors,
 untouchedNearControls:8,retainedCoverageMetres:98_000}));
