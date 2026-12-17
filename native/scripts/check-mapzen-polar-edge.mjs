// Real Dot map planner and tile decoder, injected PNGs only.
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {crc32,deflateSync} from 'node:zlib';
import {mkdtempSync,mkdirSync,readdirSync,rmSync,writeFileSync,realpathSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const native=fileURLToPath(new URL('../',import.meta.url)),root=join(native,'..');
const git=p=>execFileSync('git',['show',pin+':'+p],{cwd:root,encoding:'utf8'});
const part=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);};
const geo=git('src/world/geo-math.ts'),dem=git('src/world/streaming/dem-stitcher.ts');
const ts=part(geo,'export function clampCPU','export interface ArchipelagoMasks')+
  part(geo,'export function wrapLongitudeDeg','/** Exact inverse local')+
  part(geo,'export function worldToGeo','/** A change in Mercator')+
  part(geo,'export function evaluatePolarElevation','export function classifyRegionFromGeo')+
  part(geo,'function localOffsetToTileFrac','export function tileToLocalBounds')+
  part(dem,'function samplePixel','/** Freeze tile');
const src=stripTypeScriptTypes(ts,{mode:'strip'}).replaceAll('export function ','function ');
const og=new Function('TILE_PX',[
 'const DEG2RAD=Math.PI/180,EARTH_CIRCUMFERENCE_M=40075016.68557849,METERS_PER_LAT_DEG=EARTH_CIRCUMFERENCE_M/360,MAX_WEB_MERCATOR_LAT=85.05112878,POLAR_FALLBACK_LAT=85.05;',
 'const HEIGHT_LUT_MIN=-450,HEIGHT_LUT_MAX=9200;',
 'const fallbackGeoElevation=()=>{throw Error("Missing valid fixture tile did not fail");};',
 src,'return {createGlobalGeoTransform,worldToGeo,worldToTileFrac,sampleGlobalDemFromCache};'
].join('\n'))(256);
const zs=10,n=1<<zs,aperture=.5/256;
// Place a true tile boundary 2 m beyond a 125 m grid line so at least one
// valid row samples the half-texel apron on each hemisphere.
let low=85.02,high=85.045;
for(let i=0;i<50;i++){
 const j=(low+high)/2,g=og.createGlobalGeoTransform(j,180);
 if (og.worldToTileFrac(g,0,-1252,zs).ty<0) high=j;
 else low=j;
}
const lat=(low+high)/2;
const val=(x,y)=>1000+x/4+y/2;
const image=()=>{
 const block=(name,data)=>{
  const p=Buffer.concat([Buffer.from(name),data]);
  const out=Buffer.alloc(8+p.length);out.writeUInt32BE(data.length);p.copy(out,4);
  out.writeUInt32BE(crc32(p),4+p.length);return out;
 };
 const size=Buffer.alloc(13);size.writeUInt32BE(256);size.writeUInt32BE(256,4);size[8]=8;size[9]=2;
 const raw=Buffer.alloc(256*769);
 for(let y=0;y<256;y++)for(let x=0;x<256;x++){
  const h=val(x,y)+32768,i=y*769+1+x*3;
  raw[i]=h>>8;raw[i+1]=h&255;raw[i+2]=Math.round((h-Math.floor(h))*256);
 }
 return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),block('IHDR',size),block('IDAT',deflateSync(raw)),block('IEND',Buffer.alloc(0))]);
};
const tile=Float32Array.from({length:256**2},(_,i)=>val(i%256,Math.floor(i/256)));
const loader={peekDemCached:(z,x,y)=>{assert(z===zs);return y<0||y>=n?undefined:tile;}};
const build=resolve(process.argv[2]??join(native,'.build','debug'));
const core=join(build,'TailfinCore.build');
const temp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-mapzen-polar-')));
try {
 const exe=join(temp,'probe'),png=join(temp,'synthetic.png');
 writeFileSync(png,image());for (const d of ['0','1','empty-0','empty-1']) mkdirSync(join(temp,d));
 const objects=readdirSync(core).filter(f=>f.endsWith('.swift.o')).map(f=>join(core,f));
 execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),
  '-I',join(native,'Sources','CZlib'),'-o',exe,join(native,'Sources','TailfinMetal','TerrainStreamInput.swift'),
  join(native,'scripts','mapzen-polar-edge-fixture.swift'),...objects],{stdio:'inherit'});
 const result=JSON.parse(execFileSync(exe,[temp,png,String(lat),String(-lat)],{maxBuffer:12*1024**2}));
 assert.equal(result.samples.length,18);
 assert.equal(result.samples.filter(x=>!x.continuation).length,6);
 assert.equal(result.tilesFree,8);
 assert.equal(result.places.length,80);
 for(const p of result.places){
  const q=og.worldToGeo(og.createGlobalGeoTransform(...p.origin),...p.world);
  assert(Math.abs(p.geo[0]-q.lat)<=3e-12 && Math.abs(p.geo[1]-q.lon)<=3e-12);
 }
 assert.equal(result.samples.filter(w=>w.continuation && !w.tiles && w.analytic===129**2).length,8);
 let count=0,analytic=0,nearBorder=0,maxError=0;
 for(const w of result.samples){
  const g=og.createGlobalGeoTransform(w.latitude,w.longitude);
  let special=0;
  w.heights.forEach((h,i)=>{
   const x=w.origin[0]+i%w.count*w.spacing,z=w.origin[1]+Math.floor(i/w.count)*w.spacing;
   const a=og.worldToTileFrac(g,x,z,zs).ty;
   if(a<0||a>=n)special++;
   else if(a<aperture||a>n-aperture)nearBorder++;
   const expected=Math.fround(og.sampleGlobalDemFromCache(loader,g,x,z,[zs]));
   const native=Math.fround(h);
   maxError=Math.max(maxError,Math.abs(native-expected));
   assert.equal(native,expected,'Float32 gradient or analytic mismatch at '+[x,z,native,expected]);
  });
  assert.equal(w.analytic,special);count+=w.heights.length;analytic+=special;
 }
 assert(nearBorder>100&&analytic>1000);
 // Cache only: re-open original cached source in an independent native process,
 // with exact new flag and existing success/output/error contracts.
 const cli=join(build,'TailfinMetal');
 const reply=JSON.parse(execFileSync(cli,['--check-mapzen-terrain',lat+',180',
                     '--from-cache',join(temp,'0'),'--mapzen-polar-edge','original-browser'],{encoding:'utf8'}));
 assert.equal(reply.tiles,result.samples[0].tiles);
 assert.equal(reply.proceduralPolarSamples,result.samples[0].analytic);
 const refuse=(...args)=>assert.notEqual(spawnSync(cli,args).status,0);
 refuse('--check-mapzen-terrain',lat+',180','--from-cache',join(temp,'0'));
 refuse('--check-mapzen-terrain',lat+',180','--from-cache',join(temp,'0'),'--mapzen-polar-edge','wrong');
 for(const [i,origin] of [lat,-lat].entries()){
  const start=(i===0?86:-86)+',-179.9',empty=join(temp,'empty-'+i);
  const args=['--from-cache',empty,'--mapzen-polar-edge','original-browser-continuation'];
  const only=JSON.parse(execFileSync(cli,['--check-mapzen-terrain',origin+',180',...args,'--start-at',start],{encoding:'utf8'}));
  assert.equal(only.source,'tailfin-analytic-polar-elevation');
  assert.equal(only.tiles,0);assert.equal(only.entirelyAnalytic,true);assert.equal(only.proceduralPolarSamples,129**2);
  assert(Math.abs(only.position[0]-(i===0?86:-86))<1e-12 && Math.abs(only.position[1]+179.9)<1e-12);
  refuse('--check-mapzen-terrain',origin+',180',...args); // Empty real cache cannot substitute.
  refuse('--check-mapzen-terrain',origin+',180',...args,'--start-at',(i===0?90:-90)+',180');
  refuse('--check-mapzen-terrain',origin+',180','--from-cache',empty,'--start-at',start);
  refuse('--check-mapzen-terrain',origin+',180','--from-cache',empty,'--mapzen-polar-edge','original-browser','--start-at',start);
 }
 console.log(JSON.stringify({rendered:false,windows:18,entirelyAnalyticWindows:8,coordinates:80,
   methods:['injected-png','cache-only-real-native-cli'],matchedVertices:count,analytic,validHalfTexelAperture:nearBorder,
   maxMetresError:maxError,mockedProviderRequests:result.mockedRequests,
   noNewCallsOrCachedTilesOutsideRaster:true,keptLastOnMissingRealCancellationAndTruePole:true}));
} finally {rmSync(temp,{recursive:true,force:true});}
