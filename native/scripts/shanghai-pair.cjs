const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module'),assert=require('node:assert/strict');
const body=(p)=>stripTypeScriptTypes(execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/world/'+p],{encoding:'utf8'}).replace(/^import .*$/gm,'').split('interface Footprint')[0],{mode:'strip'}).replaceAll('export ','');
const id=process.argv[2];assert(['finance','jinMao'].includes(id));const original=new Function(body('city/city-geometry.ts')+body('landmarks/architecture.ts')+body('city/skyline.ts')+`;return ${id==='finance'?'financialCenter':'jinMao'}()`)();
const actual=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-city-landmark',id],{maxBuffer:16*1024*1024}));
assert.equal(actual.length,original.indices.length*10);
let normals=0,maxNormal=0;
for(let i=0;i<original.indices.length;i++)for(let j=0;j<10;j++){
  const a=Math.fround(actual[i*10+j]),b=original.vertices[original.indices[i]*10+j];
  if(j>=3 && j<6){if(a!==b)normals++;maxNormal=Math.max(maxNormal,Math.abs(a-b));assert(Math.abs(a-b)<=2e-7,JSON.stringify({id,i,j,a,b}));}
  else assert.equal(a||0,b||0,JSON.stringify({id,i,j}));
}
console.log(id+': '+original.indices.length+' exact Float32 positions/tags; '+normals+' differing normal components, max '+maxNormal);
