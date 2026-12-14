import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes as types} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=file=>execFileSync('git',['show',pin+':src/'+file],{encoding:'utf8'});
const put=get('avionics/widebody-displays.ts'),assembly=get('aircraft/models/a350/assemble.ts');
const id=types(put.match(/function id\([\s\S]*?\n\}/)[0]);
const fields=put.match(/for \(const \[i, name, value\] of (\[[\s\S]*?\]) as const\)/)[1];
const oracle=new Function('f',id+';return '+fields+'.map(r=>r[2]);');
const realCadence=new Function('let stamp=-1;return elapsed=>{'+put.match(/const full = .*;/)[0]+';if(full)stamp=elapsed;return full;};')();
const gain=new Function('daylight','return '+assembly.match(/readout.emissiveIntensity = ([^;]+);/)[1]);
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--airbus-readout-source']));
assert.equal(rows.length,160);
for(const [i,row] of rows.entries()){
 const t={headingDeg:i*3.141%360,iasKt:i*2.7,selectedAltM:i*66.2,vsiFpm:i*88.8-6500};
 assert.deepEqual(row.values,oracle(t));
 const elapsed=(i<80?i:i-80)*0.019;
 assert.equal(row.refresh,realCadence(elapsed));
 const s=Math.min(1,Math.max(0,(i%70-40+5)/24));
 assert.ok(Math.abs(row.gain-gain(s*s*(3-2*s)))<1e-12);
}
const fixture=execFileSync('native/.build/debug/TailfinReplay',['--airbus-readout-rgba']);
const color=(x,y)=>[...fixture.subarray(4*(y*512+x),4*(y*512+x+1))];
assert.equal(fixture.length,512*50*4);
assert.deepEqual(color(0,0),[48,57,68,255]);
assert.deepEqual(color(40,6),[11,16,21,255]);
assert.ok(fixture.includes(0xeb));
console.log('A350 FCU: 160 original values/cadence/gain frames and portable readout pixels.');
