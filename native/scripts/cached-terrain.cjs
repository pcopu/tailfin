// Execute the pinned sampler and compositor with the same decoded tile fixture.
const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module'),assert=require('node:assert/strict');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/world/streaming/'+p],{encoding:'utf8'});
const dem=read('dem-stitcher.ts'),color=read('atlas-compositor.ts');
const original=new Function('document',`
 const TILE_PX=256,HEIGHT_LUT_MIN=-450,HEIGHT_LUT_MAX=9200;
 const clampCPU=(x,a,b)=>Math.min(b,Math.max(a,x)),mixCPU=(a,b,t)=>a+(b-a)*t;
 const isPolarLatitude=()=>false,isValidTileY=(y,z)=>y>=0&&y<2**z;
 const fallbackGeoElevation=()=>{throw Error("unexpected DEM fallback")};
 const worldToTileFrac=(geo,x,z,level)=>({tx:(.5+x*geo.normPerMeter)*2**level,ty:(.5+z*geo.normPerMeter)*2**level});
 const tileToWorldBounds=(geo,z,tx,ty)=>({minX:(tx/2**z-.5)/geo.normPerMeter,maxX:((tx+1)/2**z-.5)/geo.normPerMeter,minZ:(ty/2**z-.5)/geo.normPerMeter,maxZ:((ty+1)/2**z-.5)/geo.normPerMeter});
 `+stripTypeScriptTypes(dem.slice(dem.indexOf('type DemCache'),dem.indexOf('/** Freeze')),{mode:'strip'}).replaceAll('export ','')+
 stripTypeScriptTypes(color.slice(color.indexOf('export function createPolarScratchCanvas')),{mode:'strip'}).replaceAll('export ','')+
 ';return {sampleGlobalDemFromCache,compositeGlobalColorAtlas,createPolarScratchCanvas}');
const ops=[];
const document={createElement(){
 const canvas={};let image,gradients=[];
 canvas.getContext=()=>({
  createImageData:()=>({}),createLinearGradient:(x,y,toX,toY)=>({x,y,toX,toY,addColorStop(){}}),
  drawImage(img){image=img;gradients=[]},
  fillRect(){gradients.push(this.fillStyle)},
 });
 Object.defineProperty(canvas,'record',{get:()=>({image,gradients:[...gradients]})});
 return canvas;
}};
const {sampleGlobalDemFromCache,compositeGlobalColorAtlas,createPolarScratchCanvas}=original(document);
const parents=(x,y)=>(x===1023||x===1024)&&(y===1023||y===1024);
const values=(n)=>new Float32Array(65_536).fill(n),h80=values(80),h396=values(396);
const parent={rgb:[32,44,60]},child={rgb:[232,164,120]},loader={
 peekDemCached(z,x,y){if(z===11&&parents(x,y))return h80;if(z===12&&x===2047&&y===2048)return h396;},
 peekColorCached(z,x,y){if(z===11&&parents(x,y))return parent;if(z===12&&x===2048&&y===2048)return child;},
 isFallbackColor:()=>false,
};
const circumference=40075016.68557849,span=circumference/4096,edge=span*.49,geo={normPerMeter:1/circumference,latDeg:0};
const size=4096;
compositeGlobalColorAtlas({width:size,getContext:()=>({
 fillRect(){},drawImage(tile,x,y,w,h){ops.push([tile.record??{image:tile,gradients:[]},x,y,w,h]);}
})},createPolarScratchCanvas(),{minX:-edge,maxX:edge,minZ:-edge,maxZ:edge},geo,loader,[11,12]);
assert(ops.some(([r])=>r.image===child&&r.gradients.length===2));
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-cached-terrain']));
let checked=0;
for(const [u,v,height,level,r,g,b] of rows){
 const wx=u*span/256,wz=v*span/256;
 assert.equal(height,sampleGlobalDemFromCache(loader,geo,wx,wz,[12,11]));assert.equal(level,u<0&&v>=0?12:11);
 const outPoint=[(wx+edge)/(edge*2)*size,(wz+edge)/(edge*2)*size]; let out;
 for(const [record,x,y,w,h] of ops){
  if(outPoint[0]<x||outPoint[0]>=x+w||outPoint[1]<y||outPoint[1]>=y+h) continue;
  const px=(outPoint[0]-x)*256/w,py=(outPoint[1]-y)*256/h;
  let a=1;for(const d of record.gradients){
   const dx=d.toX-d.x,dy=d.toY-d.y;
   a*=Math.min(1,Math.max(0,((px-d.x)*dx+(py-d.y)*dy)/(dx*dx+dy*dy)));
  }
  const prev=out;out=prev?record.image.rgb.map((c,i)=>prev[i]+(c-prev[i])*a):record.image.rgb;
 }
 // Canvas draws tiles with a 0.35 output-pixel apron; mesh texels are world-point sampled.
 assert(out&&out.every((c,i)=>Math.abs(Math.round(c)-[r,g,b][i])<=1));
 checked++;
}
console.log(`${checked} cached source points: exact DEM and parent/child imagery within one code; actual injected adaptive window mixed fine elevation and separate imagery, and held old admission on uncovered replacement`);
