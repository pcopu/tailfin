import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes} from 'node:module';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const original=file=>execFileSync('git',['show',pin+':src/world/'+file],{encoding:'utf8'});
function body(src){return stripTypeScriptTypes(src.replace(/^import .*$/gm,''),{mode:'strip'}).replaceAll('export ','')}
const bridge=new Function(`const BRIDGES={brooklyn:{angle:-0.766}};
${body(original('city/city-geometry.ts').split('interface Footprint')[0])}
${body(original('landmarks/architecture.ts'))}
${body(original('landmarks/river-crossings.ts'))}
return brooklynBridge();`)();
const cli=(...args)=>JSON.parse(execFileSync('swift',['run','--package-path','native','--skip-build','TailfinMetal',...args],{encoding:'utf8',maxBuffer:16*1024*1024}));
const surface=cli('--check-brooklyn-bridge');
assert.equal(surface.length,bridge.indices.length*8);
for(let i=0;i<bridge.indices.length;i++){
  const j=bridge.indices[i]*10;
  for(let n=0;n<6;n++)assert(Math.abs(surface[8*i+n]-bridge.vertices[j+n])<0.00008);
  assert.equal(surface[8*i+6],bridge.vertices[j+9]);
  assert.equal(surface[8*i+7],bridge.vertices[j+8]);
}
console.log(`${bridge.indices.length} Brooklyn Bridge triangle vertices; pinned positions, normals, paint and sea-level/beacon exact within f32 print precision`);
const root=fs.mkdtempSync(path.join(os.tmpdir(),'tailfin-brooklyn-'));
try {
  fs.writeFileSync(path.join(root,'surface.json'),JSON.stringify({latitude:40.705685,longitude:-73.996345,spacing:125,baseDEM:0,baseColor:0,vectorSurfaceZoom:4}));
  for(const [layer,pixel] of [['elevation',[128,100,0]],['imagery',[100,110,120]]]){
    const dir=path.join(root,layer,'0');fs.mkdirSync(dir,{recursive:true});
    const bytes=Buffer.alloc(256*256*3);for(let i=0;i<bytes.length;i+=3)bytes.set(pixel,i);
    fs.writeFileSync(path.join(dir,'0-0.rgb'),bytes);
  }
  const directory=path.join(root,'vectors','4');fs.mkdirSync(directory,{recursive:true});
  const site='40.705685,-73.996345';
  assert.deepEqual(cli('--check-vector-building-geometry',root,site),{positions:[],normals:[]});
  // Valid empty transportation MVT layer: no mapped features except the known local landmark.
  const name=Buffer.from('transportation');
  const layer=Buffer.concat([Buffer.from([10,name.length]),name,Buffer.from([120,2])]);
  fs.writeFileSync(path.join(directory,'4-6.pbf'),Buffer.concat([Buffer.from([26,layer.length]),layer]));
  const data=cli('--check-vector-building-geometry',root,site);
  assert.equal(data.positions.length,bridge.indices.length*3);
  // Authored sea-level geometry never adds the fixture's artificial 100 m ground datum.
  assert(Math.abs(data.positions[1]-surface[1])<0.00001);
  console.log('Local bridge window: requires complete coverage, holds sea-level datum on raised synthetic terrain');
} finally {fs.rmSync(root,{recursive:true,force:true})}
