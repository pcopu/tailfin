import assert from 'node:assert/strict';
import {spawnSync,execFileSync} from 'node:child_process';
import {stripTypeScriptTypes} from 'node:module';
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
  const checkBuildings=()=>{
    const r=spawnSync('swift',['run','--package-path','native','--skip-build','TailfinMetal','--check-vector-building-geometry',world,'10,10'],{encoding:'utf8'});
    assert.equal(r.status,0,r.stderr);
    return JSON.parse(r.stdout);
  };
  assert.deepEqual(checkBuildings(),{positions:[],normals:[]});
  fs.unlinkSync(shoreline);
  // At lat/lon 10,10 the fixture's world grid covers the tile centre.
  // Survey-free: four vertices around the projected launch position.
  const n=16,tx=(10+180)/360*n,ty=(1-Math.asinh(Math.tan(10*Math.PI/180))/Math.PI)*n/2;
  const extent=65536;
  const x=Math.floor((tx-Math.floor(tx))*extent),y=Math.floor((ty-Math.floor(ty))*extent);
  const buildings=(features)=>field(3,b(field(1,'building'),num(5,extent),num(15,2),
    ...features.map(x=>field(2,x)),...['render_height','render_min_height','hide_3d','colour'].map(x=>field(3,x)),
    ...[num(5,60),num(5,8),num(7,1),num(5,10),field(1,"  Blue ")].map(x=>field(4,x))));
  const rect=ring(x,y,5,7);
  fs.writeFileSync(shoreline,buildings([
    feature(3,rect,words(0,0,1,1)),
    feature(3,rect,words(0,0,2,2)),
    feature(3,rect,words(0,3)),
    feature(3,words(9,d(x),d(y),26,d(5),d(7),0,d(-7),d(-5),d(7),15),words(0,0))
  ]));
  const solid=checkBuildings();
  assert.equal(solid.positions.length,30*3);
  assert.equal(solid.normals.length,30*3);
  assert.deepEqual([...new Set(solid.positions.filter((_,i)=>i%3===1))].sort(),[131,183]);
  assert.deepEqual(solid.normals.slice(0,6),[0,1,0,0,1,0]);
  assert.deepEqual(solid.normals.slice(18,21),[0,0,-1]);
  function polygon(rings) {
    let px=0,py=0;
    return b(...rings.map(r=>{
      const [a,c]=r[0],start=words(9,d(x+a-px),d(y+c-py));px=x+a;py=y+c;
      const lines=r.slice(1).map(([j,k])=>{
        const segment=words(d(x+j-px),d(y+k-py));px=x+j;py=y+k;return segment;
      });
      return b(start,words(8*(r.length-1)+2),...lines,words(15));
    }));
  }
  const outline=[[0,0],[12,0],[12,8],[7,8],[7,15],[0,15]];
  const courtyard=[[2,2],[2,5],[5,5],[5,2]];
  const multi=[[15,0],[18,0],[18,3],[15,3]];
  fs.writeFileSync(shoreline,buildings([feature(3,polygon([outline,courtyard,multi]),words(0,0,1,1))]));
  const result=checkBuildings(),coords=result.positions,normals=result.normals;
  const unit=Math.abs(solid.positions[6]-solid.positions[0])/5;
  let area=0,wall=0,areaHoleWall=0;
  for(let i=0;i<coords.length;i+=9){
    const u=[0,1,2].map(j=>coords[i+3+j]-coords[i+j]);
    const v=[0,1,2].map(j=>coords[i+6+j]-coords[i+j]);
    const n=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]];
    assert(n.reduce((t,value,j)=>t+value*normals[i+j],0)>0,'triangle winding must agree with normal');
    if(normals[i+1]===1) area+=n[1]/2;
    else {wall++; if(normals[i]===1&&normals[i+2]===0)areaHoleWall+=n[0]/2;}
  }
  assert.equal(wall,2*(6+4+4));
  assert(Math.abs(area/(unit*unit)-(12*8+7*7-9+9))<1e-3);
  assert(areaHoleWall>0);
  for(const rejected of [
    [[...outline].reverse()],
    [outline,[[11,3],[11,5],[13,5],[13,3]]],
    [outline,[[0,2],[0,5],[3,5],[3,2]]],
  ]){
    fs.writeFileSync(shoreline,buildings([feature(3,polygon(rejected),words(0,0))]));
    assert.deepEqual(checkBuildings(),{positions:[],normals:[]});
  }
  fs.writeFileSync(shoreline,buildings([b(num(1,1),feature(3,rect,words(0,0)))]));
  const equipment=checkBuildings();
  assert.equal(equipment.positions.length,(30+120)*3);
  const flat=[0,6,3,12].flatMap(i=>[solid.positions[i],solid.positions[i+2]]);
  const center=[0,1].map(parity=>flat.filter((_,i)=>i%2===parity).reduce((a,b)=>a+b)/4);
  const js=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/world/city/roof-detail.ts'],{encoding:'utf8'});
  const original=new Function(stripTypeScriptTypes(js.replace(/^import type .*$/m,''),{mode:'strip'}).replaceAll('export ','' )+';return addRoofPlant')();
  const positions=[],expectedNormals=[];
  original({quad(a,b,c,d,n){positions.push(...a,...b,...c,...a,...c,...d);for(let i=0;i<6;i++)expectedNormals.push(...n)}},
    flat,...center,183,(0x9e3779b1>>>0)/2**32);
  assert.equal(positions.length,120*3);
  for(let i=0;i<positions.length;i++){
    assert(Math.abs(equipment.positions[i+90]-positions[i])<0.0002);
    assert(Math.abs(equipment.normals[i+90]-expectedNormals[i])<0.000002);
  }
  const source=stripTypeScriptTypes(js.replace(/^import type .*$/m,''),{mode:'strip'}).replaceAll('export ','');
  const upstreamStyle=new Function(source+';return facadeStyle')();
  const styles=['beige','white','brown','red','silver','black','blue','green','gray','grey','orange','yellow',
    '#000000','#ffffff',' #AbCdEf ','  BLUE ','\ufeffgreen\ufeff','#fffff','#-f0000','__proto__','ultraviolet'];
  const listed=spawnSync('swift',['run','--package-path','native','--skip-build','TailfinMetal','--check-vector-facade-styles',...styles],{encoding:'utf8'});
  assert.equal(listed.status,0,listed.stderr);
  assert.deepEqual(JSON.parse(listed.stdout),styles.map(x=>upstreamStyle(x,0.273)));
  fs.writeFileSync(shoreline,buildings([b(num(1,1),feature(3,rect,words(0,0,3,4)))]));
  const packed=spawnSync('swift',['run','--package-path','native','--skip-build','TailfinMetal','--check-vector-building-materials',world,'10,10'],{encoding:'utf8'});
  assert.equal(packed.status,0,packed.stderr);
  const attributes=JSON.parse(packed.stdout);
  assert.equal(attributes.materials.length,150*4);
  for(let i=0;i<30;i++)assert.deepEqual(attributes.materials.slice(4*i,4*i+4),[upstreamStyle('blue',0.273),123,2,60]);
  assert.deepEqual(attributes.materials.slice(120,124),[-0x8e9394,123,3,60]);
  assert.deepEqual(attributes.materials.slice(240,244),[-0xceccc4,123,3,60]);
  assert(attributes.sites[2]>0 && attributes.sites[3]>0);
  for(let i=0;i<150;i++)assert.deepEqual(attributes.sites.slice(4*i,4*i+4),attributes.sites.slice(0,4));
  console.log('Vector surface CLI: water, road, bridge, dry holes, unsupported data, and exact building triangles/ground passed');
} finally {fs.rmSync(dir,{recursive:true,force:true})}
