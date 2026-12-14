import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes} from 'node:module';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const original=file=>execFileSync('git',['show',pin+':src/world/'+file],{encoding:'utf8'});
function body(src){return stripTypeScriptTypes(src.replace(/^import .*$/gm,''),{mode:'strip'}).replaceAll('export ','')}
const id=process.argv[2];
const specs={
  brooklyn:{fn:'brooklynBridge',name:'Brooklyn Bridge',at:[40.705685,-73.996345],params:[-0.766,1021,49],file:'river-crossings'},
  towerBridge:{fn:'towerBridge',name:'Tower Bridge',at:[51.505515,-0.075367],params:[0.394,278,29],file:'river-crossings'},
  harbour:{fn:'harbourBridge',name:'Sydney Harbour Bridge',at:[-33.85228,151.21067],params:[0.482,835,106],file:'monuments'},
  gate:{fn:'goldenGate',name:'Golden Gate Bridge',at:[37.820107,-122.47861],params:[-0.0922,2737,55],file:'golden-gate'}
};
const {fn,name,at,file}=specs[id] ?? {};
assert(fn,'pass one bridge key');
const sites=original('landmarks/landmark-sites.ts');
const sourceMetadata=new Function(body(sites.slice(0,sites.indexOf('export function gateSection')))+';return {BRIDGES,SITES}')();
const values=sourceMetadata.BRIDGES;
assert.deepEqual(at,sourceMetadata.SITES[id].slice(0,2));
const bridge=new Function(`const BRIDGES=${JSON.stringify(values)};
${body(sites.slice(sites.indexOf('export const HALF_SUSPENSION'),sites.indexOf('export function isBridge')))}
${body(original('city/city-geometry.ts').split('interface Footprint')[0])}
${body(original('landmarks/architecture.ts'))}
${body(original('landmarks/'+file+'.ts'))}
return ${fn}();`)();
const cli=(...args)=>JSON.parse(execFileSync('swift',['run','--package-path','native','--skip-build','TailfinMetal',...args],{encoding:'utf8',maxBuffer:16*1024*1024}));
if(id==='gate'){
  const section=new Function(`const BRIDGES=${JSON.stringify(values)};
${body(sites.slice(sites.indexOf('export const HALF_SUSPENSION'),sites.indexOf('export function isBridge')))}
return gateSection;`)();
  const samples=[];
  const c=Math.cos(values.gate.angle),s=Math.sin(values.gate.angle);
  for(let i=-74;i<=72;i++){
    for(const [offset,hit] of [[0,true],[-26,true],[26,true],[-34,false],[34,false]]){
      const [x,,z]=section(i*values.gate.span/144,offset);
      samples.push([`${x*c-z*s},${z*c+x*s}`,hit]);
    }
  }
  assert.deepEqual(cli('--check-bridge-deck-points',...samples.map(x=>x[0])),samples.map(x=>x[1]));
  console.log(samples.length+' original curved deck side/center points agree with the native mask');
}
const surface=cli('--check-bridge-landmark',id);
assert.equal(surface.length,bridge.indices.length*8);
let mismatched=0,maxPosition=0,maxNormal=0;
for(let i=0;i<bridge.indices.length;i++){
  const j=bridge.indices[i]*10;
  for(let n=0;n<6;n++){
    const actual=Math.fround(surface[8*i+n]),expected=bridge.vertices[j+n],error=Math.abs(actual-expected);
    if(actual!==expected)mismatched++;
    if(n<3)maxPosition=Math.max(maxPosition,error);else maxNormal=Math.max(maxNormal,error);
    assert(error<0.0002,JSON.stringify({i,n,actual,expected}));
  }
  assert.equal(surface[8*i+6],bridge.vertices[j+9]);
  assert.equal(surface[8*i+7],bridge.vertices[j+8]);
}
console.log(`${bridge.indices.length} ${name} triangle vertices; pinned paint/datum exact; f32 component differences ${mismatched}; max position ${maxPosition} m, normal ${maxNormal}`);
const root=fs.mkdtempSync(path.join(os.tmpdir(),'tailfin-brooklyn-'));
try {
  fs.writeFileSync(path.join(root,'surface.json'),JSON.stringify({latitude:at[0],longitude:at[1],spacing:125,baseDEM:0,baseColor:0,vectorSurfaceZoom:4}));
  for(const [layer,pixel] of [['elevation',[128,100,0]],['imagery',[100,110,120]]]){
    const dir=path.join(root,layer,'0');fs.mkdirSync(dir,{recursive:true});
    const bytes=Buffer.alloc(256*256*3);for(let i=0;i<bytes.length;i+=3)bytes.set(pixel,i);
    fs.writeFileSync(path.join(dir,'0-0.rgb'),bytes);
  }
  const directory=path.join(root,'vectors','4');fs.mkdirSync(directory,{recursive:true});
  const site=at.join(',');
  assert.deepEqual(cli('--check-vector-building-geometry',root,site),{positions:[],normals:[]});
  // Valid empty transportation MVT layer: no mapped features except the known local landmark.
  const name=Buffer.from('transportation');
  const layer=Buffer.concat([Buffer.from([10,name.length]),name,Buffer.from([120,2])]);
  const x=Math.floor((at[1]+180)/360*16),y=Math.floor((1-Math.asinh(Math.tan(at[0]*Math.PI/180))/Math.PI)*8);
  for(let j=y-1;j<=y+1;j++)for(let i=x-1;i<=x+1;i++)fs.writeFileSync(path.join(directory,i+'-'+j+'.pbf'),Buffer.concat([Buffer.from([26,layer.length]),layer]));
  const data=cli('--check-vector-building-geometry',root,site);
  assert.equal(data.positions.length,bridge.indices.length*3);
  // Authored sea-level geometry never adds the fixture's artificial 100 m ground datum.
  for(let i=0;i<bridge.indices.length;i++)for(let axis=0;axis<3;axis++){
    assert(Math.abs(data.positions[i*3+axis]-surface[i*8+axis])<0.00001,'window anchor cannot displace geometry');
  }
  if(id==='gate'){
    fs.writeFileSync(path.join(root,'surface.json'),JSON.stringify({latitude:at[0],longitude:at[1],spacing:20,baseDEM:0,baseColor:0,vectorSurfaceZoom:4}));
    assert.deepEqual(cli('--check-vector-building-geometry',root,site),{positions:[],normals:[]});
  }
  console.log('Local bridge window: requires complete coverage, holds sea-level datum on raised synthetic terrain');
} finally {fs.rmSync(root,{recursive:true,force:true})}
