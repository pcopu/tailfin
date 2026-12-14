import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {mkdtempSync,rmSync,symlinkSync,writeFileSync,readFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes} from 'node:module';
import {source} from './export-local-atlas.mjs';
const repo=fileURLToPath(new URL('../..',import.meta.url));
const read=p=>execFileSync('git',['show',source+':'+p],{cwd:repo,encoding:'utf8'});
const strip=p=>stripTypeScriptTypes(read(p).replace(/^import [^]*?;\s*$/gm,''),{mode:'strip'}).replaceAll('export ','');
const prefs=new Function('isQualityMode','DEFAULT_FLIGHT_SETTINGS','readFinish','findLandmarkById','asList','isRecord','jsonSlot',
  strip('src/platform/storage/catalog.ts')+'\n'+strip('src/platform/storage/preferences.ts')+
  ';return {preferences,rememberDestination};')(()=>false,{},()=>{},()=>null,
    x=>Array.isArray(x)?x:[],x=>x&&typeof x==='object',(_,parse)=>{let current;return {read:()=>parse(current),write:x=>current=x};});
const toggleSource=read('src/ui/atlas/Destinations.tsx').match(/const next = (starred \? saved\.filter\(\(p\) => p\.id !== selected\.id\) : \[selected, \.\.\.saved\]);/)?.[1];
assert(toggleSource,'upstream favorite action changed');
const toggle=new Function('starred','saved','selected','return '+toggleSource);
for(let i=0;i<93;i++){
  const id='place-'+(i*37%29),place={id,name:id,region:'NO',lat:1,lon:2,headingDeg:0,recommendedAltM:5000};
  if(i%4!==0)prefs.rememberDestination(place);
  if(i%6===0){
    const saved=prefs.preferences.saved.read();
    prefs.preferences.saved.write(toggle(saved.some(p=>p.id===id),saved,place));
  }
}
const root=mkdtempSync(join(tmpdir(),'tailfin-atlas-state-')),file=join(root,'atlas.json');
function run(product,...args){
  return spawnSync('swift',['run','--package-path','native',product,...args],{cwd:repo,encoding:'utf8'});
}
try {
  const replay=run('TailfinReplay','--atlas-preference-replay',file);
  assert.equal(replay.status,0,replay.stderr);
  const a=JSON.parse(replay.stdout);
  assert.deepEqual(a,{version:1,saved:prefs.preferences.saved.read().map(x=>x.id),recent:prefs.preferences.recent.read().map(x=>x.id)});
  assert.equal(a.recent.length,24);
  const read=run('TailfinMetal','--atlas-preferences',file,'show');
  assert.equal(read.status,0,read.stderr);
  assert.deepEqual(JSON.parse(read.stdout),a);
  const cleared=run('TailfinMetal','--atlas-preferences',file,'clear-recent');
  assert.equal(cleared.status,0,cleared.stderr);
  assert.deepEqual(JSON.parse(cleared.stdout),{...a,recent:[]});
  const link=join(root,'link.json');symlinkSync(file,link);
  assert.equal(run('TailfinMetal','--atlas-preferences',link,'clear-recent').status,1);
  const broken=join(root,'broken.json');writeFileSync(broken,'{"version":1,"saved":["x","x"],"recent":[]}');
  assert.equal(run('TailfinMetal','--atlas-preferences',broken,'clear-recent').status,1);
  assert.equal(readFileSync(broken,'utf8'),'{"version":1,"saved":["x","x"],"recent":[]}');
  console.log('93 source-vs-native preference events; newest-first unique 24, exact favorite order, atomic reopen, clear only recent, malformed and symlink protection.');
} finally {rmSync(root,{recursive:true,force:true});}
