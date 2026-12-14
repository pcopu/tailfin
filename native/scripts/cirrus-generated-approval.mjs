import assert from 'node:assert/strict';
import {mkdtempSync,rmSync,writeFileSync,symlinkSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {spawnSync,execFileSync} from 'node:child_process';
import {encodeGLB} from './apply-local-livery.mjs';
const root=mkdtempSync(join(tmpdir(),'tailfin-cirrus-apply-'));
const png=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=','base64');
const model=join(root,'plane.glb'),finish=join(root,'finish.json');
const base=join(root,'cirrus-base.png'),mark=(text='',visible=false)=>({visible,text});
const ready={livery:'cobalt',airline:mark('TAILFIN',true),github:mark(),x:mark()};
const names=['Mat_FuselagePaint','GitHub_livery','X_livery','Glassless panel'];
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
function fixture({source=pin,omit,alpha='BLEND',tint=false,unbound=false}={}){
 const parts=names.filter(x=>x!==omit),bin=Buffer.alloc(96+png.length);
 [0,0,0,1,0,0,0,1,0,0,1,0,0,1,0,0,1,0,.1,.2,.3,.4,.5,.6].forEach((v,i)=>bin.writeFloatLE(v,i*4));png.copy(bin,96);
 const stamp={source,aircraft:'sr22t',bound:unbound?names.slice(0,2):names.slice(0,3),unbound:unbound?[names[2]]:[],finish:ready};
 const doc={asset:{version:'2.0'},extras:{tailfinLocalFinish:stamp},nodes:[{mesh:0}],scenes:[{nodes:[0]}],
  meshes:[{primitives:parts.map((_n,i)=>({material:i,attributes:{POSITION:0,NORMAL:1,TEXCOORD_0:2}}))}],
  materials:parts.map(name=>{
   const decal=name.endsWith('_livery');
   return {name,alphaMode:decal?alpha:'OPAQUE',...(names.slice(0,3).includes(name)&&{
      pbrMetallicRoughness:{baseColorFactor:[1,tint&&decal?.9:1,1,decal&&alpha==='BLEND'?.94:1],baseColorTexture:{index:decal?1:0}}})};
  }),
  samplers:[{minFilter:9987},{minFilter:9729}],textures:[{source:0,sampler:0},{source:0,sampler:1}],images:[{bufferView:3,mimeType:'image/png'}],
  buffers:[{byteLength:bin.length}],bufferViews:[{buffer:0,byteLength:36},{buffer:0,byteOffset:36,byteLength:36},{buffer:0,byteOffset:72,byteLength:24},{buffer:0,byteOffset:96,byteLength:png.length}],
  accessors:[{bufferView:0,componentType:5126,count:3,type:'VEC3'},{bufferView:1,componentType:5126,count:3,type:'VEC3'},{bufferView:2,componentType:5126,count:3,type:'VEC2'}]};
 writeFileSync(model,encodeGLB(doc,bin));
}
function run(draft={},selected=base){
 writeFileSync(finish,JSON.stringify({...ready,airline:mark('Mountain Air',true),...draft}));
 return spawnSync('native/.build/debug/TailfinMetal',['--check-cirrus-generated-paint',model,finish,selected,root],{encoding:'utf8'});
}
try{
 writeFileSync(base,png);fixture();
 const good=run();assert.equal(good.status,0,good.stderr);
 assert.deepEqual(JSON.parse(good.stdout),[{surface:0,name:'Mat_FuselagePaint',mipmapped:true,flipY:false,width:4096,height:4096},
   {surface:1,name:'GitHub_livery',mipmapped:false,flipY:true,width:1536,height:256},
   {surface:2,name:'X_livery',mipmapped:false,flipY:true,width:1536,height:256}]);
 for(const bad of [{omit:'X_livery'},{alpha:'MASK'},{alpha:'OPAQUE'},{tint:true},{unbound:true},{source:'unverified'}]){
   fixture(bad);assert.notEqual(run().status,0,JSON.stringify(bad));
 }
 fixture();
 assert.notEqual(run({livery:'meridian'}).status,0);
 const linked=join(root,'linked.png');symlinkSync(base,linked);
 assert.notEqual(run({},linked).status,0);
 const altered=Buffer.from(png);altered.writeUInt32BE(4097,16);writeFileSync(base,altered);
 assert.notEqual(run().status,0);writeFileSync(base,png);
 const sponsors={github:mark('pilot',true),x:mark('pilot',true)};
 assert.notEqual(run(sponsors).status,0);
 const pinned=p=>execFileSync('git',['show',pin+':src/aircraft/'+p+'.ts'],{encoding:'utf8'});
 writeFileSync(join(root,'github-mark.path'),pinned('github-mark').match(/'(M12.+Z)'/)[1]);
 writeFileSync(join(root,'x-mark.path'),pinned('markings').match(/'(M-\.46.+Z)'/)[1]);
 const withMarks=run(sponsors);assert.equal(withMarks.status,0,withMarks.stderr);assert.deepEqual(JSON.parse(withMarks.stdout),JSON.parse(good.stdout));
 console.log('Three original Cirrus map roles and UV flip policies, locally supplied sponsor inputs, ten refusal cases');
}finally{rmSync(root,{recursive:true,force:true})}
