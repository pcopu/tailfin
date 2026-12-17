/* All four existing bridge recipes against the original expanded source geometry. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync,mkdtempSync,mkdirSync,rmSync,writeFileSync,openSync,closeSync,ftruncateSync,linkSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
import {join,dirname} from 'node:path';
import {tmpdir} from 'node:os';
import {loadUpstream} from './export-local-atlas.mjs';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=f=>execFileSync('git',['show',pin+':src/world/'+f+'.ts'],{encoding:'utf8'});
const body=s=>strip(s.replace(/^import .*$/gm,''),{mode:'strip'}).replaceAll('export ','');
const sites=source('landmarks/landmark-sites');
const {BRIDGES,SITES}=new Function(body(sites.slice(0,sites.indexOf('export function gateSection')))+';return {BRIDGES,SITES}')();
const specs={
  towerBridge:['towerBridge','river-crossings',14904,1440,57],
  brooklyn:['brooklynBridge','river-crossings',48672,1872,42],
  harbour:['harbourBridge','monuments',14436,1008,316],
  gate:['goldenGate','golden-gate',66396,3744,0]
};
let total=0,deltaPos=0,deltaNormals=0;
for(const [id,[fn,file,expectedSea,expectedBeacon,radius]] of Object.entries(specs)){
  assert.equal(SITES[id][2],radius);
  const original=new Function([
    'const BRIDGES='+JSON.stringify(BRIDGES)+';',
    body(sites.slice(sites.indexOf('export const HALF_SUSPENSION'),sites.indexOf('export function isBridge'))),
    body(source('city/city-geometry').split('interface Footprint')[0]),
    body(source('landmarks/architecture')),
    body(source('landmarks/'+file)),
    'return '+fn+'();'
  ].join('\n'))();
  const native=(process.argv.includes('--linked') || process.argv.includes('--sealed'))?
   JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-bridge-landmark',id],{maxBuffer:32000000})):null;
  if(native)assert.equal(native.length,original.indices.length*8);
  let sea=0,beacon=0,low=Infinity,high=-Infinity;
  for(let i=0;i<original.indices.length;i++){
    const k=original.indices[i]*10,datum=original.vertices[k+8];
    if(datum===-1)sea++;else if(datum===-3)beacon++;else throw new Error('Unexpected source datum');
    low=Math.min(low,original.vertices[k+1]);high=Math.max(high,original.vertices[k+1]);
    if(!native)continue;
    assert.equal(native[i*8+6],original.vertices[k+9]);assert.equal(native[i*8+7],datum);
    for(let n=0;n<6;n++){
      const delta=Math.abs(Math.fround(native[i*8+n])-original.vertices[k+n]);
      if(n<3)deltaPos=Math.max(delta,deltaPos);else deltaNormals=Math.max(delta,deltaNormals);
    }
  }
  assert.deepEqual([sea,beacon],[expectedSea,expectedBeacon]);
  total+=original.indices.length;
  if(process.argv.includes('--sealed'))testSealed(id,SITES[id],expectedSea,expectedBeacon,[low,high]);
  console.log(id+': '+original.indices.length+' geometry vertices, source sea/beacon '+sea+'/'+beacon+', exclusion '+radius+' m.');
}
assert.equal(total,152472);
assert(deltaPos<.0002&&deltaNormals<.000001);
const core=readFileSync('native/Sources/TailfinCore/CoveredManhattanSites.swift','utf8');
const host=readFileSync('native/Sources/TailfinMetal/LocalCaptureAncillary.swift','utf8');
const main=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const order=core.match(/^        case ([a-zA-Z,]+)$/m)?.[1].split(',');
assert.deepEqual(order,Object.keys(SITES));
assert.match(core,/case \.gate: 0/);
assert.match(core,/site.model.exclusionRadius>0,abs\(loc.x-latitude\)<=0.5/);
assert.match(host,/bridge=site.model.isBridge/);
assert.match(host,/coveredBridges:sourceCityBridges \? bridges:nil/);
const dry=main.slice(main.indexOf('let flags:Set<String>=["--director-cloud-phase"'),main.indexOf('let rendering=try ShowcaseRendering(options:([archive.path]+extras)'));
assert.match(dry,/"--director-city-bridges"/);
console.log(total+' total source vertices. Max linked position '+deltaPos+' m, normal '+deltaNormals+'; no GPU claim.');

function testSealed(id,location,expectedSea,expectedBeacon,rest,cli='native/.build/debug/TailfinMetal') {
 const home=mkdtempSync(join(tmpdir(),'tailfin-bridge-family-'));
 const run=argv=>JSON.parse(execFileSync(cli,argv,{maxBuffer:2*1024*1024}));
 const sparse=(p,n)=>{const fd=openSync(p,'wx');try{ftruncateSync(fd,n);}finally{closeSync(fd);}};
 const fix={lat:location[0],lon:location[1],label:'Synthetic city terrain fixture',recommendedAltM:4000,headingDeg:24};
 try {
 const lat=String(fix.lat),lon=String(fix.lon),center=[0,0],clock='24',span='14000';
 const plan=join(home,'plan.json'),atlas=join(home,'atlas.json'),archive=join(home,'archive'),cut=join(archive,'cut-0');
 const aux=join(cut,'ancillary');
 const {catalog}=loadUpstream('en');
 writeFileSync(atlas,JSON.stringify(catalog));
 writeFileSync(plan,JSON.stringify({duration:1,initialShot:1,cues:[
   {at:0,call:'teleportToLocation',args:[fix],spanMeters:Number(span)},
   {at:0,call:'setWeather',args:['sky-clear']},{at:0,call:'setTimeOfDay',args:[23,140]}
 ]}));
 const packed=run(['--plan-capture-archive',lat,lon,span,'0','0','0','0','0','0']);
 mkdirSync(join(cut,'atlases'),{recursive:true});
 writeFileSync(join(cut,'capture.json'),JSON.stringify({far:center,mid:center,focus:center,cityFocus:center}));
 for(const [i,f] of packed.files.entries()){

   const n=[2048,1024,4096,1024,4096,1536][i];
   if(i%2===1) {
     const bytes=Buffer.alloc(4*n*n);
     for(let j=0;j<bytes.length;j+=4)bytes.writeFloatLE(100,j);
     writeFileSync(join(cut,'atlases',f),bytes);
   } else sparse(join(cut,'atlases',f),4*n*n);
 }
 for(const [layer,values] of [['elevation',packed.elevation],['imagery',packed.imagery]])for(const [z,x,y] of values){
   const parent=join(cut,'tiles',layer,String(z));mkdirSync(parent,{recursive:true});
   sparse(join(parent,x+'-'+y+'.rgb'),256*256*3);
 }
 const ancillary=['--plan-capture-ancillary',lat,lon,'0','0','0','0','4000',String(Math.sin(23*Math.PI/180))];
 const service=run(ancillary);
 assert(service.city.length>0);
 mkdirSync(aux);writeFileSync(join(archive,'ancillary-index.json'),'{"version":1}');
 writeFileSync(join(aux,'surface-index.json'),JSON.stringify({transportation:Object.fromEntries(service.surface.map(t=>[t.key,69]))}));
 const mask=join(home,'synthetic-mask.rgba'),rgba=Buffer.alloc(1024*1024*4);
 for(let i=3;i<rgba.length;i+=4)rgba[i]=16;
 writeFileSync(mask,rgba);
 for(const t of service.surface){const dst=join(aux,'surface',t.key+'.rgba');mkdirSync(dirname(dst),{recursive:true});linkSync(mask,dst);}
 const concat=(...parts)=>Buffer.concat(parts.map(x=>Buffer.isBuffer(x)?x:Buffer.from(x)));
 const varint=n=>{const a=[];while(n>=128){a.push(128+n%128);n=Math.floor(n/128);}a.push(n);return Buffer.from(a);};
 const field=(n,b)=>{b=Buffer.from(b);return concat(varint(n*8+2),varint(b.length),b);};
 const number=(n,b)=>concat(varint(n*8),varint(b));
 const empty=concat([26,10,10,8],'building');
 for(const t of service.city) mkdirSync(dirname(join(aux,'city',t.key+'.pbf')),{recursive:true});
 const args=['--showcase-director-preflight',plan,atlas,clock,archive,'--director-cloud-phase','original-browser','--video-raster','original-ultra','--director-terrain-aerial','original-browser'];

 const priority=['--director-city-priority','original-browser'];
 const plantBase=[...args,...priority,'--director-city-ground','original-browser','--director-city-shrink','original-browser'];
 const landmarks=['--director-city-bridges','original-browser'];
 assert.equal(spawnSync(cli,[...args,...landmarks],{stdio:'ignore'}).status,1);
 const n=16384,L=location[0],B=location[1];
 const norm=(a,b)=>[(b+180)/360,(1-Math.asinh(Math.tan(a*Math.PI/180))/Math.PI)*.5];
 const w=norm(L,B),x=Math.floor(w[0]*n),y=Math.floor(w[1]*n);
 const key='14/'+x+'/'+y,metres=service.city.find(t=>t.key===key).meters;
 const latAtTile=Math.atan(Math.sinh(Math.PI*(1-2*y/n)));
 const localScale=40_075_016.68557849*Math.cos(latAtTile),extent=4096;
 const cx=Math.round((w[0]-x/n)*localScale/metres*extent),cy=Math.round((w[1]-y/n)*localScale/metres*extent);
 assert(cx>20&&cx<extent-20&&cy>20&&cy<extent-20);
 const shell=concat(...[9,2*(cx-12),2*(cy-12),26,48,0,0,48,47,0,15].map(varint));
 const underTower=field(3,concat(field(1,'building'),number(5,extent),number(15,2),
     field(2,concat(number(3,3),field(2,[0,0]),field(4,shell))),field(3,'render_height'),field(4,field(1,'60'))));
 for(const item of service.city)writeFileSync(join(aux,'city',item.key+'.pbf'),item.key===key?underTower:empty);

 const base=run([...plantBase,'--director-city-curvature','original-browser']);
 assert.deepEqual(base.plannedCityCurvatureVertices,{0:30});
 assert.equal(base.plannedCityPriority[0].indexedVertices,20);
 assert.equal(base.plannedCoveredBridges,undefined);
 assert.deepEqual(base.plannedPackedCityGround[0].groundRange,[100,100]);
 const planned=run([...plantBase,'--director-city-curvature','original-browser',...landmarks]);
 const group=planned.plannedCoveredBridges[0],receipt=group[id],excluded=location[2]>0?1:0;
 assert.deepEqual(Object.keys(group),[id]);
 const total=expectedSea+expectedBeacon,ordinary=excluded?0:30;
 assert.deepEqual({vertices:receipt.vertices,beacons:receipt.beacons,seaLevelVertices:receipt.seaLevelVertices,excludedFootprints:receipt.excludedFootprints},
  {vertices:total,beacons:expectedBeacon,seaLevelVertices:expectedSea,excludedFootprints:excluded});
 assert.equal(planned.plannedCityPriority[0].indexedVertices,excluded?0:20);
 assert.deepEqual(planned.plannedCityCurvatureVertices,{0:total+ordinary});
 assert.deepEqual(planned.plannedPackedCityGround[0].groundRange,[0,ordinary?100:0]);
 for(let axis=0;axis<2;axis++)assert(Math.abs(receipt.restYRange[axis]-rest[axis])<1e-4);
 const control={...base},comparison={...planned};
 for(const k of ['plannedCoveredBridges','plannedCityPriority','plannedCityCurvatureVertices','plannedPackedCityGround','plannedShrunkCityVertices','plannedCityRestY']){
   delete control[k];delete comparison[k];
 }
 assert.deepEqual(comparison,control);
 if(id==='brooklyn'){
   const shared=run([...plantBase,'--director-city-curvature','original-browser',...landmarks,'--director-city-brooklyn','original-browser']);
   assert.deepEqual(shared.plannedCoveredBrooklyn[0],receipt);
   delete shared.plannedCoveredBrooklyn;assert.deepEqual(shared,planned);
 }
 if(id==='gate'){
   const photos=['--director-ground-light','original-browser','--director-city-irradiance','original-browser',
     '--director-city-roof-photo','original-browser','--director-city-street-reflection','original-browser'];
   const finalArgs=[...plantBase,'--director-city-curvature','original-browser',...landmarks,...photos];
   const old=run(finalArgs),custom=['--director-city-authored-material','original-browser'];
   const {plannedCoveredAuthoredMaterials,...otherwise}=run([...finalArgs,...custom]);
   const raw=JSON.parse(execFileSync(cli,['--check-bridge-landmark',id],{maxBuffer:32000000}));
   let sea=0,accented=0,lo=0xffffff,hi=0;
   for(let i=0;i<raw.length;i+=8){
     const paint=raw[i+6],datum=raw[i+7];
     if(datum===-1||datum===-3)sea++;
     if(datum<-1.5)accented++;
     lo=Math.min(lo,paint);hi=Math.max(hi,paint);
   }
   assert.deepEqual(plannedCoveredAuthoredMaterials,{0:{gate:{vertices:total,accentedVertices:accented,seaDatumVertices:sea,paintRange:[lo,hi]}}});
   assert.deepEqual(otherwise,old);
   console.log('Golden Gate original custom material has '+accented+' accent vertices, all '+sea+' at source sea datum; shell and geometry unchanged.');
 }
 console.log(id+': sealed archive retains '+total+' sea/beacon vertices over a 100m DEM, ordinary shell '+(excluded?'removed at source exclusion':'retained; radius zero')+'. Default and unrelated fields unchanged.');
 } finally {rmSync(home,{recursive:true,force:true});}
}
