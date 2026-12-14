import assert from 'node:assert/strict';
import {mkdtempSync,rmSync,writeFileSync,readFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {execFileSync,spawnSync} from 'node:child_process';
const original=new Function(stripTypeScriptTypes(readFileSync('src/gameplay/timed-course.ts','utf8'),{mode:'strip'})
  .replace(/^import.*$/gm,'').replaceAll('export ','')+'\nreturn createTimedCourse;')();
const folder=mkdtempSync(join(tmpdir(),'tailfin-course-')),file=join(folder,'route.json');
const bin='native/.build/debug/TailfinMetal';
const p=(lat,lon)=>({lat,lon});
const gate=(lat,lon,radiusM)=>({lat,lon,radiusM});
const sample=(dt,lat,lon)=>({dt,position:p(lat,lon)});
let checks=0;
function run(c,start,samples) {
  writeFileSync(file,JSON.stringify({course:c,start,samples}));
  const oracle=original(c,start),expected=[oracle.status()];
  for(const {dt,position} of samples) {oracle.step(dt,position);expected.push(oracle.status());}
  const output=JSON.parse(execFileSync(bin,['--course-replay',file]));
  assert.equal(expected.length,output.length);
  for(const [i,x] of output.entries()) {
    const {elapsedSeconds:xTime,...xStatus}=x;
    const {elapsedSeconds:yTime,...yStatus}=expected[i];
    assert.deepEqual(xStatus,yStatus);
    assert(Math.abs(xTime-yTime)<2e-8);
    checks++;
  }
}
try {
  const sweep=[gate(20,179.999,80),gate(20,-179.999,80),gate(20,-179.996,54)];
  for(const limitSeconds of [.01,.25,.8,1.0,1.5,4])
    run({gates:sweep,limitSeconds},p(20,179.996),[sample(0,20,179.999),sample(1,20,-179.995),sample(1,20,179.996)]);
  for(let i=0;i<250;i++){
    const lat=-80+i*.64,lon=Math.sin(i)*158,limitSeconds=1.7+i/190;
    const gates=[gate(lat,lon+.0021,48+i%50),gate(lat,lon+.0058,21+i%30),gate(lat,lon+.0096,12+i%9)];
    const samples=Array.from({length:12},(_,j)=>sample(.135+i%4*.027,lat,lon+.00093*j));
    run({gates,limitSeconds},p(lat,lon),samples);
  }
  for(const course of [{gates:[],limitSeconds:1},{gates:[gate(90,0,20)],limitSeconds:1},{gates:[gate(0,0,-1)],limitSeconds:1},{gates:sweep,limitSeconds:0}]){
    writeFileSync(file,JSON.stringify({course,start:p(0,0),samples:[]}));
    assert.equal(spawnSync(bin,['--course-replay',file]).status,1);
  }
}finally{rmSync(folder,{recursive:true,force:true});}
console.log(`Timed-course oracle: ${checks} exact state transitions, timestamps within 20 ns, geographic wrap and four invalid plans.`);
