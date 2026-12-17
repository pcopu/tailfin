/* Bounded native cache-only Mercator-to-polar handoff against the pinned charts. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,rmSync,realpathSync,writeFileSync} from 'node:fs';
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
const stream=execFileSync('git',['show',pin+':src/world/streaming/atlas-streamer.ts'],{encoding:'utf8'});
assert.match(stream,/Math\.hypot\(aircraftX, aircraftZ\) <= ORIGIN_REBASE_THRESHOLD_M/);
assert.match(stream,/geo = createGlobalGeoTransform\(originLat, originLon, originLabel\)/);
const cli='native/.build/debug/TailfinMetal';
const run=(...a)=>JSON.parse(execFileSync(cli,a,{encoding:'utf8'}));
const fails=(...a)=>{const r=spawnSync(cli,a,{encoding:'utf8'});assert.equal(r.status,1);assert.equal(r.stdout,'');};
const root=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-polar-handoff-')));
try {
 let checks=0;
 for(const sign of [1,-1]){
   const cache=join(root,sign===1?'north':'south');mkdirSync(cache);
   const key=createHash('sha256').update('mapzen-aws-elevation-tiles-prod/terrarium/decoded-rgb-v1').digest('hex');
   const entry=join(cache,'tailfin-earth-tiles-v1-'+key);mkdirSync(entry);
   writeFileSync(join(entry,'owner'),key+'\n00000000-0000-4000-8000-000000000000');
   const kind=sign===1?'arctic':'antarctic';
   const sourceChart=chart(sign*85.04,180);
   const args=['--check-mapzen-terrain',[sign*85.04,180].join(','),'--from-cache',cache,'--mapzen-polar-edge','original-browser-continuation'];
   const handoff=['--mapzen-polar-chart','original-browser'];
   const held=run(...args,...handoff,'--start-at',[sign*85.21,-179.95].join(','));
   assert.equal(held.entirelyAnalytic,true);assert.equal(held.handoff,undefined);
   for(const [latitude,longitude] of [[sign*85.65,-179.9],[sign*86.8,179.6]]){
     const start=[latitude,longitude].join(',');
     const withChart=run(...args,...handoff,'--start-at',start);
     const {handoff:next,...prior}=withChart;
     assert.deepEqual(prior,run(...args,'--start-at',start));
     assert.equal(prior.tiles,0);assert.equal(prior.proceduralPolarSamples,129**2);
     const polar=chart(latitude,longitude),from=reproject(polar,sourceChart)(0,0);
     const origin=where(sourceChart,from.x,from.z);
     assert(Math.hypot(from.x,from.z)>30_000);
     assert(Math.max(Math.abs(next.shift[0]-from.x),Math.abs(next.shift[1]-from.z))<1e-6);
     assert(Math.max(Math.abs(next.chart[0]-origin.lat),Math.abs(next.chart[1]-origin.lon))<5e-11);
     assert.deepEqual(next.aircraft,[0,7000,0]);
     const scratch=run('--check-polar-surface',kind,'0','0','--polar-origin',next.chart.join(','));
     assert.equal(scratch.rendered,false);assert.equal(scratch.procedural,true);
     assert.equal(next.heightSHA256,scratch.surface.heightSHA256);
     assert.equal(next.rgbaSHA256,scratch.surface.rgbaSHA256);
     assert(Number.isFinite(next.ground)&&next.ground<next.aircraft[1]);
     checks++;
   }
   fails(...args,...handoff); // no real tile can be borrowed from the empty source cache
   fails(...args,...handoff,'--start-at',[sign*90,180].join(','));
   fails('--check-mapzen-terrain',[sign*85.04,180].join(','),'--from-cache',cache,...handoff);
   fails('--check-mapzen-terrain',[sign*85.04,180].join(','),'--mapzen-polar-edge','original-browser-continuation',...handoff,'--start-at',[sign*86,180].join(','));
 }
 console.log(checks+' real cache-only native chart handoffs across both hemispheres/date-line sides. Original shift and geographic charts agree, both new cap buffers match the standalone source scratch, short origins hold and no real tiles are fabricated.');
} finally {rmSync(root,{recursive:true,force:true});}
