import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {randomUUID} from 'node:crypto';
import {mkdirSync,mkdtempSync,readFileSync,rmSync,symlinkSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {deflateSync} from 'node:zlib';

const core=stripTypeScriptTypes(readFileSync('src/capture/photo-layout.ts','utf8'),{mode:'strip'})
  .replace(/^import .*$/gm,'').replace(/^export /gm,'');
const mock=[];
const original=new Function('document','createImageBitmap','readOriginal',core+'\nreturn {cropFrame,exportCollage};')({
  createElement:()=>({getContext:()=>({drawImage:(_source,...args)=>mock.push(args)}),
    toBlob:(cb,type,quality)=>{assert.equal(type,'image/jpeg');assert.equal(quality,.95);cb({type});}}),
},async item=>({...item,close(){}}),async item=>item);
const sizes=[[173,99],[43,135],[132,44],[70,70]];
const photos=sizes.map(([width,height])=>({id:randomUUID().toUpperCase(),width,height}));
const dir=mkdtempSync(join(tmpdir(),'tailfin-collage-')),album=join(dir,'album');
const bin='native/.build/debug/TailfinMetal';
function png(w,h,v) {
  const chunks=[];
  function chunk(name,bytes) {
    const tag=Buffer.from(name);let crc=0xffffffff;
    for(const x of Buffer.concat([tag,bytes])){
      crc^=x;
      for(let i=0;i<8;i++)crc=(crc>>>1)^((crc&1)?0xedb88320:0);
    }
    const start=Buffer.alloc(4),tail=Buffer.alloc(4);
    start.writeUInt32BE(bytes.length);tail.writeUInt32BE((~crc)>>>0);
    chunks.push(start,tag,bytes,tail);
  }
  const header=Buffer.alloc(13);header.writeUInt32BE(w);header.writeUInt32BE(h,4);header[8]=8;header[9]=2;
  const rows=Buffer.alloc((1+w*3)*h);
  for(let y=0;y<h;y++)for(let x=0;x<w;x++){
    const offset=y*(1+w*3)+1+x*3;rows.set([v,x&255,y&255],offset);
  }
  chunk('IHDR',header);chunk('IDAT',deflateSync(rows));chunk('IEND',Buffer.alloc(0));
  return Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),...chunks]);
}
try {
  mkdirSync(album);
  photos.forEach((photo,i)=>{
    const path=join(album,photo.id);mkdirSync(path);
    writeFileSync(join(path,'photo.json'),JSON.stringify({...photo,version:1,captured:Date.now()+i,
      frame:{altM:7000,headingDeg:45,aircraft:'heavy',weather:'sky-clear',daylight:'midday',shotId:7}}));
    writeFileSync(join(path,'original.png'),png(photo.width,photo.height,25*i));
  });
  const ids=photos.map(p=>p.id);
  for(const scale of [4,8])for(const ordered of [ids,[...ids].reverse(),[ids[2],ids[0],ids[3],ids[1]]]){
    mock.length=0;
    await original.exportCollage(ordered.map(id=>({id:photos.find(p=>p.id===id)})),scale);
    const actual=JSON.parse(execFileSync(bin,['--album-collage-layout',album,String(scale),...ordered]));
    assert.deepEqual([actual.width,actual.height],[scale*960,scale*540]);
    assert.deepEqual(actual.tiles.map(t=>t.id),ordered);
    const values=({x,y,width,height})=>[x,y,width,height];
    assert.deepEqual(actual.tiles.map(t=>[...values(t.crop),...values(t.output)]),mock);
  }
  const output=join(dir,'export.png'),selected=join(album,ids[0],'original.png');
  execFileSync(bin,['--album-export-original',album,ids[0],output]);
  assert.deepEqual(readFileSync(output),readFileSync(selected));
  assert.notEqual(spawnSync(bin,['--album-export-original',album,ids[1],output]).status,0);
  assert.deepEqual(readFileSync(output),readFileSync(selected));
  symlinkSync(album,join(dir,'linked-album'));
  assert.notEqual(spawnSync(bin,['--album-collage-layout',join(dir,'linked-album'),'4',...ids]).status,0);
  assert.notEqual(spawnSync(bin,['--album-collage-layout',album,'4',ids[0],ids[0],ids[2],ids[3]]).status,0);
  assert.notEqual(spawnSync(bin,['--album-collage-layout',album,'6',...ids]).status,0);
  rmSync(selected);symlinkSync(join(album,ids[1],'original.png'),selected);
  assert.notEqual(spawnSync(bin,['--album-export-original',album,ids[0],join(dir,'rejected.png')]).status,0);
  console.log('24 exact original photo crop/composite rectangles at 4K and 8K; local original export is byte-identical and rejects symlinks and overwrite.');
} finally {rmSync(dir,{recursive:true,force:true});}
