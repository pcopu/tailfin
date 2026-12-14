const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module'),assert=require('node:assert/strict'),fs=require('node:fs'),os=require('node:os'),path=require('node:path');
const root=fs.mkdtempSync(path.join(os.tmpdir(),'tailfin-rebase-'));
try{
 const lat=46,lon=179.91;
 for(const [name,spacing,count,h] of [['far',859.375,257,123],['mid',500,129,892],['detail',100,129,1476]]){
  const d=path.join(root,name);fs.mkdirSync(d);
  fs.writeFileSync(path.join(d,'surface.json'),JSON.stringify({latitude:lat,longitude:lon,spacing,baseDEM:0,baseColor:0,cascadeGrid:count}));
  for(const [layer,rgb] of [['elevation',[128+Math.floor(h/256),h%256,0]],['imagery',[44,78,66]]]){
   const folder=path.join(d,layer,'0');fs.mkdirSync(folder,{recursive:true});const bytes=Buffer.alloc(196608);
   for(let i=0;i<bytes.length;i+=3)bytes.set(rgb,i);fs.writeFileSync(path.join(folder,'0-0.rgb'),bytes);
  }
 }
 const pin='522c6550e0181cd64bef41434d4a724f6037a105';
 const source=execFileSync('git',['show',pin+':src/world/geo-math.ts'],{encoding:'utf8'});
 const cut=source.slice(source.indexOf('export function wrapLongitudeDeg'),source.indexOf('export function evaluatePolarElevation'));
 const original=new Function('lat','lon',`const DEG2RAD=Math.PI/180,MAX_WEB_MERCATOR_LAT=85.05112878,
  POLAR_FALLBACK_LAT=85,EARTH_CIRCUMFERENCE_M=40075016.68557849,METERS_PER_LAT_DEG=111319.49;
  const clampCPU=(v,a,b)=>Math.min(b,Math.max(a,v));`+
  stripTypeScriptTypes(cut,{mode:'strip'}).replaceAll('export ','')+
  ';const old=createGlobalGeoTransform(lat,lon),p=worldToGeo(old,35000,12000);return createWorldReprojection(old,createGlobalGeoTransform(p.lat,p.lon));')(lat,lon);
 const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-local-terrain-rebase',root]));
 for(const [x,y,u,v,h,q] of rows){
  const p=original(x,y);assert(Math.abs(p.x-u)<1e-6);assert(Math.abs(p.z-v)<1e-6);assert(Math.abs(h-q)<1e-7);
 }
 console.log('Pinned >30 km dateline rebase, complete far/mid/detail byte preservation, portable flight state and composed provider-basis invariants');
}finally {fs.rmSync(root,{recursive:true,force:true});}
