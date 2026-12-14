import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,mkdirSync,readFileSync,readdirSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes} from 'node:module';
const root=mkdtempSync(join(tmpdir(),'tailfin-owned-tile-'));
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const wrap=s=>stripTypeScriptTypes(s,{mode:'strip'}).replace(/^import\b[^;]*;\s*$/gm,'').replace(/^export /gm,'');
const policy=new Function(wrap(read('src/platform/storage/catalog.ts'))+';return storageCatalog.tiles;')();
const {TileDiskCache,buildCacheUrl}=new Function('globalThis','Response',
  'const storageCatalog='+JSON.stringify({tiles:policy})+';'+wrap(read('src/platform/storage/tiles.ts'))+
  ';return {TileDiskCache,buildCacheUrl};')({},Response);
const ref=new Map(),native='native/.build/debug/TailfinReplay',metal='native/.build/debug/TailfinMetal';
const store={
  match:async key=>ref.get(key)?.clone(),
  put:async(key,v)=>ref.set(key,v),
  keys:async()=>[...ref.keys()],
  delete:async key=>ref.delete(key),
};
const oracle=new TileDiskCache();
oracle.open=async()=>store;
const layer=i=>i%2===0?'dem':'sat';
try {
  const scratch=join(root,'policy');mkdirSync(scratch);
  for(let i=0;i<2475;i++)await oracle.writeAndMaybePrune(layer(i),12,i,0,new Blob([Buffer.alloc(1+i%4,i%251)]));
  await oracle.writeAndMaybePrune(layer(2470),12,2470,0,new Blob([Buffer.from([223,224,225,226,227])]));
  const expected=[];
  for(const i of [0,391,392,433,434,1240,2399,2400,2431,2432,2470,2474]){
    const hit=await oracle.getBlob(layer(i),12,i,0);
    expected.push(hit?(new Uint8Array(await hit.arrayBuffer()))[0]:null);
  }
  assert.equal(buildCacheUrl('sat',1,0,0),'https://tailfin-earth-cache.local/sat-native/1/0/0');
  const actual=JSON.parse(execFileSync(native,['--tile-cache-policy',scratch]));
  assert.deepEqual(actual.checks,expected);
  assert.deepEqual(actual.before,await oracle.usage(new AbortController().signal));
  assert.deepEqual(actual.after,{bytes:0,count:0});assert.equal(actual.cleared,true);
  const folder=join(root,'source'),disk=join(root,'disk');mkdirSync(folder);mkdirSync(disk);
  const writeConfig=revision=>writeFileSync(join(folder,'surface.json'),JSON.stringify({latitude:35,longitude:-83,spacing:450,baseDEM:0,baseColor:0,revision}));
  writeConfig('first');
  const run=[folder,'35,-83',disk],usage=['--tile-cache-usage',folder,disk];
  assert.deepEqual(JSON.parse(execFileSync(metal,usage)),{bytes:0,count:0});
  assert.deepEqual(readdirSync(disk),[]);
  const blobs=[];
  function put(layer,arr){
    const d=join(folder,layer,'0');mkdirSync(d,{recursive:true});
    const data=Buffer.alloc(256*256*3);for(let i=0;i<data.length;i+=3)data.set(arr,i);
    const p=join(d,'0-0.rgb');writeFileSync(p,data);blobs.push([p,data]);
  }
  put('elevation',[129,0,0]);put('imagery',[27,80,159]);
  const fresh=JSON.parse(execFileSync(metal,['--check-world-surface',...run]));
  assert.deepEqual(JSON.parse(execFileSync(metal,usage)),{bytes:393216,count:2});
  const namespace=join(disk,readdirSync(disk)[0]);
  writeFileSync(join(namespace,'9999.dem.1.0.0.tile'),'Not a Tailfin cache blob');
  rmSync(blobs[1][0]); // harmless synthetic fixture: existing revision can reuse its already validated tile
  const cached=JSON.parse(execFileSync(metal,['--check-world-surface',...run]));
  assert.deepEqual(cached,fresh);
  writeConfig('second');
  assert.notEqual(spawnSync(metal,['--check-world-surface',...run]).status,0);
  writeConfig('first');writeFileSync(blobs[1][0],blobs[1][1]);
  assert.notEqual(spawnSync(metal,['--tile-cache-clear',folder,disk]).status,0);
  assert.deepEqual(JSON.parse(execFileSync(metal,['--tile-cache-clear',folder,disk,'--confirm'])),{bytes:0,count:0});
  for(const [p,b] of blobs)assert.deepEqual(readFileSync(p),b);
  assert.equal(readFileSync(join(namespace,'9999.dem.1.0.0.tile'),'utf8'),'Not a Tailfin cache blob');
  console.log(`Disk tile cache matched pinned insertion/prune policy (${actual.before.count} retained, ${actual.before.bytes} bytes), live revision misses/hits, and source/foreign-file preservation.`);
} finally {rmSync(root,{recursive:true,force:true});}
