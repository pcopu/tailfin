import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes as types} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/avionics/synthetic-vision.ts'],{encoding:'utf8'});
const text=types(source.slice(source.indexOf('export function createSyntheticVision'),source.indexOf('/** A simulated weather return')).replace('export ',''));
const rgba=new Uint8ClampedArray(224*200*4);
const factory=new Function('createBuffer','clamp','DEG_TO_RAD',
 'const PFD_SCALE=6, PITCH_PX_PER_DEGREE=9.2, FOCAL_LENGTH=PITCH_PX_PER_DEGREE/DEG_TO_RAD/PFD_SCALE, WIDTH=224,HEIGHT=200,DEPTH_SLICES=80,HORIZON=78;'+
 text+';return createSyntheticVision;');
const make=factory(()=>({canvas:{},image:{data:rgba},ctx:{putImageData(){}}}),
 (v,a,b)=>Math.max(a,Math.min(v,b)),Math.PI/180);
const fixture=make((x,z)=>2200+1250*Math.sin(x*0.00014)+650*Math.cos(z*0.00023));
let rect;
fixture.draw({drawImage(...args){rect=args.slice(1);}},
 {locationLabel:'fixture',headingDeg:147,aglFt:(3100-1080)/0.3048,posX:2200,posY:3100,posZ:-4300},0);
assert.deepEqual(rect,[-672,-468,1344,1200]);
const render=mode=>execFileSync('native/.build/debug/TailfinReplay',['--cirrus-vision-rgba',mode],{maxBuffer:800_000});
assert.deepEqual(render('fixture'),Buffer.from(rgba));
assert.ok(rgba.some((v,i)=>i%4===3&&v>0));
assert.deepEqual(render('empty'),Buffer.alloc(rgba.length));
assert.equal(render('none').length,0);
const pfd=render('composite'),plain=render('plain');
assert.equal(pfd.length,512*320*4);assert.notDeepEqual(pfd,plain);
assert.deepEqual(pfd.subarray(0,27*512*4),plain.subarray(0,27*512*4));
console.log('Cirrus synthetic vision: all 179,200 original RGBA bytes match; independent unavailable/no coverage and PFD composite checks.');
