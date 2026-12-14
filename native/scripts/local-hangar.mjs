import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,mkdirSync,readFileSync,rmSync,symlinkSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes} from 'node:module';
import {bake,sha} from './bake-local-livery.mjs';
import {encodeGLB} from './apply-local-livery.mjs';
import {prepare} from './prepare-hangar-variant.mjs';
const chrome=process.argv[2];assert(chrome,'Usage: local-hangar.mjs CHROME');
const bin='native/.build/debug/TailfinMetal';
const source=p=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:'+p],{encoding:'utf8'});
const bare=s=>stripTypeScriptTypes(s,{mode:'strip'}).replace(/^import\b[^;]*;\s*$/gm,'').replace(/^export /gm,'');
const ids=['sr22t','a350-1000'],fleet=source('src/config/fleet.catalog.ts');
const originalFleet=Object.fromEntries(ids.map(id=>{
  const i=fleet.match(new RegExp(`['"]?${id}['"]?\\s*:\\s*\\{([\\s\\S]*?)liveries:\\s*(\\[[^\\]]+\\])`));
  const data={liveries:JSON.parse(i[2].replaceAll("'",'"'))};
  for(const n of ['manufacturer','model','tag'])data[n]=i[1].match(new RegExp(n+": '([^']+)'"))[1];
  data.span=Number(i[1].match(/span: ([\d.]+)/)[1]);
  return [id,data];
}));
const oracle=new Function('FLEET',bare(source('src/config/liveries.catalog.ts'))+bare(source('src/platform/records.ts'))+
  bare(source('src/aircraft/finish.ts'))+bare(source('src/platform/storage/catalog.ts'))+
  ';return {factoryFinish,readFinish,storageCatalog};')(originalFleet);
