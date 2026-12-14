import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {execFileSync} from 'node:child_process';
const flight=stripTypeScriptTypes(readFileSync('src/capture/flight-album.ts','utf8'),{mode:'strip'});
const start=flight.indexOf('export function downloadPhoto('),end=flight.indexOf('async function contactSheetImage(',start);
assert(start>=0&&end>start);
const anchor={click(){}};
const download=new Function('document','URL','window',flight.slice(start,end).replace('export ','')+';return downloadPhoto;')(
    {createElement:()=>anchor},{createObjectURL:()=>'',revokeObjectURL:()=>{}},{setTimeout:()=>{}});
const layout=stripTypeScriptTypes(readFileSync('src/capture/photo-layout.ts','utf8'),{mode:'strip'})
  .replace(/^import .*$/gm,'').replace(/^export /gm,'');
const place=new Function(layout+';return placePhoto;')();
const bin='native/.build/debug/TailfinReplay';
for(const t of [-1000.66,-1,0,1,999,1000,Date.UTC(2024,1,29,23,59,59,997),1797264000921.8]){
  for(const type of ['photo','collage']){
    download({type:type==='photo'?'image/png':'image/jpeg'},t);
    assert.equal(execFileSync(bin,['--photo-export-name',String(t),type],{encoding:'utf8'}).trim(),anchor.download);
  }
}
const ids=Array.from({length:5},(_,i)=>`00000000-0000-4000-A000-00000000000${i}`);
for(let slot=0;slot<4;slot++)for(const choice of ids){
  const input=ids.slice(0,4),expected=place(input.map(id=>({id})),slot,{id:choice}).map(p=>p.id);
  const result=JSON.parse(execFileSync(bin,['--photo-collage-swap',String(slot),choice,...input]));
  assert.deepEqual(result,expected);
}
console.log('Native handoff: 16 filenames and 20 slot replacement/swap cases match the original photo workflow.');
