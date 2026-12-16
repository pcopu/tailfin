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

// Replay the original drawImage extent in map-local display coordinates. At
// half scale the current SW/NE corners must go through the same rotation as the
// original route. The fixture samples a linear RGB field so its interpolated
// value has a closed form, independent of the Swift sampler.
const rectTerms=['spanW','spanH','imgLeft','imgTop'];
const element=new Function('t','satelliteMapSource','pxPerMeter',
  rectTerms.map(n=>'const '+n+'='+expr(n)+';').join('\n')+
  'return [imgLeft/2,imgTop/2,spanW/2,spanH/2];');
const dims={minX:-6000,maxX:6000,minZ:-6000,maxZ:6000};
const extent=element({posX:0,posZ:0},dims,205/(25*1852));
const color=src.match(/ctx.fillStyle = 'rgba\((5, 12, 24, 0\.16)\)'/)[1].split(', ').map(Number);
const [, , , alpha]=color;
let inside=0,outside=0;
for(const heading of [0,90,173,270]) {
 const b=pixels('sat-'+heading), t={posX:0,posZ:0,headingDeg:heading};
 const center=projection(t,0,0,1024,1852);
 const east=projection(t,1000,0,1024,1852).map((v,k)=>v-center[k]);
 const south=projection(t,0,1000,1024,1852).map((v,k)=>v-center[k]);
 const norm=east[0]**2+east[1]**2;
 const [left,top,w,h]=extent;
 const step=Math.sqrt(norm);
 for(let y=148;y<206;y++) for(let x=289;x<348;x++) {
   if((x>=315 && x<=321) && (y>=171 && y<=178)) continue; // ownship anchor
   const dx=x-center[0],dy=y-center[1];
   const wx=(dx*east[0]+dy*east[1])/step,wz=(dx*south[0]+dy*south[1])/step;
   const u=(wx-left)/w,v=(wz-top)/h;
   if([u,v].some(z=>Math.abs(z)<1e-10 || Math.abs(z-1)<1e-10)) continue; // independent algebra at the image edge
   const rgb=at(b,x,y);
   const rgbExpected=u>=0&&u<=1&&v>=0&&v<=1
     ? [18+12*15*u,21+12*17*v,5+12*3*u+12*8*v].map((z,i)=>Math.round((1-alpha)*z+alpha*color[i]))
     : [7,29,58];
   if(u>=0&&u<=1&&v>=0&&v<=1) inside++;else outside++;
   assert.deepEqual(rgb,[...rgbExpected,255],heading+': '+x+','+y);
 }
 for(let y=26;y<304;y++)assert.deepEqual(b.subarray(y*2048,y*2048+124*4),missing.subarray(y*2048,y*2048+124*4));
 assert.notDeepEqual(b.subarray(5*2048,24*2048),fixture.subarray(5*2048,24*2048));
}
assert.deepEqual(pixels('sat-90'),pixels('sat-90-opaque'));
assert.deepEqual(pixels('sat-90-bad'),missing);
console.log('Cirrus satellite: '+inside+' original heading-up, tinted RGB hits and '+outside+
 ' uncharted pixels across four headings; engine kept, water classification alpha ignored, malformed grid refused.');
