import assert from 'node:assert/strict';
import {mkdtempSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';
const repo=fileURLToPath(new URL('../..',import.meta.url)),dir=mkdtempSync(join(tmpdir(),'tailfin-control-rig-')),file=join(dir,'rig.glb');
function fixture(nodes){
  const bytes=Buffer.alloc(72);
  const data=[0,0,0,1,0,0,0,1,0,0,0,1,0,0,1,0,0,1];
  data.forEach((x,i)=>bytes.writeFloatLE(x,i*4));
  const d={asset:{version:'2.0'},scenes:[{nodes:nodes.map((_,i)=>i)}],nodes:nodes.map(n=>({...n,mesh:0})),
    meshes:[{primitives:[{attributes:{POSITION:0,NORMAL:1}}]}],buffers:[{byteLength:72}],
    bufferViews:[{buffer:0,byteLength:36},{buffer:0,byteOffset:36,byteLength:36}],
    accessors:[{bufferView:0,componentType:5126,count:3,type:'VEC3'},{bufferView:1,componentType:5126,count:3,type:'VEC3'}]};
  let json=JSON.stringify(d);while(json.length%4)json+=' ';
  const h=Buffer.alloc(20),b=Buffer.alloc(8);
  h.writeUInt32LE(0x46546c67,0);h.writeUInt32LE(2,4);h.writeUInt32LE(28+json.length+bytes.length,8);
  h.writeUInt32LE(json.length,12);h.writeUInt32LE(0x4e4f534a,16);
  b.writeUInt32LE(bytes.length,0);b.writeUInt32LE(0x004e4942,4);
  writeFileSync(file,Buffer.concat([h,Buffer.from(json),b,bytes]));
}
const run=(app,op,...args)=>spawnSync('swift',['run','--package-path','native',app,op,...args],{cwd:repo,encoding:'utf8'});
function data(out){assert.equal(out.status,0,out.stderr);return JSON.parse(out.stdout);}
const identity=[1,0,0,0,1,0,0,0,1,0,0,0];
function near(a,b){assert(Math.abs(a-b)<1e-8,`${a} != ${b}`);}
try {
  fixture([{name:'JetFlapL1',extras:{hinge:[-1,0,0]},translation:[0,2,0]},{name:'Rotor_L'},{name:'Wheel_Nose'},
           {name:'Prop_Hub'},{name:'Flap_L',translation:[0,2,0]},{name:'InvalidAxis',extras:{hinge:[0,0,0]}}]);
  const wide=data(run('TailfinMetal','--inspect-airframe-rig',file,'heavy'));
  assert.equal(wide.wheelsAreStatic,true);
  assert.deepEqual(wide.bound,['JetFlapL1','Rotor_L']);
  assert(wide.absent.includes('JetYaw'));
  const light=data(run('TailfinMetal','--inspect-airframe-rig',file,'light'));
  assert.deepEqual(light.bound,['Flap_L','Prop_Hub']);
  const [jet,rotor,wheel,prop,flap]=data(run('TailfinReplay','--airframe-control-pose',file,'heavy'));
  near(jet[4],Math.cos(.48));near(jet[5],Math.sin(.48));near(jet[10],2-2*Math.cos(.48));near(jet[11],-2*Math.sin(.48));
  near(rotor[1],Math.sin(.7*Math.PI));for(const staticPart of [wheel,prop,flap])assert.deepEqual(staticPart,identity);
  const [idleJet,idleRotor,wheels,cirrusProp,cirrusFlap]=data(run('TailfinReplay','--airframe-control-pose',file,'light'));
  near(cirrusProp[1],Math.sin(.7*Math.PI));near(cirrusFlap[5],Math.sin(-.56));
  for(const staticPart of [idleJet,idleRotor,wheels])assert.deepEqual(staticPart,identity);
  fixture([{name:'Unused'}]);
  assert.deepEqual(data(run('TailfinMetal','--inspect-airframe-rig',file,'heavy')).bound,[]);
  assert.notEqual(run('TailfinReplay','--airframe-control-pose',file,'heavy').status,0);
  console.log('Synthetic embedded Cirrus/A350 binding selects the correct convention, retains source pivot and static wheels, and reports missing/unusable nodes.');
} finally {rmSync(dir,{recursive:true,force:true});}
