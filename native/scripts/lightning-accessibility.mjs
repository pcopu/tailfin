import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,rmSync,readFileSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const folder=mkdtempSync(join(tmpdir(),'tailfin-reduced-flashes-')),file=join(folder,'flight.json');
const bin='native/.build/debug/TailfinMetal',replay='native/.build/debug/TailfinReplay';
const source=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/atmosphere/lightning-pass.ts'],{encoding:'utf8'});
const energy=source.match(/energy.value = ([^;]+);/)[1];
const intensity=source.match(/u\.uLightningIntensity.value = ([^;]+);/)[1];
const oracle=new Function('active','reduced','time',`return [${intensity},${energy}];`);
try {
  const local=(...a)=>JSON.parse(execFileSync(bin,['--handling-local',file,...a]));
  assert.equal(local().reduceFlashes,undefined);
  writeFileSync(file,'{"autoLevel":false,"reduceFlashes":"not bool"}');
  assert.equal(local().reduceFlashes,undefined);
  for(const value of ['true','false','auto']){
    const expected=value==='auto'?undefined:value==='true';
    assert.equal(local('gentle','false',value).reduceFlashes,expected);
    assert.equal(local('quick','true').reduceFlashes,expected);
    assert.equal(local().reduceFlashes,expected);
  }
  const before=readFileSync(file,'utf8');
  assert.notEqual(spawnSync(bin,['--handling-local',file,'standard','false','invalid']).status,0);
  assert.equal(readFileSync(file,'utf8'),before);
  const outputs=JSON.parse(execFileSync(replay,['--lightning-visual-policy']));
  let checked=0;
  for (const row of outputs) {
    const [i,c,s,active,reduced,actualI,actualE]=row;
    const result=oracle(Boolean(active),Boolean(reduced),{intensity:i,channel:c,soft:s});
    assert.deepEqual([actualI,actualE],result);checked+=2;
  }
  console.log(`Exact pinned flash-accessibility branch: ${checked} values. Automatic and explicit preferences persist without clobbering existing controls.`);
}finally{rmSync(folder,{recursive:true,force:true});}
