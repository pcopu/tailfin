// Runs actual pinned Canvas recipes, not authored screenshot/asset substitutes.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,symlinkSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {bounds,bake,sha} from './bake-local-livery.mjs';
import {apply,encodeGLB,parseGLB} from './apply-local-livery.mjs';
const chrome=process.argv[2];assert(chrome,'Usage: livery-paint.mjs CHROME');
const dir=mkdtempSync(join(tmpdir(),'tailfin-livery-parity-'));
const input=join(dir,'finish.json'),png=join(dir,'base.png'),plane=join(dir,'plane.glb');
const pixel=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=','base64');
writeFileSync(png,pixel);
function glb(names) {
  const bytes=Buffer.alloc(96);
  [0,0,0,1,0,0,0,1,0,0,1,0,0,1,0,0,1,0,.1,.2,.3,.4,.5,.6].forEach((v,i)=>bytes.writeFloatLE(v,i*4));
  const doc={asset:{version:'2.0'},scenes:[{nodes:[0]}],nodes:[{mesh:0}],
    materials:names.map(name=>({name,...(name.endsWith('_livery')?{alphaMode:'MASK'}:{})})),
    meshes:[{primitives:names.map((_,i)=>({material:i,attributes:{POSITION:0,NORMAL:1,TEXCOORD_0:2}}))}],
    buffers:[{byteLength:96}],bufferViews:[{buffer:0,byteLength:36},{buffer:0,byteLength:36,byteOffset:36},{buffer:0,byteLength:24,byteOffset:72}],
    accessors:[{bufferView:0,componentType:5126,count:3,type:'VEC3'},{bufferView:1,componentType:5126,count:3,type:'VEC3'},
      {bufferView:2,componentType:5126,count:3,type:'VEC2'}]};
  writeFileSync(plane,encodeGLB(doc,bytes));
}
try {
  for(const profile of Object.keys(bounds)){
    let names=Object.keys(bounds[profile]);
    const mark='MOUNTAIN <AIR> & NORTH';
    const hidden={livery:'glacier',airline:{visible:false,text:mark},github:{visible:false,text:'hidden'},x:{visible:false,text:'hidden'}};
    const visible={...hidden,airline:{visible:true,text:mark},github:{visible:true,text:'@mountain-air'},x:{visible:true,text:'@mountain_air'}};
    const base=profile==='sr22t'?png:'-';
    writeFileSync(input,JSON.stringify(hidden));
    const h=bake({chrome,profile,finish:input,base,output:join(dir,profile+'-hidden')});
    writeFileSync(input,JSON.stringify(visible));
    const dirVisible=join(dir,profile+'-visible');
    const v=bake({chrome,profile,finish:input,base,output:dirVisible});
    const repeat=bake({chrome,profile,finish:input,base,output:join(dir,profile+'-repeat')});
    assert.deepEqual(v,repeat);
    assert.equal(v.finish.airline.text,mark);assert.equal(v.finish.github.text,'mountain-air');
    for(const name of names){
      assert.deepEqual([v.maps[name].width,v.maps[name].height],bounds[profile][name]);
      if(name==='Wing')assert.equal(v.maps[name].sha256,h.maps[name].sha256);
      else assert.notEqual(v.maps[name].sha256,h.maps[name].sha256);
    }
    const mixed=[...names,'Unpainted'];
    glb(mixed);
    const output=join(dir,profile+'.glb');
    const report=apply({directory:dirVisible,input:plane,output});
    assert.deepEqual(report.bound,names);assert.deepEqual(report.unbound,[]);
    const checked=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--airframe-materials',output],{maxBuffer:32_000_000}));
    assert.deepEqual(checked.textures.map(p=>sha(Buffer.from(p.bytes,'base64'))),names.map(n=>v.maps[n].sha256));
    assert.equal(checked.surfaces.at(-1).paint,undefined);
    const original=parseGLB(readFileSync(plane)),patched=parseGLB(readFileSync(output));
    assert.deepEqual(patched.bin.subarray(0,original.bin.length),original.bin);
    assert.deepEqual(patched.doc.meshes,original.doc.meshes);
    assert.throws(()=>apply({directory:dirVisible,input:plane,output}));
    assert.deepEqual(parseGLB(readFileSync(output)),patched);
    const source=join(dirVisible,names[0]+'.png'),copy=readFileSync(source);
    writeFileSync(source,Buffer.concat([copy,Buffer.from([1])]));
    assert.throws(()=>apply({directory:dirVisible,input:plane,output:output+'-rejected'}),/integrity/);
    rmSync(source);symlinkSync(join(dir,profile+'-repeat',names[0]+'.png'),source);
    assert.throws(()=>apply({directory:dirVisible,input:plane,output:output+'-rejected'}),/no symlinks/);
    if(profile==='sr22t'){
      rmSync(source);writeFileSync(source,copy);
      glb(['Mat_FuselagePaint','Unpainted']);
      const noGeometry=apply({directory:dirVisible,input:plane,output:output+'-fuselage-only'});
      assert.deepEqual(noGeometry.unbound,['GitHub_livery','X_livery']);
    }
  }
  console.log('Both original Canvas recipes: 6 deterministic maps, real custom/hidden decals, exact native GLB texture bytes, unbound geometry and file safety checked.');
}finally{rmSync(dir,{recursive:true,force:true});}
