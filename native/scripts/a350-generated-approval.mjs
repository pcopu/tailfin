import assert from 'node:assert/strict';
import {mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {spawnSync,execFileSync} from 'node:child_process';
import {encodeGLB} from './apply-local-livery.mjs';
const root=mkdtempSync(join(tmpdir(),'tailfin-a350-apply-'));
const png=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=','base64');
const model=join(root,'plane.glb'),finish=join(root,'finish.json');
const mark=(text='',visible=false)=>({visible,text});
const ready={livery:'midnight',airline:mark('TAILFIN',true),github:mark(),x:mark()};
const surfaces=['Skin','Wing','Fin','Gold','Panel'];
function fixture({source='522c6550e0181cd64bef41434d4a724f6037a105',omit=null,tint=false,noStamp=false,missingUV=false}={}){
 const names=surfaces.filter(x=>x!==omit),bin=Buffer.alloc(96+png.length);
 [0,0,0,1,0,0,0,1,0,0,1,0,0,1,0,0,1,0,.1,.2,.3,.4,.5,.6].forEach((v,i)=>bin.writeFloatLE(v,i*4));png.copy(bin,96);
 const stamp={source,aircraft:'a350-1000',bound:surfaces.slice(0,3),unbound:[],finish:ready};
 const doc={asset:{version:'2.0'},...(!noStamp&&{extras:{tailfinLocalFinish:stamp}}),nodes:[{mesh:0}],scenes:[{nodes:[0]}],
    meshes:[{primitives:names.map((name,i)=>({material:i,attributes:{POSITION:0,NORMAL:1,...(!(missingUV&&name==='Fin')&&{TEXCOORD_0:2})}}))}],
    materials:names.map(name=>({name,...(surfaces.slice(0,3).includes(name)&&{pbrMetallicRoughness:{baseColorFactor:tint&&name==='Wing'?[1,.8,1,1]:[1,1,1,1],baseColorTexture:{index:name==='Wing'?1:0}}})})),
    samplers:[{minFilter:9987},{minFilter:9729}],textures:[{source:0,sampler:0},{source:0,sampler:1}],images:[{bufferView:3,mimeType:'image/png'}],
    buffers:[{byteLength:bin.length}],bufferViews:[{buffer:0,byteLength:36},{buffer:0,byteOffset:36,byteLength:36},{buffer:0,byteOffset:72,byteLength:24},{buffer:0,byteOffset:96,byteLength:png.length}],
    accessors:[{bufferView:0,componentType:5126,count:3,type:'VEC3'},{bufferView:1,componentType:5126,count:3,type:'VEC3'},{bufferView:2,componentType:5126,count:3,type:'VEC2'}]};
 writeFileSync(model,encodeGLB(doc,bin));
}
function run(draft={},profile='a350',art=false){
 writeFileSync(finish,JSON.stringify({...ready,airline:mark('Mountain Air',true),...draft}));
 return spawnSync('native/.build/debug/TailfinMetal',['--check-a350-generated-paint',model,finish,profile,...(art?[root]:[])],{encoding:'utf8'});
}
try{
 fixture();
 const good=run();assert.equal(good.status,0,good.stderr);
 assert.deepEqual(JSON.parse(good.stdout),[{surface:0,name:'Skin',mipmapped:true},{surface:1,name:'Wing',mipmapped:false},{surface:2,name:'Fin',mipmapped:true}]);
 for(const draft of [{livery:'glacier'},{github:mark('someone',true)},{x:mark('someone',true)}])assert.notEqual(run(draft).status,0);
 assert.notEqual(run({},'sr22t').status,0);
 const pinned=p=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/aircraft/'+p+'.ts'],{encoding:'utf8'});
 const local={github:pinned('github-mark').match(/'(M12.+Z)'/)[1],x:pinned('markings').match(/'(M-\.46.+Z)'/)[1]};
 const labels={github:mark('pilot',true),x:mark('pilot',true)};
 assert.notEqual(run(labels,'a350',true).status,0);
 for(const [service,path] of Object.entries(local))writeFileSync(join(root,service+'-mark.path'),path+'\n');
 const allowed=run(labels,'a350',true);assert.equal(allowed.status,0,allowed.stderr);
 assert.deepEqual(JSON.parse(allowed.stdout),JSON.parse(good.stdout));
 writeFileSync(join(root,'x-mark.path'),'M0 0L1 1Z');
 assert.notEqual(run(labels,'a350',true).status,0);
 for(const bad of [{source:'unverified'},{omit:'Fin'},{tint:true},{noStamp:true},{missingUV:true}]){
  fixture(bad);assert.notEqual(run().status,0,JSON.stringify(bad));
 }
 console.log('Three exact named native map slots admitted; exact local sponsor outlines admitted, missing or altered inputs and nine incompatible cases refused. Existing unpainted surfaces excluded.');
}finally{rmSync(root,{recursive:true,force:true})}
