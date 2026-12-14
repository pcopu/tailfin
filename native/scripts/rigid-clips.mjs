import assert from 'node:assert/strict';
import {mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';
const repo=fileURLToPath(new URL('../..',import.meta.url)),dir=mkdtempSync(join(tmpdir(),'tailfin-rigid-'));
const file=join(dir,'rigid.glb');
function fixture(problem='') {
  const values=[
    [0,0,0,1,0,0,0,1,0],[0,0,1,0,0,1,0,0,1],
    problem==='duplicate-key' ? [0,0,1] : [0,.5,1],
    [0,0,0,5,0,0,10,0,0],
    [0,0,0,1,0,0,Math.SQRT1_2,Math.SQRT1_2,0,0,1,0],
    [0,0,0,0,2,0,0,4,0],
  ];
  const parts=values.map(row=>{const bytes=Buffer.alloc(row.length*4);row.forEach((x,i)=>bytes.writeFloatLE(x,i*4));return bytes;});
  const bin=Buffer.concat(parts);
  let offset=0;
  const document={asset:{version:'2.0'},scenes:[{nodes:[0]}],
    nodes:[{children:[1]},{mesh:0}],
    meshes:[{primitives:[{attributes:{POSITION:0,NORMAL:1}}]}],
    buffers:[{byteLength:bin.length}],
    bufferViews:parts.map(p=>{const v={buffer:0,byteLength:p.length,byteOffset:offset};offset+=p.length;return v;}),
    accessors:['VEC3','VEC3','SCALAR','VEC3','VEC4','VEC3'].map((type,bufferView)=>({type,bufferView,componentType:5126,count:3})),
    animations:[{name:'Control demo',channels:[
      {sampler:0,target:{node:0,path:'translation'}},
      {sampler:1,target:{node:1,path:'rotation'}},
      {sampler:2,target:{node:1,path:'translation'}},
    ],samplers:[
      {input:2,output:3,interpolation:problem==='cubic'?'CUBICSPLINE':'LINEAR'},
      {input:2,output:4,interpolation:'LINEAR'},
      {input:2,output:5,interpolation:'STEP'},
    ]}]};
  let json=JSON.stringify(document);while(json.length%4)json+=' ';
  const h=Buffer.alloc(20),b=Buffer.alloc(8);
  h.writeUInt32LE(0x46546c67,0);h.writeUInt32LE(2,4);h.writeUInt32LE(28+json.length+bin.length,8);
  h.writeUInt32LE(json.length,12);h.writeUInt32LE(0x4e4f534a,16);
  b.writeUInt32LE(bin.length,0);b.writeUInt32LE(0x004e4942,4);
  writeFileSync(file,Buffer.concat([h,Buffer.from(json),b,bin]));
}
function run(time,name='Control demo') {
  return spawnSync('swift',['run','--package-path','native','TailfinReplay','--airframe-animation',file,name,String(time)],{cwd:repo,encoding:'utf8'});
}
try {
  fixture();
  const list=spawnSync('swift',['run','--package-path','native','TailfinMetal','--list-airframe-clips',file],{cwd:repo,encoding:'utf8'});
  assert.equal(list.status,0,list.stderr);
  assert.deepEqual(JSON.parse(list.stdout),[{name:'Control demo',duration:1}]);
  for(const time of [0,.25,.5,.75,1,1.5]){
    const r=run(time);assert.equal(r.status,0,r.stderr);
    const pose=JSON.parse(r.stdout)[0],t=time%1,x=10*t,y=t>=.5?2:0;
    const c=Math.cos(t*Math.PI),s=Math.sin(t*Math.PI);
    const expected=[[x,y,0],[x+c,y+s,0],[x-s,y+c,0]];
    expected.flat().forEach((v,i)=>assert(Math.abs(v-pose.flat()[i])<1e-8,`${time}: ${v} versus ${pose.flat()[i]}`));
  }
  assert.notEqual(run(.5,'Not a clip').status,0);
  for(const reason of ['duplicate-key','cubic']){fixture(reason);assert.notEqual(run(.5).status,0,reason);}
  console.log('6 rigid GLB poses pass: parent translation, shortest-path quaternion interpolation, child STEP transform and loop wrap; 3 unsupported/malformed clip selections rejected.');
} finally {rmSync(dir,{recursive:true,force:true});}
