import assert from 'node:assert/strict';
import {mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';
const repo=fileURLToPath(new URL('../..',import.meta.url));
const root=mkdtempSync(join(tmpdir(),'tailfin-materials-'));
const path=join(root,'mesh.glb');
const png=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=','base64');
function put({bad='',normalized=false}={}) {
  const positions=Buffer.alloc(36),normals=Buffer.alloc(36),uv=Buffer.alloc(normalized?12:24);
  [0,0,0,1,0,0,0,1,0].forEach((x,i)=>positions.writeFloatLE(x,i*4));
  [0,0,1,0,0,1,0,0,1].forEach((x,i)=>normals.writeFloatLE(x,i*4));
  [0,0,1,0,0,1].forEach((x,i)=>normalized?uv.writeUInt16LE(x*65535,i*2):uv.writeFloatLE(x,i*4));
  const parts=[positions,normals,uv,png],data=Buffer.concat(parts),bin=Buffer.concat([data,Buffer.alloc((4-data.length%4)%4)]);
  let offset=0;
  const views=parts.map(part=>{const v={buffer:0,byteOffset:offset,byteLength:part.length};offset+=part.length;return v;});
  const gltf={asset:{version:'2.0'},buffers:[{byteLength:data.length}],bufferViews:views,
    accessors:[
      {bufferView:0,componentType:5126,count:3,type:'VEC3'},
      {bufferView:1,componentType:5126,count:3,type:'VEC3'},
      {bufferView:2,componentType:normalized?5123:5126,count:3,type:'VEC2',...(normalized?{normalized:true}:{})}],
    nodes:[{mesh:0,scale:[-1,1,1],children:[1]},{name:'Pilot_Eye_Anchor',translation:[2,3,4]}],scenes:[{nodes:[0]}],meshes:[{primitives:[
      {attributes:{POSITION:0,NORMAL:1,...(bad==='no-uv'?{}:{TEXCOORD_0:2})},material:0},
      {attributes:{POSITION:0,NORMAL:1,TEXCOORD_0:2},material:1},
    ]}],
    images:[bad==='external'?{uri:'local-or-remote.png'}:{bufferView:3,mimeType:bad==='mime'?'image/jpeg':'image/png'}],
    textures:[{source:0,sampler:0}],samplers:[{magFilter:9728,minFilter:9986,wrapS:33648,wrapT:33071}],
    materials:[
      {pbrMetallicRoughness:{baseColorTexture:{index:0,texCoord:bad==='uv-set'?1:0}},alphaMode:bad==='blend'?'BLEND':'MASK',alphaCutoff:.4},
      {pbrMetallicRoughness:{baseColorTexture:{index:0}}},
    ],
  };
  let json=JSON.stringify(gltf);while(json.length%4)json+=' ';
  const h=Buffer.alloc(20),b=Buffer.alloc(8);
  h.writeUInt32LE(0x46546c67,0);h.writeUInt32LE(2,4);h.writeUInt32LE(28+json.length+bin.length,8);
  h.writeUInt32LE(json.length,12);h.writeUInt32LE(0x4e4f534a,16);
  b.writeUInt32LE(bin.length,0);b.writeUInt32LE(0x004e4942,4);
  writeFileSync(path,Buffer.concat([h,Buffer.from(json),b,bin]));
}
const run=()=>spawnSync('swift',['run','--package-path','native','TailfinReplay','--airframe-materials',path],{cwd:repo,encoding:'utf8'});
try {
  for(const normalized of [false,true]){
    put({normalized});
    const r=run();assert.equal(r.status,0,r.stderr);
    const m=JSON.parse(r.stdout);
    assert.deepEqual(m.textures,[{bytes:png.toString('base64'),mime:'image/png',sampling:[9728,9986,33648,33071]}]);
    assert.deepEqual(m.surfaces,[{start:0,count:3,paint:0,cutoff:.4},{start:3,count:3,paint:0}]);
    assert.deepEqual(m.uv,[[0,0],[0,1],[1,0],[0,0],[0,1],[1,0]]);
    assert.deepEqual(m.pilotEye,[-2,3,4]);
  }
  for(const bad of ['no-uv','external','mime','uv-set','blend']){
    put({bad});assert.notEqual(run().status,0,bad);
  }
  console.log('Embedded GLB paint verified: exact PNG bytes, texture deduplication, sampler, MASK and mirrored Float/u16 UVs; 5 invalid inputs rejected.');
} finally {rmSync(root,{recursive:true,force:true});}
