/* Real linked same-cap packing/translation and scope checks; no Apple/GPU claim. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
const cli='native/.build/debug/TailfinMetal',check='--check-polar-atmosphere-option';
const f=Math.fround;
const snapped=(eye,c)=>f(Math.floor(f(eye/f(2*c)))*f(2*c));
let sameSnapSites=0;
const flag=name=>['--'+name,'original-browser'];
let guardRefusals=0,inBoundsRebases=0;const rows=[];
for(const [kind,chart,x,z,sign] of [
 ['arctic','88,179.95',35000.125,-187.625,-1],
 ['antarctic','-88,-179.95',-35000.125,187.625,1],
]){
 const launch=['--polar-surface',kind,'--renderer','experimental-hdr','--cloud-field','original',
   ...flag('polar-coverage'),...flag('polar-detail-profile'),...flag('polar-packed-mid'),
   ...flag('polar-packed-detail'),...flag('polar-packed-far')];
 const control=JSON.parse(execFileSync(cli,[check,...launch]));
 const oriented=['--polar-origin',chart],enabled=flag('polar-rebase');
 assert.deepEqual(JSON.parse(execFileSync(cli,[check,...launch,...oriented,...enabled])),{...control,rebase:true});
 for(const options of [[...launch,...enabled],[...launch.slice(0,-2),...oriented,...enabled],
   [...launch,...oriented,...enabled,...enabled],[...launch,...oriented,...enabled,...flag('polar-arctic-water')]]){
   const q=spawnSync(cli,[check,...options],{encoding:'utf8'});assert.equal(q.status,1);assert.equal(q.stdout,'');guardRefusals++;
 }
 const t=(a,b)=>['--check-polar-packed-rebase',kind,chart,String(a),String(b)];
 const report=JSON.parse(execFileSync(cli,t(x,z),{encoding:'utf8',timeout:140000}));
 assert.equal(report.rendered,false);assert.equal(report.provider,false);assert.equal(report.motion,true);
 assert.equal(report.heldCount,3);assert.deepEqual(report.words,[4*1024**2,4*1024**2,4*1536**2]);
 assert.deepEqual(report.position,[0,5000,0]);assert(report.groundError<1e-7);
 assert.equal(Math.sign(report.chart[1]),sign);
 assert.equal(Math.sign(report.chart[0]),kind==='arctic'?1:-1);
 for(let i=0;i<3;i++){
   assert.match(report.oldPacked[i],/^[a-f0-9]{64}$/);assert.match(report.newPacked[i],/^[a-f0-9]{64}$/);
   assert.notEqual(report.oldPacked[i],report.newPacked[i]);
   const old=report.before[i],now=report.after[i];
   assert.equal(now.originX,old.originX-x);assert.equal(now.originZ,old.originZ-z);
   assert.deepEqual({...old,originX:now.originX,originZ:now.originZ},now);
 }
 // Held far noise and clipmap origins use the old world basis; camera
 // position itself stays in the new chart for projection and flight.
 for(const [axis,shift] of [x,z].entries()){
   for(let ring=0;ring<8;ring++)for(const offset of [-2583.5,-880.875,.75,75.875,1599.125]){
     const eye=f(shift+offset),translated=f(eye-f(shift)),original=f(translated+f(shift));
     assert.equal(original,eye,`phase axis ${axis}`);
     const c=11.5*2**ring;
     assert.equal(snapped(original,c),snapped(eye,c),`snapped axis ${axis} ring ${ring}`);sameSnapSites++;
   }
 }
 inBoundsRebases++;rows.push({kind,chart:report.chart,groundError:report.groundError,heldTextureBytes:report.words.reduce((a,b)=>a+b,0)*2});
 for(const args of [t(29999.75,0),t(0,0)]){
   const q=spawnSync(cli,args,{encoding:'utf8',timeout:15000});assert.equal(q.status,1);assert.equal(q.stdout,'');guardRefusals++;
 }
}
const src=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(src,/let seal=try PolarPackedTranslation\(from:coverage,to:shifted,shift:move\)[^]*try near\.carrying\(kind,seal:seal,gpu:gpu\)[^]*polarPackedFar=held\?\.0;polarPackedMid=held\?\.1;polarPackedDetail=held\?\.2/);
assert.match(src,/clipmapWorld\(clipGrid\[v\],clipMeta\[v\],clipFocus\.xy\+polarShelfPhase\)-polarShelfPhase/);
assert.match(src,/if held != nil \{polarPackedShelfPhase\+=move\}/);
assert.match(src,/if rebuild \{self\.polarPatchChangedChart=false;self\.polarPackedShelfPhase = \.zero\}/);
const fixed=readFileSync('native/Sources/TailfinMetal/PolarPackedFarBand.swift','utf8');
assert.match(fixed,/tbFbm\(\(xz\+shelfPhase\)\*\.000042f/);
for(const band of ['Far','Mid','Detail']){
 const metal=readFileSync('native/Sources/TailfinMetal/PolarPacked'+band+'Metal.swift','utf8');
 assert.match(metal,/private init\(holding old:Self,source:SurfaceStream\.Snapshot\) \{[^}]*texture=old.texture/);
}
console.log(JSON.stringify({rendered:false,provider:false,inBoundsRebases,guardRefusals,sameSnapSites,rows}));
