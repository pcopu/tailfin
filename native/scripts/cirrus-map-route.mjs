import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=p=>execFileSync('git',['show',pin+':src/'+p],{encoding:'utf8'});
const regions=get('config/regions.catalog.ts'),mfd=get('avionics/mfd-renderer.ts');
const route=new Function('return '+regions.match(/GRAND_TOUR_WAYPOINTS: readonly GrandTourWaypoint\[\] = (\[[\s\S]*?\]) as const;/)[1])();
const coords=(name)=>mfd.match(new RegExp('const '+name+' = ([^;]+);'))[1];
const terms=['eisW','mapX','mapY','mapW','mapH','mapCx','mapCy','rangeRingR','rangeNm','pxPerMeter','toMapX','toMapY'];
const project=new Function('t','wp','SCREEN_W','NM_TO_METERS',
 terms.map(n=>'const '+n+'='+coords(n).replace(/\b(w[xyz]): number/g,'$1')+';').join('\n')+
 'const u=toMapX(wp.x),v=toMapY(wp.z), a=-t.headingDeg*Math.PI/180;return [(mapCx+Math.cos(a)*u-Math.sin(a)*v)/2,(mapCy+Math.sin(a)*u+Math.cos(a)*v)/2];');
const exe='native/.build/debug/TailfinReplay';
const cases=JSON.parse(execFileSync(exe,['--cirrus-map-route-source']));
for(const [i,r] of cases.entries()){
 assert.equal(r.points.length,8);
 for(const [j,p] of r.points.entries()){
   const expected=project({headingDeg:i*17.3,posX:i*928-9500,posZ:1800-i*940},route[j],1024,1852);
   expected.forEach((v,k)=>assert.ok(Math.abs(v-p[k])<1e-9));
 }
 assert.equal(r.active,i%8);
 for(const [j,p] of r.clipped.entries()) if(p.length){
   const a=r.points[j],b=r.points[(j+1)%8];
   for(const [x,y] of p) {
     assert.ok(x>=125-1e-10&&x<=510.5+1e-10&&y>=27-1e-10&&y<=302.5+1e-10);
     assert.ok(Math.abs((x-a[0])*(b[1]-a[1])-(y-a[1])*(b[0]-a[0]))<1e-7);
   }
 }
}
const r=execFileSync(exe,['--cirrus-map-route-rgba','route'],{maxBuffer:800000});
const plain=execFileSync(exe,['--cirrus-map-route-rgba','heading'],{maxBuffer:800000});
const color=(a,x,y)=>a[(512*y+x)*4]===0xe8&&a[(512*y+x)*4+1]===0x79&&a[(512*y+x)*4+2]===0xf9;
let drawn=0;
for(let y=27;y<=302;y++)for(let x=0;x<512;x++){
 if(color(r,x,y)){assert.ok(x>=125&&x<=510);drawn++;}
 assert.equal(color(plain,x,y),false);
}
assert.ok(drawn>100);
console.log('Cirrus routed MFD: exact upstream projection, active fixes, bounded clipped legs, and zero invented route pixels in heading mode.');
