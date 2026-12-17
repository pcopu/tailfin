/* Real packed + indexed synthetic city assets, never provider observations. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,mkdirSync,rmSync,writeFileSync,openSync,closeSync,ftruncateSync,linkSync} from 'node:fs';
import {join,dirname} from 'node:path';
import {tmpdir} from 'node:os';
import {loadUpstream} from './export-local-atlas.mjs';
const home=mkdtempSync(join(tmpdir(),'tailfin-covered-monuments-')),cli='native/.build/debug/TailfinMetal';
const run=argv=>JSON.parse(execFileSync(cli,argv,{maxBuffer:32*1024*1024}));
const sparse=(p,n)=>{const fd=openSync(p,'wx');try{ftruncateSync(fd,n);}finally{closeSync(fd);}};
try {
 const fix={lat:1.283724,lon:103.86054,label:'Synthetic Singapore skyline fixture',recommendedAltM:4000,headingDeg:24};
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
 assert(service.city.length>=4);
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
 const ring=concat(...[9,64,64,26,128,0,0,128,127,0,15].map(varint));
 const feature=field(2,concat(number(3,3),field(2,[0,0]),field(4,ring)));
 const dense=field(3,concat(field(1,'building'),number(5,256),number(15,2),
   field(3,'render_height'),field(4,field(1,'60')),...Array.from({length:1100},()=>feature)));
 const empty=concat([26,10,10,8],'building');
 for(const [i,t] of service.city.entries()){
   const dst=join(aux,'city',t.key+'.pbf');
   mkdirSync(dirname(dst),{recursive:true});
   writeFileSync(dst,i<2?dense:empty);
 }
 const args=['--showcase-director-preflight',plan,atlas,clock,archive,'--director-cloud-phase','original-browser','--video-raster','original-ultra','--director-terrain-aerial','original-browser'];
 const check=[...args,'--director-city-priority','original-browser','--director-city-ground','original-browser',
   '--director-city-shrink','original-browser','--director-city-curvature','original-browser'];
 const flag=['--director-city-monuments','original-browser'];
 const control=run(check);
 assert.deepEqual(control.plannedCityCurvatureVertices,{0:66000});
 assert.deepEqual(control.plannedPackedCityGround[0].groundRange,[100,100]);
 assert.equal(control.plannedCityPriority[0].indexedVertices,44000);
 assert.equal(control.plannedCoveredMonuments,undefined);
 assert.equal(spawnSync(cli,[...args,...flag],{stdio:'ignore'}).status,1);
 const result=run([...check,...flag]),group=result.plannedCoveredMonuments[0];
 assert.deepEqual(Object.keys(group).sort(),['flyer','marina']);
 let authored=0;
 const authoredMaterial={};
 for(const [id,n] of [['flyer',14292],['marina',43896]]){
   const raw=run(['--check-city-landmark',id]),witness=group[id];
   assert.equal(raw.length,n*10);
   let sea=0,low=Infinity,high=-Infinity,accented=0,minPaint=0xffffff,maxPaint=0;
   for(let i=0;i<raw.length;i+=10){
     if(raw[i+8]===-1||raw[i+8]===-3)sea++;
     if(raw[i+8]<-1.5)accented++;
     assert(raw[i+9]>1 && Number.isInteger(raw[i+9]));
     minPaint=Math.min(minPaint,raw[i+9]);maxPaint=Math.max(maxPaint,raw[i+9]);
     low=Math.min(low,raw[i+1]);high=Math.max(high,raw[i+1]);
   }
   authoredMaterial[id]={vertices:n,accentedVertices:accented,seaDatumVertices:sea,paintRange:[minPaint,maxPaint]};
   assert.deepEqual([witness.vertices,witness.groundAnchoredVertices,witness.seaAnchoredVertices,witness.excludedFootprints],[n,n-sea,sea,0]);
   assert.deepEqual(witness.groundRange,[sea?0:100,sea===n?0:100]);
   assert(Math.abs(witness.restYRange[0]-low)<1e-4 && Math.abs(witness.restYRange[1]-high)<1e-4);
   authored+=n;
 }
 assert.equal(authored,58188);
 assert.equal(result.plannedCityPriority[0].indexedVertices,44000);
 assert.deepEqual(result.plannedCityCurvatureVertices,{0:124188});
 const other={...result};
 for(const k of ['plannedCoveredMonuments','plannedCityPriority','plannedCityCurvatureVertices','plannedPackedCityGround','plannedShrunkCityVertices','plannedCityRestY']){
   delete other[k];delete control[k];
 }
 assert.deepEqual(other,control);
 const photos=['--director-ground-light','original-browser','--director-city-irradiance','original-browser',
   '--director-city-roof-photo','original-browser','--director-city-street-reflection','original-browser'];
 const custom=['--director-city-authored-material','original-browser'];
 assert.equal(spawnSync(cli,[...check,...flag,...custom],{stdio:'ignore'}).status,1);
 assert.equal(spawnSync(cli,[...check,...photos,...custom],{stdio:'ignore'}).status,1);
 const legacy=run([...check,...flag,...photos]);
 const {plannedCoveredAuthoredMaterials,...sameGeometry}=run([...check,...flag,...photos,...custom]);
 assert.deepEqual(plannedCoveredAuthoredMaterials,{0:authoredMaterial});
 assert.deepEqual(sameGeometry,legacy);
 console.log('Both Singapore landmarks use the original paint/datum material branch; all ordinary city vertices and unchanged photo inputs are excluded from the new receipt.');
 // Four mapped tiles alone would stage 132,000 expanded vertices. The
 // separate authored allowance must never raise the ordinary city limit.
 for(const t of service.city.slice(2,4))writeFileSync(join(aux,'city',t.key+'.pbf'),dense);
 const tooLarge=spawnSync(cli,[...check,...flag],{encoding:'utf8'});
 assert.equal(tooLarge.status,1);assert.equal(tooLarge.stdout,'');
 console.log('Sealed Singapore archive keeps both stock skyline meshes (58,188 authored vertices) and both full priority-budget mapped tiles (66,000 draw vertices), with exact declared datum, without exceeding either budget. The old 120,000 combined ceiling would reject 124,188.');
} finally {rmSync(home,{recursive:true,force:true});}
