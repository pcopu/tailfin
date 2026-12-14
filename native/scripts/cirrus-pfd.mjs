import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes as types} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/avionics/pfd-renderer.ts'],{encoding:'utf8'});
const replay='native/.build/debug/TailfinReplay';
const get=name=>execFileSync(replay,['--cirrus-pfd-rgba',name],{maxBuffer:800_000});
const level=get('level'),turn=get('turn'),ocean=get('ocean');
for(const r of [level,turn,ocean])assert.equal(r.length,512*320*4);
assert.deepEqual(level,get('level'));
assert.notDeepEqual(level,turn);
const color=(im,x,y)=>[...im.subarray(4*(y*512+x),4*(y*512+x)+4)];
const rgb=c=>c.slice(1).match(/../g).map(v=>parseInt(v,16));
const layout=source.slice(source.indexOf('  const cx ='),source.indexOf('  terrainView?.draw'));
function getOriginal(region,altFt){
 const fills=[];
 const ctx={save(){},clearRect(){},beginPath(){},rect(){},clip(){},translate(){},scale(){},rotate(){},
  createLinearGradient(_x,y0,_z,y1){return {y0,y1,stops:[],addColorStop(t,c){this.stops.push([t,c]);}};},
  fillRect(...rect){fills.push([rect,this.fillStyle]);}};
 new Function('ctx','t','SCREEN_W','SCREEN_H','PITCH_PX_PER_DEGREE','ATTITUDE_Y','DEG_TO_RAD','clamp',layout)(
  ctx,{region,altFt,rollDeg:0,pitchDeg:0},1024,640,9.2,310*640/(202*1024),Math.PI/180,(x,a,b)=>Math.max(a,Math.min(b,x)));
 return fills;
}
function ref(g,y){
 const t=Math.min(1,Math.max(0,(y-g.y0)/(g.y1-g.y0)));
 const [a,b,c]=g.stops,k=t<b[0]?[a,b]:[b,c];
 const f=(t-k[0][0])/(k[1][0]-k[0][0]);
 return [...rgb(k[0][1]).map((v,j)=>Math.round(v*(1-f)+rgb(k[1][1])[j]*f)),255];
}
for(const [pixels,region,altFt,roll,pitch] of [[level,'unknown',6562,0,0],[ocean,'open-ocean',6562,0,0],[turn,'unknown',18628,-.52,.2]]){
 const maps=getOriginal(region,altFt);
 const sy=310*640/(202*1024);
 for(const [x,y] of [[114,66],[358,80],[202,97],[300,102],[170,185],[360,215],[301,234],[189,239]]){
   const angle=-roll;
   const v=-Math.sin(angle)*(2*x+1-512)+Math.cos(angle)*(2*y+1-266)/sy-pitch*180/Math.PI*9.2;
   const expected=ref(maps[Number(v>=0)][1],v);
   assert.deepEqual(color(pixels,x,y),expected,`pixel ${x},${y}`);
 }
}
const speedBlock=source.slice(source.indexOf('  const spdX ='),source.indexOf('  const minVisibleKt ='));
const speedBands=[];
new Function('ctx','t','Math',types(speedBlock))({
 fillRect(x,y,w,h){if(x===161)speedBands.push([this.fillStyle,y,y+h,w]);},
 strokeRect(){},fillText(){},save(){},beginPath(){},rect(){},clip(){}
},{iasKt:42*1.94384449*Math.sqrt((((288.15-0.0065*2000)/288.15)**4.2558797))},Math);
assert.equal(speedBands.length,5);
for(const y of [69,91,121,163,205]){
 const original=speedBands.filter(([,lo,hi])=>2*y+1>=lo&&2*y+1<hi).at(-1);
 if(original)assert.deepEqual(color(level,81,y),[...rgb(original[0]),255]);
}
assert.deepEqual(color(level,23,136),[5,9,16,255]); // genuine numerical tape housing
assert.deepEqual(color(level,481,137),[244,114,182,255]); // centred vertical velocity
assert.notDeepEqual(color(turn,481,137),[244,114,182,255]); // climb moves the pointer
console.log('Cirrus PFD: deterministic 512×320 RGBA level/turn/ocean pixels, original gradients/bands, instrument motion.');
