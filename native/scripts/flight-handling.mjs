import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync,mkdtempSync,writeFileSync,existsSync,symlinkSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes} from 'node:module';
const lateral=readFileSync('src/simulation/lateral-control.ts','utf8').replace(/^import .*$/gm,'');
const math=readFileSync('src/engine/core/math.ts','utf8');
const defs=['clamp','damp','wrapAngleRad'].map(k=>math.match(new RegExp('export function '+k+'\\([^]*?\\n}'))[0]).join('\n');
const Controller=new Function('const DEG_TO_RAD=Math.PI/180,GRAVITY=9.80665;'+stripTypeScriptTypes(defs+'\n'+lateral,{mode:'strip'}).replaceAll('export ','')+';return LateralControl')();
const folder=mkdtempSync(join(tmpdir(),'tailfin-handling-')),file=join(folder,'handling.json');
const bin='native/.build/debug/TailfinMetal',replay='native/.build/debug/TailfinReplay';
const get=(...a)=>JSON.parse(execFileSync(bin,['--handling-local',file,...a]));
try {
  assert.deepEqual(get(),{turnResponse:'standard',autoLevel:true,version:1});
  assert.equal(existsSync(file),false);
  writeFileSync(file,'{"turnResponse":"legacy","autoLevel":4}');
  assert.deepEqual(get(),{turnResponse:'standard',autoLevel:true,version:1});
  let count=0,max=0;
  for(const response of ['gentle','standard','quick'])for(const autoLevel of [false,true]){
    assert.deepEqual(get(response,String(autoLevel)),{turnResponse:response,autoLevel,version:1});
    assert.deepEqual(get(),{turnResponse:response,autoLevel,version:1});
    const ctrl=new Controller();ctrl.reset(3.12);
    const rows=JSON.parse(execFileSync(replay,['--lateral',file]));
    for(let i=0;i<480;i++){
      const track=ctrl.step({dt:i%11===0?.033:1/60,speedMps:i<160?41:82,rollAxis:i<100?1:i<200?-1:0,
          rudderAxis:i%80<20?1:0,gustRad:.013,autopilotBankRad:i>=320?-.15:null,
          tuning:{rate:45,acceleration:96,bank:36,pedal:7,autopilot:21,ramp:.8,gain:3.4,lag:.3},
          response,autoLevel,level:i===240});
      const expected=[track,ctrl.trackYawRad,ctrl.yawRad,ctrl.bankRightRad,ctrl.rollRateRadS,ctrl.aileron,ctrl.rudder];
      expected.forEach((v,j)=>{max=Math.max(max,Math.abs(v-rows[i][j]));count++;});
    }
  }
  assert(max<=1e-13,max);
  const outside=join(folder,'outside.json');writeFileSync(outside,'{}');
  rmSync(file);symlinkSync(outside,file);
  assert.notEqual(spawnSync(bin,['--handling-local',file,'quick','false']).status,0);
  assert.equal(readFileSync(outside,'utf8'),'{}');
  rmSync(file);writeFileSync(file,'{"untouched":"other data"}');
  assert.notEqual(spawnSync(bin,['--handling-local',file,'quick','false']).status,0);
  assert.equal(readFileSync(file,'utf8'),'{"untouched":"other data"}');
  console.log(`Flight handling: all six saved response/release settings drive ${count} upstream-comparable values (max delta ${max}); foreign and symlink file data untouched.`);
}finally {rmSync(folder,{recursive:true,force:true});}
