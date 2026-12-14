import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,rmSync,symlinkSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/world/streaming/tile-streamer.ts'],{encoding:'utf8'});
function oracle(method,name){
 const s=source.indexOf(method),a=source.indexOf('          if (this.disposed || reqEpoch',s);
 const b=source.indexOf('          mapCache.putBlob',a);
 const read=source.slice(a,b);
 const AsyncFunction=Object.getPrototypeOf(async function(){}).constructor;
 return new AsyncFunction('performance','z','wx','y','timeoutMs','reqEpoch','epochSignal',name[0],name[1], 'let blob;'+read+'return blob;');
}
const dem=oracle('  loadDemTile(','TERRARIUM_DEM_URL TERRARIUM_ALT_URL'.split(' '));
const color=oracle('  loadColorTile(','ESRI_IMAGERY_URL EOX_FALLBACK_IMAGERY_URL'.split(' '));
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--terrain-source-cascade']));
let i=0;
for(const layer of ['elevation','imagery'])for(const z of [0,14,15,19])for(const spent of [0,1799,1800,1801,3100])for(let variant=0;variant<=5;variant++){
 let calls=[],clock=0,origin=null,issue=null;
 const state={epoch:0,disposed:false,fetchBlobWithTimeout:async(slot,budget)=>{
   calls.push(budget);
   if(slot==='alternate')return slot;
   if(variant===0||variant===3)return slot;
   if(variant===4)state.disposed=true;
   throw new Error('miss');
 }};
 try {
   origin=await (layer==='elevation'?dem:color).call(state,{now:()=>clock++===0?0:variant===5?0:spent},
    z,0,0,2000,0,{},()=>'primary',()=>'alternate')??null;
 } catch {}
 if(variant===3){origin=null;issue='malformed';}
 if(variant===4)issue='cancelled';
 const expected=rows[i++];
 assert.equal(expected.origin??null,origin);
 assert.equal(expected.issue??null,issue);
 assert.deepEqual(expected.calls,calls);
}
assert.equal(i,rows.length);
const root=mkdtempSync(join(tmpdir(),'tailfin-cascade-'));
const cli='native/.build/debug/TailfinMetal',args=['--check-world-surface',root,'45,8'];
function tile(dir,p){
 const d=join(root,dir,'0');mkdirSync(d,{recursive:true});
 const b=Buffer.alloc(256*256*3);
 for(let i=0;i<b.length;i+=3)b.set(p,i);
 writeFileSync(join(d,'0-0.rgb'),b);
}
const cfg=alt=>writeFileSync(join(root,'surface.json'),JSON.stringify({latitude:45,longitude:8,spacing:200,baseDEM:0,baseColor:0,offlineAlternates:alt}));
try{
 tile('alternate/elevation',[131,232,0]);tile('alternate/imagery',[64,90,100]);
 cfg(false);assert.notEqual(spawnSync(cli,args).status,0);
 cfg(true);
 const base=JSON.parse(execFileSync(cli,args));assert.equal(base.elevation,1000);assert.deepEqual(base.rgba,[64,90,100,255]);
 tile('elevation',[135,208,0]);
 assert.equal(JSON.parse(execFileSync(cli,args)).elevation,2000);
 mkdirSync(join(root,'imagery','0'),{recursive:true});
 symlinkSync(join(root,'alternate/imagery/0/0-0.rgb'),join(root,'imagery/0/0-0.rgb'));
 assert.notEqual(spawnSync(cli,args).status,0);
}finally{rmSync(root,{recursive:true,force:true});}
console.log('240 pinned DEM/imagery cascade branches plus offline pair, explicit activation, malformed/cancel and symlink isolation.');
