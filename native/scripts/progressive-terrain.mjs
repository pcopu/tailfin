// Original source oracle, plus native paired-admission fixtures over localhost only.
import assert from 'node:assert/strict';
import {execFile,execFileSync} from 'node:child_process';
import {createServer} from 'node:http';
import {mkdtempSync,readdirSync,realpathSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {promisify} from 'node:util';

const native=fileURLToPath(new URL('../',import.meta.url)),root=resolve(native,'..');
const built=resolve(process.argv[2] ?? join(native,'.build','debug'));
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/world/'+p],{cwd:root,encoding:'utf8'});
const body=s=>s.replace(/^import[^;]*;/gm,'').replaceAll('export ','');
const geo=read('geo-math.ts'),constants=read('world-constants.ts').split('export const OCEAN_RADIUS')[0];
const projection=geo.slice(geo.indexOf('export function wrapLongitudeDeg'),geo.indexOf('/** Exact inverse local-tangent'))
 +'\n'+geo.slice(geo.indexOf('export function localOffsetToTileFrac'),geo.indexOf('export function classifyActiveRegion'));
const selection=new Function('return '+stripTypeScriptTypes(
 '(function(){\n'+body(constants)+'\nconst clampCPU=(v,lo,hi)=>Math.max(lo,Math.min(hi,v));\n'+body(projection)+'\n'+
 body(read('streaming/tile-layout.ts'))+'\n'+body(read('streaming/tile-scheduler.ts'))+`
 return ({lat,lon,alt,width,x,z,dx,dz,skip})=>{
   const geo=createGlobalGeoTransform(lat,lon),p=detailProfile(alt,width),layout=tileLayout(geo,p);
   const loader=typeof skip==='function'?skip():{
     peekDemCached:(z,x,y)=>skip&&(z+x+y)%7===0,peekColorCached:(z,x,y)=>skip&&(z+x+y)%5===0,
     isDemMissing:()=>false,isColorMissing:()=>false
   };
   return [collectFarTileJobs(geo,x,z,dx,dz,loader,layout,false),collectMidTileJobs(geo,x,z,dx,dz,loader,layout),
      collectDetailTileJobs(geo,x,z,dx,dz,p.window,loader,layout)].map(jobs=>jobs.map(
       ({z,x,y,needDem,needColor,distSq})=>({z,x,y,dem:needDem,color:needColor,weight:distSq})));
 };\n})`,{mode:'strip'}))()();

// Original browser compositor with a recording Canvas. This proves which
// cached pages are repainted on each frame; it does not compare GPU pixels.
const painted=new Function('return '+stripTypeScriptTypes(
 '(function(){\n'+body(constants)+'\nconst clampCPU=(v,lo,hi)=>Math.max(lo,Math.min(hi,v));\n'+body(projection)+'\n'+
 body(read('streaming/atlas-compositor.ts'))+`
 return (pages)=>{
   const geo=createGlobalGeoTransform(78,179.97),rect={minX:-3000,maxX:25000,minZ:-14000,maxZ:14000};
   const sets=new Set(pages.map(({z,x,y})=>[z,x,y].join('/')));
   const hits=[],ctx={fillRect:()=>{},drawImage:(id)=>hits.push(id)};
   const loader={peekColorCached(z,x,y) {
      const name=[z,wrapTileX(x,z),y].join('/');
      return z===7 || sets.has(name) ? name : undefined;
   },isFallbackColor:()=>false};
   compositeGlobalColorAtlas({width:256,getContext:()=>ctx},{ctx:null},rect,geo,loader,[7,12]);
   return hits;
 };\n})`,{mode:'strip'}))()();

const scratch=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-cadence-')));
try {
 const exe=join(scratch,'progressive'),file=join(scratch,'frames.json');
 const o=join(built,'TailfinCore.build');
 const objects=readdirSync(o).filter(f=>f.endsWith('.swift.o')).map(f=>join(o,f));
 execFileSync(process.env.SWIFTC||'swiftc',['-parse-as-library','-I',join(built,'Modules'),'-I',join(native,'Sources','CZlib'),
  '-o',exe,join(native,'scripts','progressive-terrain-fixture.swift'),...objects],{stdio:'inherit'});

 const cases=[];
 for(const [lat,lon] of [[0,-1],[46.58,7.98],[67.98178,12.90236],[78,179.97],[84.9,-179.97],[-60.01,179.97],[-84.9,179.97]]) {
  for(const [i,[alt,width,x,z,dx,dz]] of [[0,[1200,99999,173,-801,0,-1]],
    [1,[6000,99999,27_456,-878,.6,.8]],[2,[7100,99999,-20_019,11321,-1,0]],
    [3,[3000,520,11_270,-989,1,0]],[4,[4200,2120,23_421,15_221,-.846,.533]],
    [5,[6501,3971,35_734,-13_714,0,1]]]) cases.push({lat,lon,alt,width,x,z,dx,dz,skip:i%2!==0});
 }
 writeFileSync(file,JSON.stringify(cases));
 const results=JSON.parse(execFileSync(exe,[file],{encoding:'utf8'}));
 let tiles=0;
 for(const [i,frame] of cases.entries()) for(const [tier,expected] of selection(frame).entries()) {
  // Browser's stable order may tie geometrically symmetrical tiles; those
  // exact boundaries are retained by using the original visit order.
  const actual=results[i][tier];
  assert.equal(actual.length,expected.length);
  for(const [j,e] of expected.entries()) {
   const {weight,...job}=actual[j],{weight:want,...same}=e;
   assert.deepEqual(job,same,`frame ${i} tier ${tier} job ${j}`);
   assert(Math.abs(weight-want)<Math.max(1e-7,Math.abs(want)*1e-11));
   tiles++;
  }
 }

 const calls=[],bytes=(...rgb)=>Buffer.from(rgb).toString('latin1'),elevation=bytes(132,176,0),color=bytes(35,79,122),fine=bytes(95,137,200),extension=bytes(105,161,224);
 let sample=0;
 const server=createServer((req,res)=>{
  const m=req.url?.match(/^\/(sample|base|refine|extend|flat|cache|missing)\/(elevation|imagery)\/(\d+)\/(\d+)\/(\d+)$/);
  if(!m) return res.writeHead(400).end();
  const [,mode,layer,Z,X,Y]=m,z=+Z,x=+X,y=+Y;
  if(x<0||y<0||x>=2**z||y>=2**z) return res.writeHead(400).end();
  calls.push({mode,z,x,y,layer});
  if(mode==='missing'||mode==='base'&&z!==7||['refine','extend','flat'].includes(mode)&&z!==7&&z!==12) return res.writeHead(503).end();
  if(mode==='sample') {
   sample++;
   if(sample%5===0) return res.writeHead(200).end('not a tile');
   if(sample%2===0) return res.writeHead(404).end();
  }
  res.writeHead(200,{'Content-Type':'application/octet-stream'}).end(Buffer.from((layer==='elevation'?elevation:z===12&&mode==='refine'?fine:z===12&&mode==='extend'?extension:color).repeat(256*256),'latin1'));
 });
 try {
  await new Promise(ok=>server.listen(0,'127.0.0.1',ok));
  const lines=(await promisify(execFile)(exe,['http://127.0.0.1:'+server.address().port],{timeout:75_000})).stdout.trim().split('\n');
  const ordered=JSON.parse(lines.shift()),sampleCalls=calls.filter(x=>x.mode==='sample').map(({mode,...k})=>k);
  const [firstFine,secondFine]=JSON.parse(lines.shift());
  assert.deepEqual(sampleCalls,ordered.flat());
  const frame={lat:78,lon:179.97,alt:7000,width:99999,x:0,z:0,dx:1,dz:0,skip:false};
  const same=(a,b)=>['z','x','y','layer'].every(k=>a[k]===b[k]);
  const keys=jobs=>jobs.flatMap(({weight,dem,color,...tile})=>[
    ...(dem?[{...tile,layer:'elevation'}]:[]),...(color?[{...tile,layer:'imagery'}]:[])]);
  assert.deepEqual(ordered[0],keys(selection(frame)[2]).slice(0,10));
  const omit=(layer,z,x,y)=>ordered[0].some(k=>same(k,{layer,z,x,y}));
  const empty=()=>false;
  const reversed=selection({...frame,dx:-1,skip:()=>({peekDemCached:(z,x,y)=>omit('elevation',z,x,y),
    peekColorCached:(z,x,y)=>omit('imagery',z,x,y),isDemMissing:empty,isColorMissing:empty})})[2];
  assert.deepEqual(ordered[1],keys(reversed).slice(0,10));
  assert(sampleCalls.some(k=>k.x<4) && sampleCalls.some(k=>k.x>2**k.z-5));
  assert(calls.some(k=>k.mode==='missing'));
  const firstPaint=painted(firstFine),nextPaint=painted([...firstFine,...secondFine]);
  const fineCount=keys=>keys.filter(key=>key.startsWith('12/')).length;
  assert(fineCount(firstPaint)>0 && fineCount(nextPaint)>fineCount(firstPaint));
  assert(firstPaint.every(key=>nextPaint.includes(key)));
  assert.deepEqual(painted([...firstFine,...secondFine,...firstFine]),nextPaint);
  console.log('Original compositor retained '+(firstPaint.length-fineCount(firstPaint))+
   ' parent pages and expanded z12 from '+fineCount(firstPaint)+' to '+fineCount(nextPaint)+' pages.');

  console.log(cases.length+' original-source frames, '+tiles+' exact job identities/order and matched distance weights.');
  console.log(lines.join('\n'));
  console.log(calls.length+' calls to loopback only; original idle gates/turn, validity, warm dedupe, and atomic failed move passed.');
 } finally {await new Promise(ok=>{server.closeAllConnections();server.close(ok);});}
} finally {rmSync(scratch,{recursive:true,force:true});}
