const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module'),assert=require('node:assert/strict');
const body=(p)=>stripTypeScriptTypes(execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/world/'+p],{encoding:'utf8'}).replace(/^import .*$/gm,'').split('interface Footprint')[0],{mode:'strip'}).replaceAll('export ','');
const original=new Function(body('city/city-geometry.ts')+body('landmarks/architecture.ts')+body('landmarks/observatories.ts')+';return spaceNeedle()')();
const actual=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-city-landmark','needle'],{maxBuffer:16*1024*1024}));
assert.equal(actual.length,original.indices.length*10);
for(let i=0;i<original.indices.length;i++)for(let j=0;j<10;j++)assert.equal(Math.fround(actual[i*10+j])||0,original.vertices[original.indices[i]*10+j]||0,JSON.stringify({i,j}));
console.log(original.indices.length+' Space Needle expanded vertices exactly match upstream Float32 position, normal, datum and tag');
