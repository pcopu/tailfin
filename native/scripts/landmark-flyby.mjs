import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,mkdirSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes} from 'node:module';
import {loadUpstream} from './export-local-atlas.mjs';
const {runtime,catalog}=loadUpstream('en');
const sites=new Map(runtime.GLOBAL_LANDMARKS.map(p=>[p.id,p]));
const pin=f=>stripTypeScriptTypes(readFileSync(f,'utf8'),{mode:'strip'})
  .replace(/^import\b[^;]*;\s*$/gm,'').replace(/^export /gm,'');
const original=new Function('findLandmarkById','landmarkToLocationResult','parseCoordinates',
  pin('src/navigation/flight-code.ts')+pin('src/navigation/flyby-link.ts')+'\nreturn {parseFlyby,flightCode};')(
  id=>sites.get(id),item=>item,()=>undefined);
const directory=mkdtempSync(join(tmpdir(),'tailfin-landmark-'));
const index=join(directory,'atlas.json'),bin='native/.build/debug/TailfinMetal';
try {
  writeFileSync(index,JSON.stringify(catalog));
  function check(raw,aircraft='heavy'){
    return spawnSync(bin,['--landmark-flyby-plan',index,raw,aircraft],{encoding:'utf8'});
  }
  let cases=0;
  for(const site of sites.values()){
    const code=original.flightCode({kind:'place',place:site});
    const raw=[site.id,code,`https://offline.invalid/path?flight=${encodeURIComponent(code)}#unused`][cases%3];
    const upstream=original.parseFlyby(raw);
    const result=check(raw,cases%2===0?'light':'heavy');
    assert.equal(result.status,0,result.stderr);
    const local=JSON.parse(result.stdout),frame=local.frame,over=runtime.overflight(upstream.place,7);
    assert.equal(local.id,site.id);assert.equal(local.code,code);assert.equal(local.coverage,'not-checked');
    assert.equal(frame.shotId,7);
    assert.deepEqual([frame.lat,frame.lon,frame.altM,frame.headingDeg],[over.lat,over.lon,over.recommendedAltM,over.headingDeg]);
    assert.deepEqual(frame.view.target,over.target);
    cases++;
  }
  const code='tf:version=1;landmark=lofoten-islands';
  for(const raw of [`#Tailfin ${code}`,`${code} #tailfin`,`?flight=${encodeURIComponent(code)}`]){
    assert.equal(original.parseFlyby(raw).place.id,'lofoten-islands');assert.equal(check(raw).status,0);
  }
  for(const raw of ['LOFOTEN-ISLANDS','not-a-place','#tailfin #tailfin '+code,code+';lat=5',code+';shot=7',code+';landmark=lofoten-islands',
    `?flight=${code}&flight=${code}`,`ftp://offline.invalid/?flight=${code}`,'x'.repeat(2049)]){
    assert.equal(original.parseFlyby(raw),undefined);assert.notEqual(check(raw).status,0);
  }
  const planned=JSON.parse(check(code).stdout), root=join(directory,'surface');mkdirSync(root);
  const {lat,lon}=planned.frame;
  const putConfig=spacing=>writeFileSync(join(root,'surface.json'),JSON.stringify({latitude:lat,longitude:lon,spacing,baseDEM:0,baseColor:0}));
  putConfig(450);
  const args=['--landmark-flyby-check',index,code,'heavy',root];
  function put(layer,rgb){
    const path=join(root,layer,'0');mkdirSync(path,{recursive:true});
    const data=Buffer.alloc(256*256*3);
    for(let i=0;i<data.length;i+=3)data.set(rgb,i);
    writeFileSync(join(path,'0-0.rgb'),data);
  }
  put('elevation',[128,100,0]);
  assert.notEqual(spawnSync(bin,args).status,0); // paired mode cannot be called with only DEM
  put('imagery',[140,160,160]);
  const ready=JSON.parse(execFileSync(bin,args));
  assert.equal(ready.coverage,'paired-local');assert.equal(ready.id,'lofoten-islands');
  assert.equal(ready.pose.frame.shotId,7);assert.equal(ready.pose.subjectPosition.length,3);
  putConfig(20);
  assert.notEqual(spawnSync(bin,args).status,0); // known elevation cannot excuse an off-mesh landmark
  console.log(`Landmark Flyby: ${cases} original destinations, canonical IDs/codes and formation targets exact; terrain and malformed-link refusal verified.`);
} finally {rmSync(directory,{recursive:true,force:true});}
