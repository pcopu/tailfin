import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,rmSync,writeFileSync,readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const stock=execFileSync('git',['show',pin+':src/world/streaming/surface-map.ts'],{encoding:'utf8'});
const city=execFileSync('git',['show',pin+':src/world/city/city.ts'],{encoding:'utf8'});
assert.match(city,/budget >= 13 && surface.hasWater\(\)/);
const source=stock.slice(stock.indexOf('        water.delete(tile.layer);'),stock.indexOf('        loaded.set(tile.layer, tile.key);'));
const bytes=4*1024*1024,stride=4*107;
const expected=new Function('pixels','const STRIDE='+bytes+',water=new Set(),tile={layer:0};'+strip(source,{mode:'strip'})+'return water.has(0);');
const code=readFileSync('native/Sources/TailfinCore/SurfaceMaskRaster.swift','utf8');
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(code,/stride\(from:0,to:b.count,by:4\*107\).contains \{b\[\$0\]>127\}/);
assert.match(host,/capture.harborWetTiles==expected/);
assert.match(host,/let enabled=canReflect && expected>0/);
assert.match(host,/\(view.state.x>0.5\)==\(enabled && capture.count>0 && bridge.eye.y<9600\)/);
const last=Math.floor((bytes-1)/stride)*stride;
const cases=[
 [[],false],[[[4,255]],false],[[[stride+1,255]],false],
 [[[stride+2,255],[stride+3,255]],false],[[[stride,127]],false],
 [[[stride,128]],true],[[[0,255]],true],[[[last,128]],true],[[[last+4,255]],false]
];
const mask=Buffer.alloc(bytes);
const sourceOnly=process.argv[2]==='--source-only';
const dir=sourceOnly?null:mkdtempSync(join(tmpdir(),'tailfin-harbor-wet-'));
try{
 const file=dir===null?null:join(dir,'synthetic.rgba');
 for(const [set,want] of cases){
  mask.fill(0);for(const [i,v] of set)mask[i]=v;
  assert.equal(expected(mask),want);
  if(file){writeFileSync(file,mask);assert.equal(JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-harbor-wet-mask',file],{encoding:'utf8'})),want);}
 }
 if(file){
   writeFileSync(file,Buffer.alloc(3));
   assert.notEqual(spawnSync('native/.build/debug/TailfinMetal',['--check-harbor-wet-mask',file]).status,0);
 }
 console.log(`${cases.length} original harbor mask cases${sourceOnly?' (source only)':' matched linked native, malformed mask refused'}; red >127 at every 107th pixel; no GPU claim.`);
}finally{if(dir!==null)rmSync(dir,{recursive:true,force:true});}
