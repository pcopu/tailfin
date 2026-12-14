// Exact upstream r187 clipping executed from a caller-supplied pinned source file.
// Small local adapters supply only the identity mesh and projector operations used here.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,writeFileSync,readFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {createHash} from 'node:crypto';
import {bake} from './bake-local-livery.mjs';
import {apply,encodeGLB,parseGLB} from './apply-local-livery.mjs';
import {project} from './cirrus-projection.mjs';
const [source,chrome]=process.argv.slice(2);assert(source&&chrome,'Usage: cirrus-decal.mjs PINNED_R187_DECAL_GEOMETRY.js CHROME');
const bytes=readFileSync(source);
const blob=createHash('sha1').update(`blob ${bytes.length}\0`).update(bytes).digest('hex');
assert.equal(blob,'c5d139ff563b001c356ccc40bb5ef74215cec60a');
class Mesh {}
class Euler {constructor(x=0){this.x=x}}
class Matrix3 {getNormalMatrix(){return this}}
class Matrix4 {
  constructor(){this.angle=0;this.shift=new Vector3()}
  makeRotationFromEuler(e){this.angle=e.x;return this}
  setPosition(p){this.shift=p.clone();return this}
  copy(m){this.angle=m.angle;this.shift=m.shift.clone();return this}
  invert(){
    this.angle=-this.angle;
    const t=this.shift.clone().set(-this.shift.x,-this.shift.y,-this.shift.z);
    this.shift=new Vector3();
    this.shift=t.applyMatrix4(this);return this;
  }
}
class Vector3 {
  constructor(x=0,y=0,z=0){this.set(x,y,z)}
  set(x,y,z){Object.assign(this,{x,y,z});return this}
  clone(){return new Vector3(this.x,this.y,this.z)}
  fromBufferAttribute(a,i){return this.set(...a.array.slice(i*3,i*3+3))}
  dot(b){return this.x*b.x+this.y*b.y+this.z*b.z}
  applyNormalMatrix(){return this}
  applyMatrix4(m){const c=Math.cos(m.angle),s=Math.sin(m.angle);return this.set(this.x+m.shift.x,c*this.y-s*this.z+m.shift.y,s*this.y+c*this.z+m.shift.z)}
}
class BufferGeometry {constructor(){this.attributes={}}setAttribute(a,b){this.attributes[a]=b}}
class Float32BufferAttribute{constructor(v,n){this.array=Float32Array.from(v);this.count=v.length/n}}
const code=bytes.toString('utf8').replace(/^import[^;]+;/m,'').replace(/^export[^;]+;/m,'');
const exact=new Function('BufferGeometry','Euler','Float32BufferAttribute','Matrix3','Matrix4','Mesh','Vector3',code+'\nreturn DecalGeometry;')
 (BufferGeometry,Euler,Float32BufferAttribute,Matrix3,Matrix4,Mesh,Vector3);
