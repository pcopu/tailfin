// Exercises exact native inventory and fixed loader with synthetic decoded tile
// bytes. Nothing here fetches, generates a provider's tiles, or admits a raster.
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,writeFileSync,renameSync,symlinkSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,dirname,resolve} from 'node:path';

const app=resolve(process.argv[2] || 'native/.build/debug/TailfinMetal');
const original='522c6550e0181cd64bef41434d4a724f6037a105';
const read=file=>execFileSync('git',['show',original+':'+file],{encoding:'utf8'});
const source=read('src/world/streaming/tile-layout.ts');
const numbers=read('src/world/world-constants.ts');
const constant=name=>Number(numbers.match(new RegExp('export const '+name+' = ([0-9_]+);'))?.[1].replaceAll('_',''));
const span=constant('FAR_WINDOW_METERS'),farCap=constant('FAR_ZOOM');
const fit=source.slice(source.indexOf('  const fit ='),source.indexOf('  const mid ='));
assert(fit.includes('fit(FAR_WINDOW_METERS, 12, FAR_ZOOM)'));
const pinnedZoom=new Function('geo','FAR_WINDOW_METERS','FAR_ZOOM',fit.replaceAll(': number','')+'\nreturn far;');
assert.equal(span,220000);
const path=mkdtempSync(join(tmpdir(),'tailfin-local-far-'));
const far=join(path,'far'),config=join(far,'surface.json');
const layers=['elevation','imagery'],tileBytes=196608;
const circ=40075016.68557849;
let coords=[67.98178,12.90236];
function manifest(overrides={}){
 const [latitude,longitude]=coords;
 const normPerMeter=1/(circ*Math.cos(latitude*Math.PI/180));
 const z=pinnedZoom({normPerMeter},span,farCap);
 writeFileSync(config,JSON.stringify({latitude,longitude,spacing:859.375,baseDEM:z,baseColor:z,
   cascadeGrid:257,revision:'synthetic-wide-far-source-a',...overrides}));
 return z;
}
function json(flag,...args){
 return JSON.parse(execFileSync(app,[flag,path,...args],{encoding:'utf8',timeout:25000}));
}
function refused(flag,...args){
 const r=spawnSync(app,[flag,path,...args],{encoding:'utf8',timeout:25000});
 assert.equal(r.error,undefined);assert.equal(r.signal,null);
 assert.notEqual(r.status,0,flag+' '+args.join(' '));
 assert.equal(r.stdout,'');
}
// Independent list: the chart's affine Mercator transform then actual
// half-texel bilinear footprint, all four source endpoints with X wrap.
function expected(z){
 const [latitude,longitude]=coords,r=latitude*Math.PI/180;
 const center=[(longitude+180)/360,(1-Math.asinh(Math.tan(r))/Math.PI)*.5];
 const n=2**z,dr=span*.5/(circ*Math.cos(r));
 const indices=uv=>[Math.floor(((uv-dr)*n*256-.5)/256),Math.floor(Math.ceil((uv+dr)*n*256-.5)/256)];
 const [ix,jx]=indices(center[0]),[iy,jy]=indices(center[1]),out=[];
 for(let y=iy;y<=jy;y++)for(let x=ix;x<=jx;x++)out.push(z+'/'+(x+n)%n+'-'+y+'.rgb');
 return out;
}
function verifySizes(row,want){
 assert.equal(row.providerRequests,0);assert.equal(row.rendered,false);
 assert.equal(row.layerLimit,128);assert.equal(row.coverageSpanMetres,span);
 assert.equal(row.requiredDecodedBytes,want.length*layers.length*tileBytes);
 for(const l of layers)assert.deepEqual(row[l].required,want.map(k=>l+'/'+k));
}
function writeTile(layer,f){
 const to=join(far,f);mkdirSync(dirname(to),{recursive:true});
 const pixels=Buffer.alloc(tileBytes);
 const sourceColor=layer==='elevation' ? [128,183,0]:[75,84,96];
 for(let i=0;i<tileBytes;i+=3)pixels.set(sourceColor,i);
 writeFileSync(to,pixels);
}
try {
 mkdirSync(far);
 const z=manifest({wideFarCoverage:true}),want=expected(z);
 assert.equal(z,9);assert.equal(want.length,81);
 const blank=json('--plan-local-far-supply');
 verifySizes(blank,want);
 assert.equal(blank.filesReady,false);
 for(const l of layers){
  assert.deepEqual(blank[l].missing,blank[l].required);assert.deepEqual(blank[l].invalid,[]);
  for(const f of blank[l].required)writeTile(l,f);
 }
 const complete=json('--plan-local-far-supply');
 assert.equal(complete.filesReady,true);
 const actual=json('--check-terrain-cascades');
 assert.deepEqual(actual.loaded,[true,false,false]);assert.deepEqual(actual.center,[1,0,0]);
 assert.deepEqual(actual.spans,[span,null,null]);assert.equal(actual.height,183);
 assert(!('offEdge' in actual));
 // The original 24/layer admission remains in effect unless the local far
 // author explicitly opts in; even a complete file set cannot override it.
 manifest({});
 refused('--plan-local-far-supply');refused('--check-terrain-cascades');
 manifest({wideFarCoverage:true,offlineAlternates:true});
 refused('--plan-local-far-supply');refused('--check-terrain-cascades');
 manifest({wideFarCoverage:true,spacing:500});
 refused('--plan-local-far-supply');
 manifest({wideFarCoverage:true,baseColor:10});
 refused('--plan-local-far-supply');refused('--check-terrain-cascades');
 manifest({wideFarCoverage:true});
 // Coarse-only files cannot produce a partial pair or fill a missing
 // sample with invented colors. Check absent, shortened and linked data.
 const target=complete.imagery.required.at(-1),file=join(far,target),held=file+'.hold';
 renameSync(file,held);
 const missing=json('--plan-local-far-supply');
 assert.deepEqual(missing.imagery.missing,[target]);assert.equal(missing.filesReady,false);
 refused('--check-terrain-cascades');
 writeFileSync(file,'not a tile');
 const short=json('--plan-local-far-supply');
 assert.deepEqual(short.imagery.invalid,[target]);assert.equal(short.filesReady,false);
 refused('--check-terrain-cascades');
 rmSync(file);symlinkSync(held,file);
 const linked=json('--plan-local-far-supply');
 assert.deepEqual(linked.imagery.invalid,[target]);assert.equal(linked.filesReady,false);
 refused('--check-terrain-cascades');
 rmSync(file);renameSync(held,file);
 assert.deepEqual(json('--check-terrain-cascades'),actual);

 for(const longitude of [179.99,-179.99]){
  coords=[67.98178,longitude];
  const z=manifest({wideFarCoverage:true}),want=expected(z);
  const wrap=json('--plan-local-far-supply');
  verifySizes(wrap,want);assert.equal(wrap.filesReady,false);
  assert(want.some(k=>k.startsWith(z+'/0-'))&&want.some(k=>k.startsWith(z+'/'+(2**z-1)+'-')));
 }
 coords=[84.99,179.99];
 manifest({wideFarCoverage:true,baseDEM:9,baseColor:9});
 refused('--plan-local-far-supply');
 console.log('Local fixed far: pinned z9 220 km Lofoten requires 81+81 exact files (31,850,496 bytes); actual admitted 183 m, no mid/detail or outside proof. Option off, bigger/linked/short/missing/polar sets refused; both date-line inventories match independently. Synthetic fixture, zero provider requests, no Apple render.');
} finally {rmSync(path,{recursive:true,force:true});}
