import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'tailfin-vector-'));
const b=(...a)=>Buffer.concat(a.map(x=>Buffer.isBuffer(x)?x:Buffer.from(x)));
function v(n){const a=[];while(n>=128){a.push(128+n%128);n=Math.floor(n/128)}a.push(n);return Buffer.from(a)}
const num=(f,x)=>b(v(f*8),v(x));
const field=(f,x)=>{x=Buffer.from(x);return b(v(f*8+2),v(x.length),x)};
const words=(...values)=>b(...values.map(v));
const d=x=>x<0?-2*x-1:2*x;
const ring=(x,y,w,h)=>words(9,d(x),d(y),26,d(w),0,0,d(h),d(-w),0,15);
const feature=(type,g,tags=Buffer.alloc(0))=>b(num(3,type),field(2,tags),field(4,g));
const layer=(name,features,keys=[],values=[])=>field(3,b(field(1,name),num(5,256),num(15,2),...features.map(x=>field(2,x)),...keys.map(x=>field(3,x)),...values.map(x=>field(4,x))));
const road=(y,bridge)=>feature(2,words(9,0,d(y),10,d(256),0),words(0,0,1,bridge?1:2));
const tile=b(layer('water',[feature(3,b(ring(16,16,224,224),ring(48,-176,112,112)))]),layer('transportation',[road(40,true),road(200,false)],['class','brunnel'],['motorway','bridge','tunnel'].map(x=>field(1,x))));
const input=path.join(dir,'tile.pbf'),output=path.join(dir,'out.ppm');
const run=()=>spawnSync('swift',['run','--package-path','native','--skip-build','TailfinMetal','--preview-vector-surface',input,'256',output],{encoding:'utf8'});
try {
  fs.writeFileSync(input,tile);
  const r=run();assert.equal(r.status,0,r.stderr);
  const ppm=fs.readFileSync(output),header=Buffer.from('P6\n256 256\n255\n');
  assert.equal(ppm.length,header.length+256*256*3);
  assert.deepEqual(ppm.subarray(0,header.length),header);
  const px=(x,y)=>Array.from(ppm.subarray(header.length+3*(x+256*y),header.length+3*(x+256*y)+3));
  assert.deepEqual(px(60,40),[255,45,255]);
  assert.deepEqual(px(80,80),[0,0,0]);
  assert.deepEqual(px(32,200),[255,0,0]);
  assert.deepEqual(px(0,0),[0,0,0]);
  assert.equal(run().status,1,'must not overwrite existing file');
  fs.unlinkSync(output);
  fs.writeFileSync(input,tile.subarray(0,tile.length-1));
  assert.equal(run().status,1,'must reject a truncated tile');
  assert.equal(fs.existsSync(output),false);
  const world=path.join(dir,'world');fs.mkdirSync(world);
  function shelf(name,value) {
    fs.mkdirSync(path.join(world,name,'0'),{recursive:true});
    const data=Buffer.alloc(256*256*3);for(let i=0;i<data.length;i+=3)data.set(value,i);
    fs.writeFileSync(path.join(world,name,'0','0-0.rgb'),data);
  }
  shelf('elevation',[128,123,0]);shelf('imagery',[100,110,120]);
  fs.writeFileSync(path.join(world,'surface.json'),JSON.stringify({latitude:10,longitude:10,spacing:125,baseDEM:0,baseColor:0,vectorSurfaceZoom:4}));
  fs.mkdirSync(path.join(world,'vectors','4'),{recursive:true});
  const shoreline=path.join(world,'vectors','4','8-7.pbf');
  const check=()=>{
    const r=spawnSync('swift',['run','--package-path','native','--skip-build','TailfinMetal','--check-world-surface',world,'10,10'],{encoding:'utf8'});
    assert.equal(r.status,0,r.stderr);
    return JSON.parse(r.stdout);
  };
  const base=check();
  assert.equal(base.elevation,123);
  assert.deepEqual(base.rgba,[100,110,120,255]);
  fs.writeFileSync(shoreline,layer('water',[feature(3,ring(2,2,252,252))]));
  assert.deepEqual(check(),{...base,rgba:[60,91,105,255]});
  fs.writeFileSync(shoreline,Buffer.from([0xff]));
  assert.deepEqual(check(),base);
  fs.unlinkSync(shoreline);fs.symlinkSync(input,shoreline);
  assert.deepEqual(check(),base);
  console.log('Vector surface CLI: water, hole, bridge, excluded tunnel and reject paths passed');
} finally {fs.rmSync(dir,{recursive:true,force:true})}
