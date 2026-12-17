import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';

const argv=process.argv.slice(2), sourceIndex=argv.indexOf('--source');
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert(/controllerForLaunch\(view.handling.quality,\s*supplied:supplied,explicitHandling:handlingURL != nil\)/.test(host));
const core=readFileSync('native/Sources/TailfinCore/FlightQuality.swift','utf8');
assert(/if supplied.isEmpty && !explicitHandling \{return controller\(preference \?\? \.auto\)\}/.test(core));
const expected={
 slow:{initial:'high',change:[[275,'balanced']],final:'balanced'},
 fast:{initial:'high',change:[[920,'ultra']],final:'ultra'},
 pinned:{initial:'balanced',change:[],final:'balanced'}
};
if(sourceIndex>=0) {
 assert(argv[sourceIndex+1],'--source needs an exact pinned original source file');
 const bytes=readFileSync(argv[sourceIndex+1]);
 const sha=createHash('sha1').update('blob '+bytes.length+'\0').update(bytes).digest('hex');
 assert.equal(sha,'518ab769a425eda5b3dff59d199a0dffb0f0c48a');
 const code=stripTypeScriptTypes(bytes.toString('utf8'),{mode:'strip'})
  .replace(/^import .*?;\s*$/gm,'').replace(/\bexport\s+/g,'');
 const make=new Function(code+'\nreturn createFlightQuality;')();
 const trace=(mode,ms,count)=>{
  const controller=make(()=>{},mode);
  let level=controller.status().level;
  const initial=level,change=[];
  for(let i=1;i<=count;i++){
   controller.observe(ms);
   const next=controller.status().level;
   if(next!==level){level=next;change.push([i,next]);}
  }
  return {initial,change,final:level};
 };
 const source={slow:trace(undefined,40,330),fast:trace(undefined,10,1100),pinned:trace('balanced',10,1100)};
 assert.deepEqual(source,expected);
 console.log(JSON.stringify({pinnedOriginalSource:sha,...source}));
}
if(!argv.includes('--source-only')) {
 const bin=process.env.TAILFIN_METAL??'native/.build/debug/TailfinMetal';
 // Swift's Encodable reports [frame,level] as named rows; compare the exact frame.
 const r=JSON.parse(execFileSync(bin,['--check-launch-quality'],{encoding:'utf8',timeout:15000}));
 const rows=({initial,changes,final})=>({initial,change:changes.map(({frame,level})=>[frame,level]),final});
 assert.deepEqual(rows(r.slow),expected.slow);
 assert.deepEqual(rows(r.fast),expected.fast);
 assert.deepEqual(rows(r.pinned),expected.pinned);
 assert.equal(r.preservedChoices,15);assert.equal(r.isolatedLaunches,9);
 const refused=spawnSync(bin,['--check-launch-quality','not-a-path'],{encoding:'utf8',timeout:15000});
 assert.equal(refused.status,1);assert.equal(refused.stdout,'');
 console.log(JSON.stringify(r));
}
