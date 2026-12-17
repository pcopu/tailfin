/* Execute pinned moving detail layout against the actual native staged polar route. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {stripTypeScriptTypes as strip} from 'node:module';
const PIN='522c6550e0181cd64bef41434d4a724f6037a105',cli='native/.build/debug/TailfinMetal';
const source=p=>execFileSync('git',['show',PIN+':'+p],{encoding:'utf8'});
function cut(s,a,b){const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);}
const constants=source('src/world/world-constants.ts');
const cs=constants.split('\n').filter(s=>/^export const DETAIL_(?:WINDOW(?:_HIGH|_LOW|_CLOSE)?_M|ALTITUDE_SWITCH_M|CLOSE_ALTITUDE_M|COLOR_ZOOM_(?:HIGH|LOW|CLOSE)|FORWARD_BIAS_(?:HIGH|LOW|CLOSE)_M|RECENTER_(?:HIGH|LOW|CLOSE)_M|SNAP_METERS) =/.test(s))
  .join('\n').replaceAll('export ','');
const layout=source('src/world/streaming/tile-layout.ts'),streamer=source('src/world/streaming/atlas-streamer.ts'),
  camera=source('src/world/terrain-world.ts'),pump=source('src/world/streaming/cascade-pump.ts');
const atmosphere=source('src/atmosphere/atmosphere-system.ts'),history=source('src/atmosphere/cloud-history.ts');
const ordinary=history.slice(history.indexOf('function begin(camera:'),history.indexOf('  return {'));
assert.match(ordinary,/position\.distanceToSquared\(lastPosition\) <= 120 \* 120 && turn <= 0\.45/);
const updateHistory=cut(atmosphere,'    const weatherChangedJump =','    uniforms.uHeroClearPos.value');
assert.match(updateHistory,/Math\.abs\(lastSunEl - input\.sunElevation\) >= 1[^]*resetTemporalHistory\(\)/);
assert.match(updateHistory,/cloudsActive !== lastCloudsActive[^]*resetTemporalHistory\(\)/);
assert.match(atmosphere,/const shiftOrigin =[^]*cloudHistory\.rebase\(shiftX, shiftZ\)/);
const liveTerrain=cut(camera,'    const warpedThisFrame =','  const dispose =');
assert.match(liveTerrain,/atlas\.updateStreaming\(acX, acZ, camLookX, camLookZ, warpedThisFrame, aim\)/);
assert.doesNotMatch(liveTerrain,/cloudHistory|resetTemporalHistory|invalidateHistory/);
const profile=strip(cut(layout,'const CLOSE =','export function tileLayout')).replaceAll('export ','');
const choose=cut(streamer,'    const next = detailProfile','    if (\n      warpedThisFrame');
const activate=cut(streamer,'    if (\n      resized ||',' else if (pumper.stats.detailTilesPending');
const normalize=cut(camera,'    const horizontal = Math.max(0.68','\n\n    if (refreshLights');
const snap=strip(cut(pump,'export function snapCoord','function overlapsTile')).replace('export ','');
const runOriginal=new Function('assert',cs+profile+'\n'+snap+`
return ({point,look,altitude,lens},old,warpedThisFrame)=>{
  const [acX,acZ]=point,dir={x:look[0],z:look[1]},aim=lens?{x:lens[0],z:lens[1],width:lens[2]}:undefined;
  let profile=old?.profile,layout,geo;
  const detailSlot={targetCenterX:old?.near[0]??0,targetCenterZ:old?.near[1]??0};
  const tileLayout=()=>undefined,nowMs=0;
`+normalize+`
  const viewDirX=camLookX,viewDirZ=camLookZ;
  const pumper={pumpCascade:(slot,x,z,dx,dz,step,force)=>{
    assert(force);slot.targetCenterX=snapCoord(x,step);slot.targetCenterZ=snapCoord(z,step);
  }};
`+choose+activate+`
 return {profile,near:[detailSlot.targetCenterX,detailSlot.targetCenterZ],
    focus:[detailFocusX,detailFocusZ]};
};
`)(assert);
const geo=source('src/world/geo-math.ts'),atlas=source('src/world/streaming/atlas-compositor.ts');
const {elev,paint}=new Function('TILE_PX',strip(
 cut(geo,'export function clampCPU','export interface ArchipelagoMasks')
 +cut(geo,'export function evaluatePolarElevation','export function classifyRegionFromGeo')
 +cut(atlas,'function paintPolarFallbackAtlas','// Fade only the boundaries')
).replaceAll('export ','')+';return {elev:evaluatePolarElevation,paint:paintPolarFallbackAtlas};')(256);
function row(x,z,y,dx=0,dz=-1,lens,observed,warp){
 return {frame:{point:[x,z],look:[dx,dz],altitude:y,lens},observed,warp};
}
const scene=[
 row(0,0,5000), // original 14 km at native spawn
 row(400,0,5000),
 row(1900,0,6500), // equality with 1900 m recenter threshold
 row(1900.01,0,6500), // strict just over
 row(2000,0,6500.01), // high 28 km
 row(2000,0,4500), // close 9.2 km
 row(2000,0,4500.01), // low profile
 row(2001,15,5500,.17,-.15), // actual camera nearly vertical; floor .68
 row(2001,15,5500,.17,-.15,[2600,-2500,520]), // macro
 row(2001,15,5500,.17,-.15,[2300,-2350,520.01]), // telephoto
 row(2001,15,5500,.17,-.15,[2300,-2350,1070.01],
   {point:[2001,15],look:[.17,-.15],altitude:5500,lens:[2300,-2350,2200]}), // stale portrait completion
 row(2001,15,5500,.17,-.15,[2300,-2350,1070.01]), // portrait admitted
 row(2001,15,5500,.17,-.15,[2375,-2450,2120.01]), // establishing
 row(2001,15,5500,.17,-.15,[2450,-2500,3970.01]), // width gives ordinary low as source
 row(2700,120,5500,.17,-.15,[2515,-2557,3970.01],undefined,true), // forced near recenter
 row(115_000,110,8500,0,1), // cannot install outside held coverage
 row(2745,120,5500,.17,-.15,[2515,-2557,3970.01]), // back to held exact tuple
];
const sha=b=>createHash('sha256').update(b).digest('hex');
const hashes=new Map;
function actualScene(b,near,profile,lat){
 const n=256,step=profile.window/255,[x,z]=near,span=profile.window;
 const r={minX:x-span/2,maxX:x+span/2,minZ:z-span/2,maxZ:z+span/2};
 assert.equal(b.grid,n);assert.equal(b.spacing,step);assert.equal(b.originX,r.minX);assert.equal(b.originZ,r.minZ);
 assert.equal(b.demZoom,0);assert.equal(b.colorZoom,0);
 const key=[lat,...near,span].join('/');
 if(!hashes.has(key)){
   const h=Buffer.alloc(4*n*n),rgba=new Uint8ClampedArray(4*n*n);
   paint({drawImage(){}},n,r,lat,{ctx:{putImageData(){}},img:{data:rgba},canvas:{}});
   for(let j=0;j<n;j++)for(let i=0;i<n;i++)h.writeFloatLE(elev(lat,r.minX+i*step,r.minZ+j*step),4*(j*n+i));
   hashes.set(key,[sha(h),sha(rgba)]);
 }
 assert.deepEqual([b.heightSHA256,b.rgbaSHA256],hashes.get(key));
}
const sameBand=(a,b)=>b!==undefined && Object.keys(a).length===Object.keys(b).length &&
 Object.keys(a).every(k=>Object.hasOwn(b,k)&&a[k]===b[k]);
let intactFarMid=0,staleOrUncovered=0,unchanged=0,nearOnlyRefreshes=0,plannedUploadBytesAvoided=0,continuousCloudRefreshes=0;
for(const [mode,lat] of [['arctic',88],['antarctic',-88]]){
 const report=JSON.parse(execFileSync(cli,['--check-polar-detail-layout',mode,JSON.stringify(scene)]));
 assert.equal(report.rendered,false);assert.equal(report.provider,false);assert.equal(report.rows.length,scene.length);
 assert.equal(report.rebuildRefused,true);assert.equal(report.signedZeroRefused,true);
 assert.deepEqual(report.resetForCanonicalRebuild,[true,true]);
 let expected,last;
 for(const [i,cue] of scene.entries()){
   const next=runOriginal(cue.frame,expected,cue.warp===true),got=report.rows[i];
   if(got.replaced && last) {
     assert.deepEqual(got.resetForRefresh,[true,false]);continuousCloudRefreshes++;
   } else assert.equal(got.resetForRefresh,undefined);
   if(got.replaced){
     const matches=got.bands.map((band,k)=>sameBand(band,last?.bands[k]));
     assert.deepEqual(got.reuse,matches);
     if(matches[0] && matches[1] && !matches[2]) {
       nearOnlyRefreshes++;
       // Old renderer already retained the far elevation/photo. The kept
       // mid elevation+RGBA and both optional slopes were previously uploaded.
       plannedUploadBytesAvoided+=3*256**2*8;
     }
   } else assert.equal(got.reuse,undefined);
   if(i===10||i===15){
     assert.equal(got.rejected,true);assert.equal(got.replaced,false);staleOrUncovered++;
     assert.deepEqual(got.bands,last.bands);
   }else{
     if(expected && expected.profile===next.profile && expected.near.every((x,j)=>x===next.near[j])){
       assert.equal(got.replaced,false);unchanged++;
     }
     expected=next;
     if(last && got.bands[0].originX===last.bands[0].originX && got.bands[0].originZ===last.bands[0].originZ &&
       got.bands[1].originX===last.bands[1].originX && got.bands[1].originZ===last.bands[1].originZ){
         assert.deepEqual(got.bands.slice(0,2),last.bands.slice(0,2));intactFarMid++;
     }
   }
   const p=expected.profile;
   assert.deepEqual(got.centers[2],expected.near);
   assert.deepEqual(got.profile,[p.window,p.bias,p.recenter,p.zoom]);
   actualScene(got.bands[2],expected.near,p,lat);
   if(i!==15)assert(Number.isFinite(got.physicalHeight));
   last=got;
 }
 const flag='--check-polar-atmosphere-option',b=['--polar-surface',mode,'--renderer','experimental-hdr'],
   w=['--polar-coverage','original-browser'],o=['--polar-detail-profile','original-browser'];
 assert.equal(JSON.parse(execFileSync(cli,[flag,...b,...w])).detailProfile,false);
 assert.equal(JSON.parse(execFileSync(cli,[flag,...b,...w,...o])).detailProfile,true);
 const h=['--cloud-history','original-browser'],field=['--cloud-field','original'];
 assert.equal(JSON.parse(execFileSync(cli,[flag,...b,...w])).history,undefined);
 assert.equal(JSON.parse(execFileSync(cli,[flag,...b,...w,...field,...h])).history,true);
 for(const bad of [[...b,...w,...h],[...b.slice(0,2),...w,...field,...h],
   [...b,...w,'--cloud-field','development',...h],[...b,...w,...field,...h,...h],
   [...b,...w,...field,...field,...h],[...b,...w,...field,'--cloud-history','native']])
   assert.equal(spawnSync(cli,[flag,...bad]).status,1);
 for(const bad of [[...b,...o],[...b.slice(0,2),...w,...o],[...b,...w,...o,...o]])
   assert.equal(spawnSync(cli,[flag,...bad]).status,1);
}
assert.equal(staleOrUncovered,4);assert(intactFarMid>=20);assert(unchanged>=6);assert(nearOnlyRefreshes>=16);assert(continuousCloudRefreshes>=18);
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const polar=readFileSync('native/Sources/TailfinMetal/PolarSurface.swift','utf8');
assert.match(polar,/Wide\(rings:translated,[^]*nearCenter:old\.nearCenter-point,nearProfile:old\.nearProfile\)/);
assert.match(host,/self\.polarDetailWarp==warp[^]*self\.polarLiveIntent\?\.admits\(next\)==true[^]*prior\.rings\.flightHeight\(at:here\) != nil[^]*self\.terrainCascade=cascade/);
console.log(JSON.stringify({rendered:false,provider:false,originalRouteRows:scene.length*2,
  exactNativeNearBands:hashes.size,exactHeightAndColorSHAValues:hashes.size*2,retainedFarMidPairs:intactFarMid,
  unchanged,staleOrUncovered,nearOnlyRefreshes,plannedUploadBytesAvoided,continuousCloudRefreshes,appleTimingsMeasured:false}));
