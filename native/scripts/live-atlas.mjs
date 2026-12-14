import assert from 'node:assert/strict';
import {mkdtempSync,mkdirSync,writeFileSync,rmSync,readFileSync} from 'node:fs';
import {spawnSync,execFileSync} from 'node:child_process';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {loadUpstream,source as pin} from './export-local-atlas.mjs';
const shell='native/.build/debug/TailfinMetal';
const root=mkdtempSync(join(tmpdir(),'tailfin-live-atlas-'));
const {catalog}=loadUpstream('en'),item=catalog.destinations.find(x=>x.id==='lofoten-islands');
const report=(...args)=>JSON.parse(execFileSync(shell,args));
const check=(around,framed,aircraft)=>['--check-live-atlas',root,around,framed,aircraft];
const atlasPath=join(root,'atlas.json');
try {
  const pinned=execFileSync('git',['show',pin+':src/ui/atlas/Destinations.tsx'],{encoding:'utf8'});
  assert(pinned.includes('rememberDestination(selected);'));
  for(const type of ['elevation','imagery']){
    const d=join(root,type,'0');mkdirSync(d,{recursive:true});const tile=Buffer.alloc(256*256*3);
    for(let i=0;i<tile.length;i+=3)tile.set(type==='elevation'?[135,208,0]:[50,70,82],i);
    writeFileSync(join(d,'0-0.rgb'),tile);
  }
  writeFileSync(join(root,'surface.json'),JSON.stringify({latitude:item.launch.lat,longitude:item.launch.lon,spacing:450,baseDEM:0,baseColor:0}));
  writeFileSync(atlasPath,JSON.stringify(catalog));
  for(const profile of ['light','heavy']) for(const mode of ['chase','survey','formation']){
    const opt=['--atlas-world-check',atlasPath,root,item.id,profile,mode];
    const earlier=report(...opt),frame=earlier.frame,around=item.launch.lat+','+item.launch.lon;
    const native=report(...check(around,earlier.canonicalCode,profile));
    assert.equal(native.canonicalCode,earlier.canonicalCode);
    assert.equal(native.frame.shotId,frame.shotId);assert.equal(native.frame.aircraft,frame.aircraft);
    assert.equal(native.frame.weather,frame.weather);assert(Math.abs(native.yaw-earlier.yaw)<1e-4);
    for(let i=0;i<3;i++)assert(Math.abs(native.position[i]-earlier.position[i])<1);
    assert((mode!=='chase')===!!native.subjectPosition);
  }
  const earlier=report('--atlas-world-check',atlasPath,root,item.id,'light','survey');
  const valid=earlier.canonicalCode,around=item.launch.lat+','+item.launch.lon;
  const failure=(args)=>assert.notEqual(spawnSync(shell,args).status,0);
  failure(check(around,valid,'heavy'));
  failure(check(around,valid.replace(/targetX=[^;]+/,'targetX=140000').replace(/;elev=[^;]+/,';elev=1400'),'light'));
  failure(check('35,-83',valid,'light'));
  assert.equal(report(...check(around,valid,'light')).canonicalCode,valid);
  const main=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
  assert(main.indexOf('let destination=try? LiveAtlasPreflight.prepare')<main.indexOf('openingFlyby=destination'));
  console.log('Live Atlas: both aircraft × all three pinned Lofoten approaches, exact framed restore, rejects uncovered aircraft or subject and profile mismatch without changing the active flight.');
}finally{rmSync(root,{recursive:true,force:true});}