const cfg=source('src/config/flight-profiles.ts');
const cruise=[...cfg.matchAll(/\n  cruiseKt: (\d+)/g)].map(x=>Number(x[1]));
const root=mkdtempSync(join(tmpdir(),'tailfin-hangar-stage-')),state=join(root,'finishes.json'),base=join(root,'base.png');
const portable=(...args)=>JSON.parse(execFileSync(bin,args));
function stock(names,path){
  const p=[0,0,0,1,0,0,0,1,0],n=[0,1,0,0,1,0,0,1,0],uv=[.1,.2,.3,.4,.5,.6];
  const b=Buffer.alloc(96);[...p,...n,...uv].forEach((v,i)=>b.writeFloatLE(v,i*4));
  const nodes=[{mesh:0}];
  const doc={asset:{version:'2.0'},nodes,scenes:[{nodes:[0]}],meshes:[{primitives:names.map((_,i)=>({
      material:i,attributes:{POSITION:0,NORMAL:1,TEXCOORD_0:2}}))}],materials:names.map(name=>({name})),
    buffers:[{byteLength:96}],bufferViews:[{buffer:0,byteLength:36},{buffer:0,byteOffset:36,byteLength:36},
      {buffer:0,byteOffset:72,byteLength:24}],accessors:[{bufferView:0,componentType:5126,count:3,type:'VEC3'},
      {bufferView:1,componentType:5126,count:3,type:'VEC3'},{bufferView:2,componentType:5126,count:3,type:'VEC2'}]};
  writeFileSync(path,encodeGLB(doc,b));
}
const withoutLetters=({tailLetters,...finish})=>finish;
try {
  writeFileSync(base,Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=','base64'));
  const defs=[['light','sr22t',['Mat_FuselagePaint','Panel'],'meridian'],['heavy','a350-1000',['Skin','Wing','Fin','Panel'],'glacier']];
  const variants=[];
  for(const [swift,id,surfaces,livery] of defs){
    const path=join(root,id);mkdirSync(path);
    const original=join(path,'stock.glb');stock(surfaces,original);
    const finish={livery,airline:{visible:true,text:'  Mountain   Air  '},github:{visible:true,text:'@mountain-air'},x:{visible:false,text:'look'}};
    const setup=join(root,id+'.json'),out=join(root,id+'-paint');
    writeFileSync(setup,JSON.stringify(finish));
    const expected=oracle.readFinish(id,finish);
    const pack=bake({chrome,profile:id,finish:setup,base:swift==='light'?base:'-',output:out});
    assert.deepEqual(pack.finish,expected);
    const prepared=prepare({pack:out,airframe:original,hangar:root});
    const exact=join(path,prepared.digest+'.glb');
    assert.equal(sha(readFileSync(exact)),prepared.digest);
    variants.push({id,swift,original,prepared,expected,exact,metadata:join(path,prepared.digest+'.json')});
  }
  const inventory=portable('--hangar-inventory',root,state);
  assert.deepEqual(inventory.map(x=>x.id),ids);
  for(const [i,aircraft] of inventory.entries()){
    const expected=originalFleet[aircraft.id];
    assert.deepEqual([aircraft.name,aircraft.tag,aircraft.wingspan,aircraft.cruise],
      [expected.manufacturer+' '+expected.model,expected.tag,expected.span,cruise[i]]);
    assert.equal(aircraft.selected,'stock');
    assert.deepEqual(withoutLetters(aircraft.choices[0].finish),oracle.factoryFinish(aircraft.id));
  }
  for(const item of variants){
    const choice=portable('--hangar-board',root,item.swift,item.prepared.digest,state);
    assert.deepEqual(withoutLetters(choice.finish),item.expected);
  }
  const savedBefore=readFileSync(state,'utf8');
  for(const item of variants){
    const take=portable('--check-live-finish',root,item.swift,'stock',item.prepared.digest);
    assert.deepEqual(withoutLetters(take.finish),item.expected);
    assert.equal(portable('--check-live-finish',root,item.swift,item.prepared.digest,'stock').id,'stock');
    const rest=readFileSync(item.original);
    const jsonSize=rest.readUInt32LE(12);
    const doc=JSON.parse(rest.subarray(20,20+jsonSize));
    const binBytes=Buffer.from(rest.subarray(28+jsonSize));
    const nudge=Buffer.from(binBytes);
    nudge.writeFloatLE(0.125,0);
    writeFileSync(item.original,encodeGLB(doc,nudge));
    assert.notEqual(spawnSync(bin,['--check-live-finish',root,item.swift,'stock',item.prepared.digest]).status,0);
    doc.materials.at(-1).emissiveFactor=[0.2,0.1,0.1];
    writeFileSync(item.original,encodeGLB(doc,binBytes));
    assert.notEqual(spawnSync(bin,['--check-live-finish',root,item.swift,'stock',item.prepared.digest]).status,0);
    writeFileSync(item.original,rest);
  }
  assert.equal(readFileSync(state,'utf8'),savedBefore);
  const stored=JSON.parse(readFileSync(state));
  for(const item of variants){
    const key=oracle.storageCatalog.settings.finish(item.id)[0];
    assert.deepEqual(withoutLetters(stored[key]),item.expected);
  }
  assert.deepEqual(portable('--hangar-inventory',root,state).map(x=>x.selected),variants.map(x=>x.prepared.digest));
  const bad=variants[0],remembered=readFileSync(state,'utf8'),asset=readFileSync(bad.exact);
  const tampered=Buffer.from(asset);tampered[tampered.length-1]^=1;writeFileSync(bad.exact,tampered);
  assert.notEqual(spawnSync(bin,['--hangar-board',root,bad.swift,bad.prepared.digest,state]).status,0);
  assert.equal(readFileSync(state,'utf8'),remembered);
  writeFileSync(bad.exact,asset);
  const metadata=readFileSync(bad.metadata,'utf8'),record=JSON.parse(metadata);
  record.finish.airline.text='Wrong metadata';writeFileSync(bad.metadata,JSON.stringify(record));
  assert.notEqual(spawnSync(bin,['--hangar-board',root,bad.swift,bad.prepared.digest,state]).status,0);
  assert.equal(readFileSync(state,'utf8'),remembered);
  writeFileSync(bad.metadata,metadata);rmSync(bad.exact);symlinkSync(bad.original,bad.exact);
  assert.notEqual(spawnSync(bin,['--hangar-board',root,bad.swift,bad.prepared.digest,state]).status,0);
  assert.equal(portable('--hangar-inventory',root,state)[0].selected,undefined);
  const foreign=join(root,'foreign.json');writeFileSync(foreign,'{"unrelated":42}');
  assert.notEqual(spawnSync(bin,['--hangar-board',root,'light','stock',foreign]).status,0);
  assert.equal(readFileSync(foreign,'utf8'),'{"unrelated":42}');
  console.log('Hangar: both pinned aircraft profiles and normalized finishes, compiled livery package + digest, independent saved slots, live stock↔baked compatibility and changed geometry/non-paint/corrupt/missing/symlink refusals verified.');
}finally{rmSync(root,{recursive:true,force:true});}
