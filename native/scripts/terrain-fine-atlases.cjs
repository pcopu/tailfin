const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process');
const {mkdtempSync,openSync,closeSync,ftruncateSync,writeSync,symlinkSync,rmSync,readFileSync}=require('node:fs');
const {join}=require('node:path'),{tmpdir}=require('node:os');
const original='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',original+':src/world/'+p],{encoding:'utf8'});
const constants=read('world-constants.ts'),image=read('terrain/terrain-imagery.ts');
const number=k=>Number(constants.match(new RegExp('export const '+k+' = (\\d[\\d_]*);'))[1].replaceAll('_',''));
const count=number('MID_COLOR_SIZE');
assert.equal(count,4096);assert.equal(number('DETAIL_COLOR_SIZE'),count);
const mid=number('MID_WINDOW_METERS'),details=['HIGH','LOW','CLOSE'].map(n=>number('DETAIL_WINDOW_'+n+'_M'));
assert(image.includes('texture(tex, at).grad(dx, dy)'));
const shader=readFileSync('native/Sources/TailfinMetal/TerrainImageTapsMetal.swift','utf8');
const app=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert(shader.includes('gradient2d(dx,dy)')&&shader.includes('max_anisotropy(16)'));
for(const route of ['terrainAtlasTaps(midUV,4096.f,atlasMid)','terrainAtlasTaps(detailUV,4096.f,atlasDetail)'])assert(app.includes(route));
const dir=mkdtempSync(join(tmpdir(),'tailfin-fine-atlas-'));
try{
 const files=['mid.rgba','detail.rgba','short.rgba','link.rgba'].map(n=>join(dir,n));
 for(const [i,path] of files.slice(0,3).entries()) {
  const fd=openSync(path,'wx');
  try { ftruncateSync(fd,count*count*4-(i===2?1:0));writeSync(fd,Buffer.from([11+8*i]),0,1,0); } finally {closeSync(fd);}
 }
 symlinkSync(files[0],files[3]);
 const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-fine-atlases',...files]));
 for(const [m,d,moving,allowed] of rows)assert.equal(allowed,Number(!moving&&m===mid&&details.includes(d)));
 assert.equal(rows.filter(r=>r[3]).length,3);
 console.log(rows.length+' pinned window admissions matched, exact bounded mid/detail pair and three refusals verified');
}finally{rmSync(dir,{force:true,recursive:true});}
