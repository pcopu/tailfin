/* Compare the original Brooklyn model and its newly covered sea-datum receiver. */
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=f=>execFileSync('git',['show',pin+':src/world/'+f+'.ts'],{encoding:'utf8'});
const body=s=>strip(s.replace(/^import .*$/gm,''),{mode:'strip'}).replaceAll('export ','');
const bridge=new Function([
 'const BRIDGES={brooklyn:{angle:-0.766}};',
 body(source('city/city-geometry').split('interface Footprint')[0]),
 body(source('landmarks/architecture')),
 body(source('landmarks/river-crossings')),
 'return brooklynBridge();'
].join('\n'))();
assert.match(source('landmarks/landmark-sites'),/brooklyn: \[40.705685, -73.996345, 42\]/);
assert.match(source('landmarks/river-crossings'),/architecture\(BRIDGES.brooklyn.angle, SEA_LEVEL\)/);
const height=[];
let sea=0,beacons=0,positionDelta=0,normalDelta=0;
const actual=process.argv.includes('--linked')?
 JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-bridge-landmark','brooklyn'],{maxBuffer:16000000})):null;
if(actual)assert.equal(actual.length,bridge.indices.length*8);
for(let i=0;i<bridge.indices.length;i++){
  const k=bridge.indices[i]*10,datum=bridge.vertices[k+8];
  height.push(bridge.vertices[k+1]);
  if(datum===-1)sea++;else if(datum===-3)beacons++;else throw new Error('Unexpected source datum');
  if(actual){
    for(let n=0;n<6;n++){
      const d=Math.abs(Math.fround(actual[i*8+n])-bridge.vertices[k+n]);
      if(n<3)positionDelta=Math.max(positionDelta,d);else normalDelta=Math.max(normalDelta,d);
    }
    assert.equal(actual[i*8+6],bridge.vertices[k+9]);
    assert.equal(actual[i*8+7],datum);
  }
}
assert.deepEqual([bridge.indices.length,sea,beacons],[50544,48672,1872]);
assert.equal(Math.min(...height),-5);assert(Math.abs(Math.max(...height)-82.4)<1e-5);
assert(positionDelta<.00008&&normalDelta<.000001);
const owner=readFileSync('native/Sources/TailfinMetal/LocalCaptureAncillary.swift','utf8');
assert.match(owner,/CoveredManhattanSites.active\(anchor:anchor,focus:cityFocus,towers:sourceCityManhattan,brooklyn:sourceCityBrooklyn,allBridges:sourceCityBridges,allMonuments:sourceCityMonuments\)/);
assert.match(owner,/if bridge \|\| sourceCityMonuments \{[\s\S]*?checked.insert\(point\)[\s\S]*?samplePacked\(point\)/);
assert.match(owner,/let sea=item.material.y == -1 \|\| item.material.y == -3\s*let ground=sea \? Float\(0\):datum.x/);
assert.match(owner,/excludedFootprints:excluded\[site.id,default:0\]/);
assert.match(owner,/bridges\["brooklyn"\] \?\? inactiveBridge/);
const main=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const dryFlags=main.slice(main.indexOf('let flags:Set<String>=["--director-cloud-phase"'),main.indexOf('let rendering=try ShowcaseRendering(options:([archive.path]+extras)'));
assert.match(dryFlags,/"--director-city-brooklyn"/);
console.log('Original covered bridge: '+sea+' sea-level and '+beacons+' beacon vertices, natively decoded max position '+positionDelta+' m and normal '+normalDelta+'; not a render.');
