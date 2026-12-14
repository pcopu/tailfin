import assert from 'node:assert/strict';
import {mkdtempSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../..',import.meta.url));
const dir=mkdtempSync(join(tmpdir(),'tailfin-livery-'));
const file=join(dir,'livery.glb');
const run=()=>spawnSync('swift',['run','--package-path','native','TailfinReplay','--airframe-vertices',file],{cwd:root,encoding:'utf8'});
function fixture({kind=5121,dimensions=4,caseName='affine',flag=true,external=false}) {
  const reflected=[-2,0,0,0,1,1,0,0,0,0,1,0,3,4,5,1];
  const width=kind===5121?1:kind===5123?2:4;
  const paint=[[1,0,0,1],[0,1,0,1],[0,0,1,1]];
  const color=Buffer.alloc(3*dimensions*width);
  for(let i=0;i<3;i++)for(let j=0;j<dimensions;j++){
    const v=paint[i][j],at=(i*dimensions+j)*width;
    if(width===1)color.writeUInt8(255*v,at);
    else if(width===2)color.writeUInt16LE(65535*v,at);
    else color.writeFloatLE(v,at);
  }
  const position=Buffer.alloc(36),normal=Buffer.alloc(36);
  [0,0,0,1,0,0,0,1,0].forEach((v,i)=>position.writeFloatLE(v,i*4));
  [1,1,0,1,1,0,1,1,0].forEach((v,i)=>normal.writeFloatLE(v,i*4));
  const used=Buffer.concat([position,normal,color]);
  const bin=Buffer.concat([used,Buffer.alloc((4-used.length%4)%4)]);
  const document={asset:{version:'2.0'},nodes:[caseName==='trs'?{mesh:0,translation:[3,4,5],scale:[-2,1,1]}:
    {mesh:0,matrix:caseName==='singular'?[...reflected.slice(0,8),0,0,0,0,...reflected.slice(12)]:reflected}],
    scenes:[{nodes:[0]}],materials:[{pbrMetallicRoughness:{baseColorFactor:[.5,.75,.25,1]}}],
    meshes:[{primitives:[{attributes:{POSITION:0,NORMAL:1,COLOR_0:2},material:0}]}],
    buffers:[{byteLength:used.length,...(external?{uri:'outside.bin'}:{})}],
    bufferViews:[{buffer:0,byteLength:36},{buffer:0,byteOffset:36,byteLength:36},{buffer:0,byteOffset:72,byteLength:color.length}],
    accessors:[{bufferView:0,componentType:5126,count:3,type:'VEC3'},{bufferView:1,componentType:5126,count:3,type:'VEC3'},
      {bufferView:2,componentType:kind,count:caseName==='bad-count'?2:3,type:'VEC'+dimensions,...(kind===5126?{}:{normalized:flag})}]};
  let json=JSON.stringify(document);while(json.length%4)json+=' ';
  const h=Buffer.alloc(20),b=Buffer.alloc(8);
  h.writeUInt32LE(0x46546c67,0);h.writeUInt32LE(2,4);h.writeUInt32LE(28+json.length+bin.length,8);
  h.writeUInt32LE(json.length,12);h.writeUInt32LE(0x4e4f534a,16);
  b.writeUInt32LE(bin.length,0);b.writeUInt32LE(0x004e4942,4);
  writeFileSync(file,Buffer.concat([h,Buffer.from(json),b,bin]));
}
try {
  for(const [kind,dimensions,caseName] of [[5121,4,'affine'],[5123,3,'affine'],[5126,4,'affine'],[5121,4,'trs']]){
    fixture({kind,dimensions,caseName});
    const r=run();assert.equal(r.status,0,r.stderr);
    const vertices=JSON.parse(r.stdout), n=caseName==='trs'?[-1/Math.sqrt(5),2/Math.sqrt(5),0]:[-1/Math.sqrt(10),3/Math.sqrt(10),0];
    assert.deepEqual(vertices.map(v=>v.slice(0,3)),caseName==='trs'?[[3,4,5],[3,5,5],[1,4,5]]:[[3,4,5],[4,5,5],[1,4,5]]);
    const colors=vertices.map(v=>v.slice(6));
    assert.deepEqual(colors,[[.5,0,0,1],[0,0,.25,1],[0,.75,0,1]]);
    for(const row of vertices) row.slice(3,6).forEach((x,i)=>assert(Math.abs(x-n[i])<1e-7));
  }
  for(const bad of [{caseName:'singular'},{caseName:'bad-count'},{flag:false},{external:true}]){
    fixture(bad);assert.notEqual(run().status,0);
  }
  console.log('4 authored GLB livery fixtures pass: u8/u16/float, affine normals and reflected winding; 4 invalid assets rejected.');
} finally {rmSync(dir,{recursive:true,force:true});}
