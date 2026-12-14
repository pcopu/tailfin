const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module'),assert=require('node:assert/strict');
const show=(p)=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/world/'+p],{encoding:'utf8'});
const body=(p)=>stripTypeScriptTypes(show(p).replace(/^import .*$/gm,'').split('interface Footprint')[0],{mode:'strip'}).replaceAll('export ','');
const pyramid=new Function(body('city/city-geometry.ts')+body('landmarks/architecture.ts')+body('landmarks/monuments.ts')+';return pyramid')();
let count=0;
for(const match of show('landmarks/landmark-models.ts').matchAll(/(\w+): \(\) => pyramid\((\d+), (\d+), (\d+)\)/g)){
  const [,id,w,h,c]=match,expected=pyramid(+w,+h,+c);
  const actual=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-city-landmark',id],{maxBuffer:16*1024*1024}));
  assert.equal(actual.length,expected.indices.length*10);
  for(let i=0;i<expected.indices.length;i++)for(let j=0;j<10;j++)assert.equal(Math.fround(actual[i*10+j])||0,expected.vertices[expected.indices[i]*10+j]||0,JSON.stringify({id,i,j}));
  count++;
  console.log(id+': '+expected.indices.length+' exact Float32 vertices and metadata');
}
assert.equal(count,9);
