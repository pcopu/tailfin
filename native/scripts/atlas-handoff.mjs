import assert from 'node:assert/strict';
import {mkdtempSync,mkdirSync,writeFileSync,rmSync,readFileSync} from 'node:fs';
import {execFileSync,spawnSync} from 'node:child_process';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {loadUpstream,source as pin} from './export-local-atlas.mjs';
const root=mkdtempSync(join(tmpdir(),'tailfin-distant-'));
const {catalog}=loadUpstream('en'),place=catalog.destinations.find(x=>x.id==='lofoten-islands');
const shell=process.env.TAILFIN_BINARY ?? 'native/.build/debug/TailfinMetal',atlas=join(root,'atlas.json');
const run=(...args)=>JSON.parse(execFileSync(shell,args));
const start=[46.7,8.02],z=7,n=2**z;
const coords=([lat,lon])=>[Math.floor((lon+180)/360*n),Math.floor((1-Math.asinh(Math.tan(lat*Math.PI/180))/Math.PI)/2*n)];
const destination=[place.launch.lat,place.launch.lon];
const paths=[];
function tiles(stage,geo,meters,removable){
 const point=coords(geo);
 for(const layer of ['elevation','imagery']){
  const path=join(root,layer,String(z));mkdirSync(path,{recursive:true});
  const tile=Buffer.alloc(256*256*3);
  for(let i=0;i<tile.length;i+=3)tile.set(layer==='elevation'?[128+Math.floor(meters/256),meters%256,0]:stage?[20,70,110]:[50,90,40],i);
  for(let v=-1;v<=1;v++)for(let u=-1;u<=1;u++){
   const out=join(path,`${(point[0]+u+n)%n}-${point[1]+v}.rgb`);
   writeFileSync(out,tile);if(removable&&layer==='imagery')paths.push(out);
  }
 }
}
try {
 const oracle=execFileSync('git',['show',pin+':src/app/scene-director.ts'],{encoding:'utf8'});
 assert.match(oracle,/token !== navRequestSeq/);assert.match(oracle,/terrain\.setGlobalOrigin/);
 const aim=execFileSync('git',['show',pin+':src/world/streaming/atlas-streamer.ts'],{encoding:'utf8'});
 assert.match(aim,/detailFocusX = aim\?\.x/);assert.match(aim,/detailFocusZ = aim\?\.z/);
 tiles(false,start,1400,false);tiles(true,destination,260,true);
 writeFileSync(join(root,'surface.json'),JSON.stringify({latitude:start[0],longitude:start[1],spacing:450,baseDEM:z,baseColor:z}));
 writeFileSync(atlas,JSON.stringify(catalog));
 for(const profile of ['light','heavy'])for(const mode of ['chase','survey','formation']){
   const expected=run('--atlas-world-check',atlas,root,place.id,profile,mode),code=expected.canonicalCode;
   const transition=run('--check-atlas-handoff',root,start.join(','),code,profile);
   assert(transition.oldRemained&&transition.isolated&&transition.replaced);
   assert.equal(transition.beforeHeight,1400);assert.equal(transition.afterHeight,260);
   assert.equal(transition.destination.canonicalCode,code);
   const mismatch=run('--check-atlas-handoff',root,start.join(','),code,profile==='light'?'heavy':'light');
   assert(mismatch.oldRemained&&mismatch.isolated&&!mismatch.replaced);
 }
 const good=run('--atlas-world-check',atlas,root,place.id,'light','survey').canonicalCode;
 // Relative Flyby offsets are in the destination chart, not the pack's
 // reference chart. This wide view is outside the launch-centred window,
 // but can fit in one otherwise identical local pair with a shifted center.
 const offset=(code,x,z)=>code.replace(/targetX=[^;]+/,'targetX='+x).replace(/targetZ=[^;]+/,'targetZ='+z);
 const wide=offset(good,23000,0);
 assert.notEqual(spawnSync(shell,['--check-live-atlas',root,destination.join(','),wide,'light']).status,0);
 const joint=run('--check-atlas-handoff',root,start.join(','),wide,'light','--framing-check');
 assert(joint.oldRemained&&joint.isolated&&joint.replaced,'local launch + target pair was needlessly refused');
 assert.equal(joint.beforeHeight,1400);assert.equal(joint.afterHeight,260);
 assert.equal(joint.destination.canonicalCode,wide);
 assert(joint.heldWhileMoving&&joint.releasedBeyondWindow);
 const wideCancelled=run('--check-atlas-handoff',root,start.join(','),wide,'light','--cancelled');
 assert(wideCancelled.oldRemained&&wideCancelled.isolated&&!wideCancelled.replaced);
 const cancelled=run("--check-atlas-handoff",root,start.join(","),good,"light","--cancelled");
 assert(cancelled.oldRemained&&cancelled.isolated&&!cancelled.replaced);
 const bad=good.replace(/targetX=[^;]+/,'targetX=140000').replace(/;elev=[^;]+/,';elev=1400');
 assert.equal(run('--check-atlas-handoff',root,start.join(','),bad,'light').replaced,false);
 paths.forEach(p=>rmSync(p));
 const missing=run('--check-atlas-handoff',root,start.join(','),good,'light');
 assert(missing.oldRemained&&missing.isolated&&!missing.replaced);
 assert.equal(missing.beforeHeight,1400);
 const missingWide=run('--check-atlas-handoff',root,start.join(','),wide,'light');
 assert(missingWide.oldRemained&&missingWide.isolated&&!missingWide.replaced);

 const seam=[78,179.97],side=[78,179.89];
 tiles(true,seam,310,false);
 writeFileSync(join(root,'surface.json'),JSON.stringify({latitude:seam[0],longitude:seam[1],spacing:125,baseDEM:z,baseColor:z}));
 const dateline=offset(good,12000,0).replace(/;lat=[^;]+/,';lat=78').replace(/;lon=[^;]+/,';lon=179.97');
 const cross=run('--check-atlas-handoff',root,side.join(','),dateline,'light','--framing-check');
 assert(cross.oldRemained&&cross.isolated&&cross.replaced&&cross.heldWhileMoving&&cross.releasedBeyondWindow);
 assert.equal(cross.afterHeight,310);
 const native=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
 assert(native.indexOf('let uploaded=try SurfaceMetal(move.terrain.surface') < native.indexOf('self.installAtlas(move.destination'));
 console.log('In-flight Atlas: six pinned approaches, exact paired heights, wide local and date-line views, moving subject hold and range release. Missing/oversize/profile/cancelled moves retained the prior live snapshot.');
}finally{rmSync(root,{recursive:true,force:true});}
