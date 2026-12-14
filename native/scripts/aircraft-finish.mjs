import assert from 'node:assert/strict';
import {readFileSync,mkdtempSync,writeFileSync,rmSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {execFileSync} from 'node:child_process';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const raw=f=>stripTypeScriptTypes(readFileSync(f,'utf8'),{mode:'strip'})
  .replace(/^import\b[^;]*;\s*$/gm,'').replaceAll('export ','');
const fleet=readFileSync('src/config/fleet.catalog.ts','utf8');
const options=Object.fromEntries(['sr22t','a350-1000'].map(id=>{
  const match=fleet.match(new RegExp(`['"]?${id}['"]?\\s*:\\s*\\{[\\s\\S]*?liveries:\\s*(\\[[^\\]]+\\])`));
  assert(match,id);return [id,{liveries:JSON.parse(match[1].replaceAll("'",'"'))}];
}));
const original=new Function(raw('src/config/liveries.catalog.ts')+'\nconst FLEET='+JSON.stringify(options)+';'
  +'\n'+raw('src/platform/records.ts')+'\n'+raw('src/aircraft/finish.ts')+'\nreturn {readFinish,tailLetters,LIVERIES,validMark,MARKS,TAILFIN_MARKS,CREATOR,factoryFinish};')();
const dir=mkdtempSync(join(tmpdir(),'tailfin-finish-'));
const input=join(dir,'finish.json'),mesh=join(dir,'fixture.glb');
const run=(profile,asset)=>JSON.parse(execFileSync('native/.build/debug/TailfinMetal',
  ['--inspect-aircraft-finish',profile,input,...(asset?[asset]:[])]));
function fixture(names) {
  const bin=Buffer.alloc(72);
  [0,0,0,1,0,0,0,1,0,0,1,0,0,1,0,0,1,0].forEach((v,i)=>bin.writeFloatLE(v,4*i));
  const model={asset:{version:'2.0'},nodes:[{mesh:0}],scenes:[{nodes:[0]}],
    meshes:[{primitives:names.map((_,i)=>({material:i,attributes:{POSITION:0,NORMAL:1}}))}],
    materials:names.map(name=>({name,pbrMetallicRoughness:{baseColorFactor:[.5,.25,.75,1]}})),
    buffers:[{byteLength:72}],bufferViews:[{buffer:0,byteLength:36},{buffer:0,byteOffset:36,byteLength:36}],
    accessors:[{bufferView:0,componentType:5126,count:3,type:'VEC3'},{bufferView:1,componentType:5126,count:3,type:'VEC3'}]};
  let json=JSON.stringify(model);
  while(json.length%4)json+=' ';
  const header=Buffer.alloc(20),chunk=Buffer.alloc(8);
  header.writeUInt32LE(0x46546c67,0);header.writeUInt32LE(2,4);header.writeUInt32LE(28+json.length+bin.length,8);
  header.writeUInt32LE(json.length,12);header.writeUInt32LE(0x4e4f534a,16);
  chunk.writeUInt32LE(bin.length,0);chunk.writeUInt32LE(0x004e4942,4);
  writeFileSync(mesh,Buffer.concat([header,Buffer.from(json),chunk,bin]));
}
try {
  let checks=0;
  const strings=['','  Mountain  Air\tNorth  ','\ufeffAIR\u00a0DE\u2028LUX','@my-user','@@my-user','-github',
    'x___','e\u0301li ✈','𐐨 Air','ß air','湖 海','xx-yy','a'.repeat(40),'🛩','A\u200d','\u0085AA', '7'];
  for (const [profile,id] of [['light','sr22t'],['heavy','a350-1000']]) {
    for(const livery of ['cobalt','midnight','glacier','meridian','invalid'])
      for (const [i,text] of strings.entries()) {
        const value={livery,airline:{text,visible:true},github:{text,visible:i%2===0},x:{text,visible:true}};
        writeFileSync(input,JSON.stringify(value));
        const expected=original.readFinish(id,value);
        assert.deepEqual(run(profile).finish,{...expected,tailLetters:original.tailLetters(expected.airline.text)});
        checks++;
      }
    for(const value of [{},{airline:{text:'not a bool',visible:'true'}},{github:2,x:{}},[]]) {
      writeFileSync(input,JSON.stringify(value));
      const expected=original.readFinish(id,value);
      assert.deepEqual(run(profile).finish,{...expected,tailLetters:original.tailLetters(expected.airline.text)});
      checks++;
    }
  }
  const editor=readFileSync('src/ui/hangar/LiveryStudio.tsx','utf8');
  for(const fragment of ['setDraft({ ...draft, ...TAILFIN_MARKS })','setDraft({ ...draft, ...CREATOR })',
    'setDraft(factoryFinish(id))','MARKS.some(invalid)','airline: { ...prev.airline, visible: false }'])
    assert(editor.includes(fragment),fragment);
  let edits=0;
  for(const [profile,id] of [['light','sr22t'],['heavy','a350-1000']])
    for(const [i,text] of strings.entries())
      for(const action of ['keep','hide','tailfin','creator','factory']) {
        const draft={livery:['glacier','meridian'][i%2],airline:{visible:i%3!==0,text},
          github:{visible:i%3!==1,text},x:{visible:i%3!==2,text}};
        const expected=structuredClone(draft);
        if(action==='hide') for(const field of original.MARKS) expected[field].visible=false;
        if(action==='tailfin') Object.assign(expected,original.TAILFIN_MARKS);
        if(action==='creator') Object.assign(expected,original.CREATOR);
        if(action==='factory') Object.assign(expected,original.factoryFinish(id));
        writeFileSync(input,JSON.stringify(draft));
        const invalid=original.MARKS.filter(field=>expected[field].visible&&!original.validMark(field,expected[field].text));
        const normalized=original.readFinish(id,expected);
        const actual=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--inspect-livery-draft',profile,input,action]));
        assert.deepEqual(actual,invalid.length?invalid:{...normalized,tailLetters:original.tailLetters(normalized.airline.text)});
        edits++;
      }
  console.log(`Livery draft: ${edits} pinned editor actions and normalized results exact.`);
  fixture(['Nacelle','Gold','Skin','gold']);
  function linear(v) {return v<=.04045?v/12.92:Math.pow((v+.055)/1.055,2.4);}
  function color(hex) {return [1,3,5].map(i=>linear(parseInt(hex.slice(i,i+2),16)/255)).concat([1]);}
  for(const livery of ['midnight','glacier','meridian']){
    writeFileSync(input,JSON.stringify({livery}));
    const heavy=run('heavy',mesh),light=run('light',mesh),catalog=original.LIVERIES[livery];
    assert.equal(heavy.accents,2);assert.equal(light.accents,0);
    const reference=[color(catalog.base),color(catalog.foil),[.5,.25,.75,1],[.5,.25,.75,1]];
    heavy.colors.forEach((c,j)=>c.forEach((v,i)=>assert(Math.abs(v-reference[j][i])<1e-7)));
    assert.deepEqual(light.colors,Array.from({length:4},()=>[.5,.25,.75,1]));
  }
  console.log(`Aircraft finish: ${checks} upstream state cases exact, all three A350 accents sets bound with unchanged unrelated materials.`);
} finally {rmSync(dir,{recursive:true,force:true});}
