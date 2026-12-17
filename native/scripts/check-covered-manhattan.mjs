/* The two existing pinned Manhattan recipes and their exact stock admission rules. */
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const src=f=>execFileSync('git',['show',pin+':src/world/'+f+'.ts'],{encoding:'utf8'});
const plain=s=>strip(s,{mode:'strip'}).replaceAll('export ','');
const geo=src('geo-math'),consts=src('world-constants');
const names=['EARTH_CIRCUMFERENCE_M','DEG2RAD','MAX_WEB_MERCATOR_LAT','POLAR_FALLBACK_LAT'];
const definitions=names.map(k=>consts.match(new RegExp('^export (const '+k+' = [^;]+;)','m'))[1]).join('\n');
const reference=new Function(definitions+'\n'+plain(geo.slice(geo.indexOf('export function clampCPU'),geo.indexOf('export function fractCPU')))+
  plain(geo.slice(geo.indexOf('export function wrapLongitudeDeg'),geo.indexOf('/** Exact inverse local-tangent')))+
  plain(src('landmarks/landmark-sites').replace(/^import .*$/m,''))+
  ';return {SITES,sitesNear,footprintExclusions,createGlobalGeoTransform};')();
const upstreamCity=src('city/city');
const pred=upstreamCity.match(/const nearby = (scene.visible && Math.hypot\(site.x - x, site.z - z\) < 20_000);/)[1];
const nearby=new Function('scene','site','x','z','return '+pred);
assert.match(upstreamCity,/sites = sitesNear\(lat, lon, 53_000\)/);
assert.match(upstreamCity,/update\(x, y, altitude, true\)/);
const terrain=src('terrain-world');
assert.match(terrain,/if \(take\) \{[\s\S]*?return;\s*\}\s*surface.update/);
assert.match(terrain,/await city.prepareCapture\(captureAltitude\)/);
const boundary=[];
for(const [lat,lon] of [[40.76,-73.98],[40.748421,-73.985671],[40.713,-74.01319],[40.15,-73.985671],[41.4,-73.985671]]){
  const sites=reference.sitesNear(lat,lon,53_000).filter(s=>s.id==='empire'||s.id==='oneWorld');
  for(const o of sites){
    const inSet=[19999.99,20000.01].map(dx=>nearby({visible:true},o,o.x+dx,o.z));
    assert.deepEqual(inSet,[true,false]);
    assert(!nearby({visible:false},o,o.x,o.z));
    const [a,b,r]=reference.SITES[o.id],n=16384,g=reference.createGlobalGeoTransform(a,b);
    const key='14/'+Math.floor(g.normX0*n)+'/'+Math.floor(g.normY0*n);
    const metres=1/(reference.createGlobalGeoTransform(lat,lon).normPerMeter*n);
    const circle=reference.footprintExclusions(key,metres).find(c=>c.id===o.id);
    assert(circle&&circle.radius===r);
    boundary.push(o.id);
  }
}
assert.deepEqual(boundary,['empire','oneWorld','empire','oneWorld','empire','oneWorld']);
const file=(name,mod='Metal')=>readFileSync('native/Sources/Tailfin'+mod+'/'+name+'.swift','utf8');
const core=file('CoveredManhattanSites','Core'),capture=file('LocalCaptureAncillary'),main=file('main');
assert.match(core,/hypot\(point.x-focus.x,point.y-focus.y\)<20_000/);
assert.match(core,/hypot\(point.x,point.y\)<tile.meters\*1.7/);
assert.match(core,/hypot\(c.point.x-midpoint.x,c.point.y-midpoint.y\)<c.radius/);
assert.match(capture,/CoveredManhattanSites.active\(anchor:anchor,focus:cityFocus,towers:sourceCityManhattan,brooklyn:sourceCityBrooklyn,allBridges:sourceCityBridges,allMonuments:sourceCityMonuments\)/);
assert.match(capture,/verticesBySite:siteCounts/);
assert.match(capture,/samplePacked\(point\)[\s\S]+?let sea=item.material.y == -1 \|\| item.material.y == -3[\s\S]+?v.position=SIMD4/);
const dryFlags=main.slice(main.indexOf('let flags:Set<String>=["--director-cloud-phase"'),main.indexOf('let rendering=try ShowcaseRendering(options:([archive.path]+extras)'));
assert.match(dryFlags,/"--director-city-manhattan"/);
if(process.argv.includes('--linked')){
  const verify=execFileSync(process.execPath,['native/scripts/authored-landmarks.cjs','verify','empire','oneWorld'],{encoding:'utf8'});
  assert.match(verify,/empire: 10668 vertices; position\/normal differing words 0\/0/);
  assert.match(verify,/oneWorld: 564 vertices; position\/normal differing words 0\/0/);
  console.log(verify.trim());
}
console.log('Pinned locked-city-focus admission, strict 20km boundary, source two-tile exclusions and unavailable-city controls checked.');
