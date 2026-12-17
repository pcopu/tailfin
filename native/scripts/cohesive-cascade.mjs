import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,readFileSync,readdirSync,rmSync,writeFileSync,realpathSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const native=fileURLToPath(new URL('../',import.meta.url));
const built=resolve(process.argv[2] ?? join(native,'.build','debug'));
const exe=join(built,'TailfinMetal');
const root=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-cohesive-cascade-')));
const initial=join(root,'initial'),moved=join(root,'moved'),revision='synthetic-cascade-v1';
const rings=['far','mid','detail'],pixels=256*256;
function prepare(folder,delta) {
 for(const [i,[spacing,grid,ground]] of [[859.375,257,120],[500,129,850],[71.875,129,1800]].entries()){
  const ring=join(folder,rings[i]);mkdirSync(ring,{recursive:true});
  writeFileSync(join(ring,'surface.json'),JSON.stringify({latitude:78,longitude:179.8,revision,
   spacing,baseDEM:0,baseColor:0,cascadeGrid:grid}));
  for(const [layer,rgb] of [['elevation',[128+Math.floor((ground+delta)/256),(ground+delta)%256,0]],
           ['imagery',[20+i*55+delta/10,73+i*14,81]]]){
   const dir=join(ring,layer,'0');mkdirSync(dir,{recursive:true});
   writeFileSync(join(dir,'0-0.rgb'),Buffer.from(Array(pixels).fill(rgb).flat()));
  }
 }
}
const run=(flag='--check-cohesive-cascade')=>JSON.parse(execFileSync(exe,[flag,initial,moved]));
const bad=()=>assert.notEqual(spawnSync(exe,['--check-cohesive-cascade',initial,moved]).status,0);
try{
 prepare(initial,0);prepare(moved,100);
 const admitted=run();
 assert.equal(admitted.staged.length,4);assert.notEqual(admitted.before[0],admitted.after[0]);
 for(const tier of ['mid','detail']){
  for(const layer of ['elevation','imagery']){
   const file=join(moved,tier,layer,'0','0-0.rgb'),bytes=readFileSync(file);rmSync(file);
   const held=run();assert.deepEqual(held.staged,[]);assert.equal(held.before[0],held.after[0]);
   assert.equal(run('--check-rolling-cascade').staged.length,4); // Legacy progressive behavior unchanged.
   writeFileSync(file,bytes);
  }
 }
 const metadata=join(moved,'mid','surface.json'),original=readFileSync(metadata),config=JSON.parse(original);
 for(const change of [{revision:'other'},{longitude:179.7},{revision:undefined}]){
  writeFileSync(metadata,JSON.stringify({...config,...change}));
  bad();
 }
 writeFileSync(metadata,original);
 const atlas=join(root,'atlas');mkdirSync(atlas);
 const fixture=join(root,'journey'),objectDir=join(built,'TailfinCore.build');
 execFileSync(process.env.SWIFTC || 'swiftc',['-parse-as-library','-I',join(built,'Modules'),'-I',join(native,'Sources','CZlib'),
  '-o',fixture,...['LocalSurfaceInput.swift','LocalTerrainCascade.swift','PairedPhotographyFootprint.swift'].map(file=>join(native,'Sources','TailfinMetal',file)),
  join(native,'scripts','cohesive-cascade-fixture.swift'),
  ...readdirSync(objectDir).filter(n=>n.endsWith('.swift.o')).map(n=>join(objectDir,n))],{stdio:'inherit'});
 execFileSync(fixture,[initial,moved,atlas],{stdio:'inherit'});
 console.log('Cohesive CLI: all four missing mid/detail DEM/imagery combinations held the full set; default progressive updates still worked.');
}finally {rmSync(root,{recursive:true,force:true});}
