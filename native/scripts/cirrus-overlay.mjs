import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes as types} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=p=>execFileSync('git',['show',pin+':src/'+p],{encoding:'utf8'});
const regions=get('config/regions.catalog.ts');
const waypoints=new Function('return '+regions.match(/GRAND_TOUR_WAYPOINTS: readonly GrandTourWaypoint\[\] = (\[[\s\S]*?\]) as const;/)[1])();
const canvas=get('avionics/canvas-primitives.ts'),over=get('avionics/pfd-overlays.ts');
const src=(input,start,end)=>types(input.slice(input.indexOf(start),end?input.indexOf(end):input.length)).replaceAll('export ','');
const nav=new Function('GRAND_TOUR_WAYPOINTS','NM_TO_METERS',src(canvas,'export function tourFixLabel','export function hasDrawableDimensions')+';return computeActiveNavSolution;')(waypoints,1852);
const alerts=new Function(src(over,'export function drawPfdAnnunciators')+';return drawPfdAnnunciators;')();
const hsi=new Function('DEG_TO_RAD','pad3',src(over,'export function drawPfdHsi','export function drawPfdCornerBoxes')+';return drawPfdHsi;')(Math.PI/180,String);
const bar=new Function('SCREEN_W',src(canvas,'export function drawSoftkeyBar','export function drawArcGauge')+';return drawSoftkeyBar;')(1024);
let message,arrow,rotation=0,stack=[];
const ctx={fillRect(){},strokeRect(){},arc(){},beginPath(){},closePath(){},stroke(){},fill(){},translate(){},
 save(){stack.push(rotation);},restore(){rotation=stack.pop();},rotate(a){rotation+=a;},
 moveTo(x,y){if(x===0&&y===-88){arrow=[44*Math.sin(rotation),-44*Math.cos(rotation)];}},lineTo(){},fillText(t){message=t;}};
const output=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--cirrus-overlay-source']));
for(const [i,row] of output.entries()){
 const known=i%5!==0,elapsed=i*0.07;
 const t={headingDeg:row.heading,posX:i*111.3,posZ:i*89-2000,tourWaypointIndex:i%3===0?null:i%8,
  locationLabel:'LOCAL TEST',aglFt:known?(i%4<2?100:1150)/0.3048:Infinity,
  onGround:i%13===0,weather:row.weather,stall:i%7<2};
 const ref=nav(t);
 assert.equal(row.label,ref.waypointName);
 assert.ok(Math.abs(row.bearing-ref.bearingDeg)<1e-10);
 if(ref.distanceNm===null)assert.equal(row.distance,null);
 else assert.ok(Math.abs(row.distance-ref.distanceNm)<1e-10);
 hsi(ctx,512,t,ref);arrow.forEach((v,j)=>assert.ok(Math.abs(v-row.vector[j])<1e-10));
 message=null;
 if(i%11===0 && (t.stall || (t.aglFt<450&&!t.onGround)))alerts(ctx,512,0,t);
 else alerts(ctx,512,elapsed,t);
 assert.equal(row.alert,message==='IMC STORM · FLY G1000'?'IMC STORM':message);
 const ft=Math.round(((4000+i*31)/0.3048)/100)*100;
 assert.equal(row.target,ft>=18000?'FL'+(ft/100):ft+'FT');
}
for(const path of ['pfd','mfd']){
 const labels=Function('return '+get('avionics/'+path+'-renderer.ts').match(/drawSoftkeyBar\(ctx, (\[[\s\S]*?\])\);/)[1])();
 const placements=[];
 bar({...ctx,fillText:(s,x,y)=>placements.push([s,x/2,y/2])},labels);
 assert.equal(placements.length,12);assert.equal(placements[0][2],312.5);
 const local=getLocalNav().match(new RegExp(path+'Keys=(\\[[^\\n]+\\])'))[1];
 assert.deepEqual(JSON.parse(local),labels);
}
function getLocalNav(){return execFileSync('cat',['native/Sources/TailfinCore/CirrusNavigation.swift'],{encoding:'utf8'});}
console.log('144 pinned Cirrus CDI, bearing, annunciator and target-altitude cases; shared original 12-key bars are display-only.');
const pixels=execFileSync('native/.build/debug/TailfinReplay',['--cirrus-overlay-rgba'],{maxBuffer:800_000});
const rgb=(x,y)=>[...pixels.subarray((y*512+x)*4,(y*512+x)*4+4)];
assert.equal(pixels.length,512*320*4);
assert.deepEqual(rgb(202,35),[220,38,38,255]); // flashing STALL frame
assert.deepEqual(rgb(256,204),[232,121,249,255]); // upward course needle on the HSI
assert.deepEqual(rgb(0,304),[53,72,95,255]); // shared softkey strip
