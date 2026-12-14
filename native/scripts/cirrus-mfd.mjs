import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const src=execFileSync('git',['show',pin+':src/avionics/mfd-renderer.ts'],{encoding:'utf8'});
const expr=name=>src.match(new RegExp('const '+name+' = ([^;]+);'))[1];
const names=['rpmFrac','turboBoost','manIn','manFrac','pctPower','fflowGph','titF','oilPsi','oilTempF'];
const plan=new Function('t','clamp',names.map(n=>'const '+n+'='+expr(n)+';').join('\n')+
 'return [rpmFrac,manIn,manFrac,pctPower,fflowGph,titF,oilPsi,oilTempF];');
const terms=['eisW','mapX','mapY','mapW','mapH','mapCx','mapCy','rangeRingR','rangeNm','pxPerMeter','toMapX','toMapY'];
const projection=new Function('t','wx','wz','SCREEN_W','NM_TO_METERS',
 terms.map(n=>'const '+n+'='+expr(n).replace(/\b(w[xyz]): number/g,'$1')+';').join('\n')+
 'const u=toMapX(wx),v=toMapY(wz), a=-t.headingDeg*Math.PI/180;'+
 'return [(mapCx+Math.cos(a)*u-Math.sin(a)*v)/2,(mapCy+Math.sin(a)*u+Math.cos(a)*v)/2];');
const replay='native/.build/debug/TailfinReplay';
const out=JSON.parse(execFileSync(replay,['--cirrus-mfd-source']));
assert.equal(out.length,256);
for(const [i,row] of out.entries()){
 const t={rpm:i*14,throttle:(i%131-10)/100,altFt:i%2===0?19999.9:20000,posX:i*432,posZ:-i*104,headingDeg:i*1.77};
 const x=24000-i*132,z=8000-i*784;
 [...plan(t,(u,a,b)=>Math.max(a,Math.min(b,u))),...projection(t,x,z,1024,1852),x,z].forEach(
  (v,j)=>assert.ok(Math.abs(v-row[j])<1e-9,`row ${i}, field ${j}: ${v}, ${row[j]}`));
}
const pixels=variant=>execFileSync(replay,['--cirrus-mfd-rgba',variant],{maxBuffer:800_000});
const fixture=pixels('fixture'),missing=pixels('missing');
assert.equal(fixture.length,512*320*4);assert.equal(missing.length,fixture.length);
const at=(b,x,y)=>[...b.subarray(4*(y*512+x),4*(y*512+x+1))];
// Same engine instrument panel; only supplied topographic data is different.
for(let y=26;y<304;y++)assert.deepEqual(fixture.subarray(y*2048,y*2048+124*4),missing.subarray(y*2048,y*2048+124*4));
assert.deepEqual(at(missing,330,191),[7,29,58,255]);
assert.notDeepEqual(at(fixture,330,191),at(missing,330,191));
assert.deepEqual(at(fixture,138,188),at(missing,138,188)); // outside fixture coverage stays uncharted
assert.deepEqual(at(fixture,11,188),[40,199,111,255]);  // throttle/fuel flow bar
console.log('Cirrus MFD: 256 original engine and heading-up projection cases (3,072 fields); live RGB fixture vs missing coverage.');
