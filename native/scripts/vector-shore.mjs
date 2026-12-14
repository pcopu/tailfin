import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes} from 'node:module';
const upstream=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/world/streaming/surface-tiles.ts'],{encoding:'utf8'});
const source=upstream.slice(upstream.indexOf('export const SHORE_OFFSET'),upstream.indexOf('export interface SurfaceTile'));
const encode=new Function(stripTypeScriptTypes(source,{mode:'strip'}).replaceAll('export ','')+';return encodeShoreDistance')();
let seed=667;
const specimens=[];
for(const size of [1,16,31,64,256])for(const meters of [1,17,318,10_000])for(const mode of [0,1,2]) {
  const red=Array.from({length:size*size},()=>{
    seed=(Math.imul(seed,1664525)+1013904223)>>>0;
    return mode===0?255:mode===1?0:seed>>>24;
  });
  specimens.push({red,size,meters});
}
const expected=specimens.map(({red,size,meters})=>{
  const rgba=new Uint8ClampedArray(red.length*4);
  red.forEach((r,i)=>{rgba[i*4]=r});
  encode(rgba,size,meters);
  return red.map((_,i)=>rgba[i*4+3]);
});
const result=execFileSync('swift',['run','--package-path','native','TailfinReplay','--check-vector-shore-distance'],{input:JSON.stringify(specimens),encoding:'utf8',maxBuffer:8*1024*1024});
assert.deepEqual(JSON.parse(result),expected);
console.log(specimens.length+' pinned worker cases, '+expected.reduce((n,x)=>n+x.length,0)+' exact shore-distance bytes');
