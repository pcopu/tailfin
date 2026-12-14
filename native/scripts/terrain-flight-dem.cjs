const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module'),assert=require('node:assert/strict');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/world/streaming/atlas-buffers.ts'],{encoding:'utf8'});
const cut=source.slice(source.indexOf('export function sampleDemGridBilinear'));
const fn=new Function('const OPEN_OCEAN_BED_Y=-200, mixCPU=(a,b,t)=>a+(b-a)*t, clampCPU=(x,a,b)=>Math.min(b,Math.max(a,x));'+
  stripTypeScriptTypes(cut,{mode:'strip'}).replaceAll('export ','')+';return [sampleDemGridBilinear,sampleDemGridMaxInDisk];')();
const grids=[[1800,800,.04],[3600,400,.03],[7200,110,0]].map(([span,base,margin])=>({
  rect:{minX:-span/2,maxX:span/2,minZ:-span/2,maxZ:span/2},margin,
  values:Float32Array.from({length:81},(_,i)=>base+(i%9)*Math.floor(i/9)+(i%9)*2-Math.floor(i/9)),
}));
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-terrain-flight-dem']));
for(const [x,y,h,m] of rows){
 const height=grids.map(g=>fn[0](g.values,9,g.rect,x,y,g.margin)).find(v=>v!==null)??null;
 const maxima=grids.map(g=>fn[1](g.values,9,g.rect,x,y,380)).filter(v=>v!==null);
 assert.equal(h,height);assert.equal(m,maxima.length?Math.max(...maxima):null);
}
console.log(rows.length+' independently matched original flight-height and all-ring lookout samples');
