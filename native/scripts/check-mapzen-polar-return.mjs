/* Actual linked cache-only polar-to-Mercator returns against pinned charts. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,rmSync,realpathSync,writeFileSync,readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const code=execFileSync('git',['show',pin+':src/world/geo-math.ts'],{encoding:'utf8'});
const clip=(a,b)=>{const lo=code.indexOf(a),hi=code.indexOf(b,lo+1);assert(lo>=0&&hi>lo);return code.slice(lo,hi);};
const constants='const DEG2RAD=Math.PI/180,EARTH_CIRCUMFERENCE_M=40075016.68557849,METERS_PER_LAT_DEG=EARTH_CIRCUMFERENCE_M/360,MAX_WEB_MERCATOR_LAT=85.05112878,POLAR_FALLBACK_LAT=85.05;';
const source=clip('export function clampCPU','export interface ArchipelagoMasks')+clip('export function wrapLongitudeDeg','export function evaluatePolarElevation');
const {chart,where,reproject}=new Function(constants+strip(source,{mode:'strip'}).replaceAll('export function ','function ')+
 '\nreturn {chart:createGlobalGeoTransform,where:worldToGeo,reproject:createWorldReprojection};')();

const cli='native/.build/debug/TailfinMetal';
const run=(...a)=>JSON.parse(execFileSync(cli,a,{encoding:'utf8'}));
const sha=buf=>createHash('sha256').update(buf).digest('hex');
const same=(a,b,tol)=>{assert.equal(a.length,b.length);a.forEach((v,i)=>assert(Math.abs(v-b[i])<tol,JSON.stringify([a,b,tol])));};
const root=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-polar-return-')));
try {
 const key=sha('mapzen-aws-elevation-tiles-prod/terrarium/decoded-rgb-v1');
 const owner='00000000-0000-4000-8000-000000000001';
 let pairs=0,withheld=0,explicitCacheReturns=0;
 const offline=['--mapzen-cache-only','enabled'];
 const core=readFileSync('native/Sources/TailfinCore/TerrainStream.swift','utf8');
 assert.match(core,/func reanchored\(at anchor:GeoAnchor\)[^]*polarBoundary:polarBoundary,provider:provider/);
 for (const sign of [1,-1]) {
   const origin=[sign*85.6,180],old=chart(...origin);
   const start=['--check-mapzen-polar-return',origin.join(',')];
   const metres=40075016.68557849/360;
   const short=run(...start,'0',String(sign*21_000),'7000');
   assert.equal(spawnSync(cli,[...start,'0',String(sign*21_000),'7000',...offline]).status,1);
   const mixed=run(...start,'0',String(sign*(85.6-85.045)*metres),'7000');
   const stillCap=run(...start,'0',String(sign*(85.6-85.20)*metres),'7000');
   for(const held of [short,mixed,stillCap]) assert.deepEqual(held,{rendered:false,entered:false});
   withheld+=3;
   for(const x of [-2600,2600]){
     const z=sign*(85.6-84.75)*metres;
     const args=[...start,String(x),String(z)];
     const report=run(...args,'7000');
     const g=where(old,x,z),target=chart(g.lat,g.lon),future=reproject(old,target)(x+18,z+22);
     assert.equal(report.rendered,false);assert.equal(report.entered,false);
     same(report.target,[g.lat,g.lon],5e-11);assert(report.addresses.length>0&&report.addresses.length<=36);
     const cache=join(root,String(pairs)),entry=join(cache,'tailfin-earth-tiles-v1-'+key);
     mkdirSync(cache);mkdirSync(entry);
     writeFileSync(join(entry,'owner'),key+'\n'+owner);
     // Cache envelope is deliberately synthetic: constant real-format RGB
     // bytes at 186.25 m; no stock geography/imagery or network required.
     const rgb=Buffer.alloc(256**2*3);
     for(let i=0;i<rgb.length;i+=3){rgb[i]=128;rgb[i+1]=186;rgb[i+2]=64;}
     const files=report.addresses.map(([level,tx,ty],i)=>{
       assert.equal(level,10);assert(tx>=0&&tx<1024&&ty>=0&&ty<1024);
       const file=[i+1,'dem',level,tx,ty,'tile'].join('.');
       const bytes=Buffer.concat([Buffer.from('tailfin rgb v1 '+owner+' '+file+'\n'),rgb]);
       writeFileSync(join(entry,file),bytes);return {file,bytes};
     });
     const next=run(...args,'7000','--from-cache',cache);
     assert.deepEqual(run(...args,'7000','--from-cache',cache,...offline),next);explicitCacheReturns++;
     assert.equal(next.rendered,false);assert.equal(next.entered,true);assert.equal(next.preservedMotion,true);
     assert.deepEqual(next.addresses,report.addresses);assert.equal(next.ground,186.25);
     const dem=Buffer.alloc(129**2*4);
     for(let i=0;i<dem.length;i+=4)dem.writeFloatLE(186.25,i);
     assert.equal(next.heightSHA256,sha(dem));
     same(next.projected,[future.x,future.z],1e-6);
     same(next.aircraft,[future.x,7000,future.z],1e-6);
     const low=run(...args,'100','--from-cache',cache);
     assert.equal(low.entered,false);assert.equal(low.aircraft,undefined);
     const missing=files.at(-1);rmSync(join(entry,missing.file));
     const partial=run(...args,'7000','--from-cache',cache);
     assert.equal(partial.entered,false);assert.equal(partial.ground,undefined);assert.equal(partial.heightSHA256,undefined);
     assert.deepEqual(run(...args,'7000','--from-cache',cache,...offline),partial);
     writeFileSync(join(entry,missing.file),missing.bytes);
     assert.deepEqual(run(...args,'7000','--from-cache',cache),next);
     withheld+=2;pairs++;
   }
 }
 assert.equal(explicitCacheReturns,4);
 console.log(JSON.stringify({rendered:false,mapsDownloaded:0,exactNativeMercatorReturns:pairs,explicitCacheReturns,
   withheld,movementPreserved:true,terrainBytesMatch:true,recoveredIdentically:true}));
} finally {rmSync(root,{recursive:true,force:true});}