let seed=0x22a350,compared=0;
const next=()=>{seed=(1664525*seed+1013904223)>>>0;return seed/2**32;};
const fixtures=[];
for(const side of [-1,1]){
  const triangles=[];
  for(let i=0;i<1600;i++){
    triangles.push([0,1,2].map(()=>({p:[side*3.26+(next()-.5)*4,(next()-.5)*1.3+.16,(next()-.5)*1.3].map(Math.fround),
      n:[0,next()>.87?0:1,0]})));
  }
  const a=triangles.flat(),mesh={matrixWorld:new Matrix4(),geometry:{index:null,attributes:{
    position:new Float32BufferAttribute(a.flatMap(v=>v.p),3),normal:new Float32BufferAttribute(a.flatMap(v=>v.n),3)}}};
  const g=new exact(mesh,new Vector3(side*3.26,.16,0),new Euler(-Math.PI/2),new Vector3(2.39,.37,.92)).attributes;
  const valid=[];
  for(let k=0;k<g.position.count;k+=3)if(g.normal.array[k*3+1]>.64)valid.push(k,k+1,k+2);
  fixtures.push(...triangles.slice(0,8));
  const actual=project(triangles,side);
  assert.equal(actual.length,valid.length);
  for(const [i,j] of valid.entries())for(const [key,name,size] of [['position','p',3],['normal','n',3],['uv','uv',2]])
    for(let axis=0;axis<size;axis++){
      assert(Math.abs(g[key].array[j*size+axis]-actual[i][name][axis])<=2e-7,`${side} ${key} ${i}`);
      compared++;
    }
}
const folder=mkdtempSync(join(tmpdir(),'tailfin-cirrus-owned-'));
try {
  const finish=join(folder,'finish.json'),base=join(folder,'base.png'),pack=join(folder,'pack');
  writeFileSync(finish,JSON.stringify({livery:'cobalt',github:{text:'test',visible:true},x:{text:'test_air',visible:true}}));
  writeFileSync(base,Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=','base64'));
  bake({chrome,profile:'sr22t',finish,base,output:pack});
  const input=join(folder,'airframe.glb'),output=join(folder,'painted.glb');
  const p=[-4,.16,.15,-3,.16,-.15,-2.5,.16,.1,4,.16,-.15,2.5,.16,-.1,3,.16,.15,
     0,-.9,2,.1,-.9,2,.1,-.9,2.1];
  const n=p.map((_,i)=>i%3===1?1:0),uv=Array.from({length:18},(_,i)=>i%2===0?.44:.24);
  const bin=Buffer.alloc((p.length+n.length+uv.length)*4);
  [...p,...n,...uv].forEach((v,i)=>bin.writeFloatLE(v,i*4));
  const doc={asset:{version:'2.0'},scenes:[{nodes:[0]}],nodes:[{name:'Fuselage_Body',children:[1]},{mesh:0,translation:[0,.02,0]}],
    materials:[{name:'Mat_FuselagePaint'}],meshes:[{primitives:[{material:0,attributes:{POSITION:0,NORMAL:1,TEXCOORD_0:2}}]}],
    buffers:[{byteLength:bin.length}],bufferViews:[{buffer:0,byteLength:p.length*4},{buffer:0,byteOffset:p.length*4,byteLength:n.length*4},
      {buffer:0,byteOffset:(p.length+n.length)*4,byteLength:uv.length*4}],accessors:[
      {bufferView:0,componentType:5126,count:9,type:'VEC3'},{bufferView:1,componentType:5126,count:9,type:'VEC3'},
      {bufferView:2,componentType:5126,count:9,type:'VEC2'}]};
  writeFileSync(input,encodeGLB(doc,bin));
  const report=apply({directory:pack,input,output,projectWing:true});
  assert.equal(report.projection.rewritten,3);
  assert(report.projection.vertices.every(x=>x>0));
  assert.deepEqual(report.bound,['Mat_FuselagePaint','GitHub_livery','X_livery']);
  const patched=parseGLB(readFileSync(output));
  const wing=patched.doc.nodes[1],uv2=patched.doc.meshes[wing.mesh].primitives[0].attributes.TEXCOORD_0;
  const view=patched.doc.bufferViews[patched.doc.accessors[uv2].bufferView];
  assert(Math.abs(patched.bin.readFloatLE(view.byteOffset+6*8)-(.163+(.44-.36)*.109))<1e-7);
  assert.deepEqual(patched.doc.materials.slice(1).map(m=>[m.alphaMode,m.pbrMetallicRoughness.baseColorFactor[3]]),[['BLEND',.94],['BLEND',.94]]);
  const native=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--airframe-materials',output],{maxBuffer:32_000_000}));
  assert.equal(native.textures.length,3);
  assert.equal(native.surfaces.length,3);
  assert.deepEqual(native.surfaces.map(m=>Boolean(m.decal)),[false,true,true]);
  assert.throws(()=>apply({directory:pack,input:output,output:join(folder,'reproject.glb'),projectWing:true}),/unmodified/);
}finally {rmSync(folder,{recursive:true,force:true});}
console.log(`Cirrus decals: ${compared} r187 projector words, GLB paint/UV surgery and 2 transparent native decal surfaces verified.`);
