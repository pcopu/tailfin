const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process');
const {mkdtempSync,rmSync,openSync,closeSync,ftruncateSync,truncateSync,renameSync}=require('node:fs');
const {tmpdir}=require('node:os'),{join}=require('node:path');
const original='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',original+':src/world/streaming/atlas-streamer.ts'],{encoding:'utf8'});
const from=source.indexOf('    if (!farSlot.ready && trySlot'),to=source.indexOf('\n  };',from);
assert(from>=0&&to>from);
const trace=[];
new Function('trySlot','farSlot','midSlot','detailSlot','layout',source.slice(from,to))((tier,_,__,interval)=>{trace.push([tier.name,interval]);return false;},{name:'far',ready:true},{name:'mid',ready:true},{name:'detail',ready:true},{});
assert.deepEqual(trace,[['detail',760],['mid',1120],['far',1850]]);
const exe='native/.build/debug/TailfinMetal',run=(...a)=>JSON.parse(execFileSync(exe,['--check-adaptive-hd-atlas',...a]));
const folder=mkdtempSync(join(tmpdir(),'tailfin-adaptive-hd-'));
try {
 const files=run();
 const img=join(folder,files[0]),dem=join(folder,files[1]);
 function create(path,n){const fd=openSync(path,'wx');try{ftruncateSync(fd,n);}finally{closeSync(fd);}}
 create(img,4096**2*4);create(dem,1536**2*4);
 assert.deepEqual(run(folder),[true,true,true,true]);
 truncateSync(dem,1536**2*4-4);
 assert.deepEqual(run(folder),[true,false,true,true]);
 renameSync(img,img+'.held');
 assert.deepEqual(run(folder),[true,false,true,true]);
 console.log('Pinned tier cadence and 28 km → 920 m adaptive detail with original 4096/1536 files, no upload of unchanged tiers, and held old terrain on missing/short windows');
}finally{rmSync(folder,{force:true,recursive:true});}
