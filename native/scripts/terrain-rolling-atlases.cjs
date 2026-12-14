const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const {mkdtempSync,rmSync,openSync,closeSync,ftruncateSync,renameSync}=require('node:fs');
const {tmpdir}=require('node:os'),{join}=require('node:path');
const pid='522c6550e0181cd64bef41434d4a724f6037a105';
const original=execFileSync('git',['show',pid+':src/world/streaming/cascade-state.ts'],{encoding:'utf8'});
const src=original.slice(original.indexOf('export function stepCascadeStagingTask'),original.indexOf('export function sampleElevationFromCascades'));
const publish=new Function('trace','performance','compositeGlobalColorAtlas',stripTypeScriptTypes(src,{mode:'strip'}).replace('export ','')+';return stepCascadeStagingTask;');
const cases=[];
for(const [e,g,phase] of [[1,7,'composite'],[0,7,'composite'],[1,6,'composite']]){
 const trace=[],slot={generation:7,demSize:1,rowsPerStep:1,demHeights:new Float32Array(1),
 demHalf:new Uint16Array(4),colorDirty:true,colorTex:{},demTex:{},uBounds:{value:{set(){trace.push('bounds')}}}};
 const step=publish(trace,{now:()=>0},()=>trace.push('composite'));
 step({slot,epoch:e,generation:g,phase,windowMeters:220000,rect:{minX:1,minZ:2}},1,
 {stagingDemHeights:new Float32Array([88]),stagingShelfScratch:new Float32Array(1),stagingDemHalf:new Uint16Array(4)},{},{});
 cases.push(slot.ready===true);
 if(slot.ready)assert.deepEqual(trace,['composite','bounds']);else assert.equal(slot.demHeights[0],0);
}
assert.deepEqual(cases,[true,false,false]);
const exe='native/.build/debug/TailfinMetal',parse=(...a)=>JSON.parse(execFileSync(exe,a));
const folder=mkdtempSync(join(tmpdir(),'tailfin-rolling-'));
try {
 const files=parse('--check-rolling-atlas-fixture');
 function create(file,size){const fd=openSync(join(folder,file),'wx');try{ftruncateSync(fd,size);}finally{closeSync(fd);}}
 for(let i=0;i<files.length;i++)create(files[i],i%3===0?2048**2*4:4096**2*4);
 const ready=parse('--check-rolling-atlas-fixture',folder);
 assert.deepEqual(ready.map(Boolean),[...cases,true]);
 renameSync(join(folder,files[5]),join(folder,'withheld.rgba'));
 assert.deepEqual(parse('--check-rolling-atlas-fixture',folder).map(Boolean),[false,false,false,true]);
 console.log('Pinned upstream commit/stale truth table, actual complete and missing local packs, held-old and canceled staging passed');
}finally{rmSync(folder,{force:true,recursive:true});}
