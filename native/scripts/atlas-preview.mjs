import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const raw=(path)=>execFileSync('git',['show',pin+':'+path],{encoding:'utf8'});
const constants=raw('src/world/world-constants.ts');
const image=raw('src/ui/atlas/DestinationImage.tsx');
const zoom=constants.match(/export const imageryZoom = \(latitude: number, zoom: number\) =>\s*([^;]+);/)[1];
const original=image.slice(image.indexOf('function tiles'), image.indexOf('function SatellitePreview'))
 .replace('place: GlobalLocationResult','place').replaceAll('i!','i').replaceAll('j!','j');
const plan=new Function('const imageryZoom=(latitude,zoom)=>'+zoom+'; const ESRI_IMAGERY_URL=(...coords)=>coords;'+original+';return tiles;')();
const temp=mkdtempSync(join(tmpdir(),'tailfin-atlas-preview-'));
try {
  const samples=[];
  for(const lat of [-85,-84,-61,-60,-59,-15,0,46,85]) for(const lon of [-180,-179,-90,0,90,179,180])
   for(const altitude of [5,88,361,5500,11000,1e8]) for(const heritage of [false,true]) samples.push([lat,lon,altitude,heritage?1:0]);
  writeFileSync(join(temp,'main.swift'),`import Foundation
while let line=readLine() {
 let v=line.split(separator:" ").compactMap{Double($0)}
 let tiles=AtlasPreviewTiles.plan(lat:v[0],lon:v[1],altitude:v[2],heritage:v[3]==1)
 print(String(decoding:try JSONEncoder().encode(tiles),as:UTF8.self))
}`);
  const binary=join(temp,'check');
  execFileSync('swiftc',['native/Sources/TailfinCore/AtlasPreviewTiles.swift',join(temp,'main.swift'),'-o',binary]);
  const lines=execFileSync(binary,{input:samples.map(x=>x.join(' ')).join('\n'),maxBuffer:4e6}).toString().trim().split('\n');
  assert.equal(lines.length,samples.length);
  for(const [i,[lat,lon,recommendedAltM,h]] of samples.entries()) {
    const actual=JSON.parse(lines[i]);
    const expected=plan({lat,lon,recommendedAltM,category:h?'heritage':'natural'});
    assert.equal(actual.length,4);
    for(const [j,t] of actual.entries()) {
      const e=expected[j];
      assert.deepEqual([t.z,t.x,t.y],e.src);
      const offset=s=>Number(s.split(' + ')[1].split(' * ')[0]);
      assert(Math.abs(t.left-offset(e.left))<1e-8);
      assert(Math.abs(t.top-offset(e.top))<1e-8);
    }
  }
  console.log(samples.length+' original Atlas preview plans match: zoom, extratropical cap, wraps, top/left offsets.');
} finally {rmSync(temp,{recursive:true,force:true});}
