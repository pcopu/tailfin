// Exact original shadeWater call contract and literal Metal math. No renderer.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

const root=fileURLToPath(new URL('../../',import.meta.url));
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const original=execFileSync('git',['show',pin+':src/world/terrain/terrain-shader.ts'],{cwd:root,encoding:'utf8'});
const terrain=original.slice(original.indexOf('const cloudTransmittance = clamp('),original.indexOf('const rawNdotL'));
assert.match(terrain,/sampleCloudShadow\(xz, max\(hC, float\(0\)\)\),\s*float\(0\.24\),\s*float\(1\.0\)/);
assert.match(terrain,/\.mul\(sampleTerrainSunTSL\(xz, uSunDir, wMid\)\)/);
const water=original.slice(original.indexOf('const water = shadeWater('));
assert.match(water,/footprint,\s*cloudTransmittance,\s*inlandWaterMask,/);
const native=join(root,'native','Sources','TailfinMetal');
const path=join(native,'LivePairedWaterSunMetal.swift');
const msl=readFileSync(path,'utf8').match(/    #define TAILFIN_LIVE_PAIRED_WATER_SUN 1\n([^]*?)    """/)[1];
const scene=readFileSync(join(native,'main.swift'),'utf8');
assert.match(scene,/livePairedWaterSun && cloudShadows \? LivePairedWaterSunMetal.shader/);
assert.match(scene,/if livePairedWaterSun \{\s*let staged=try makeScene\(true,wanted\.1\)/);
assert.match(scene,/case "--ocean-cloud-sun" where !livePairedWaterSun/);
assert.match(scene,/case "--ocean-terrain-sun" where !livePairedWetTerrainSun/);
assert.match(scene,/if livePairedNormals \|\| livePairedLand \|\| livePairedWetTerrainSun \{\s*let actualHDR/);
assert.match(scene,/visibleLand:visible.terrain \|\| \(livePairedWetTerrainSun && layers.ocean\),\s*blending:blend != nil,previousAligned:aligned/);
assert.match(scene,/let wantsCloudSurface=LivePairedWaterSunMetal.needsCloudCache\(receiver:cloudSurfaceShadows,\s*terrainVisible:visible.terrain,waterVisible:localOcean && layers.ocean,waterSun:livePairedWaterSun\)/);
assert.match(scene,/cloudSurfaceShadow:wantsCloudSurface/);
assert.match(scene,/pairedVolumeSurface:sourceCloudVolumeKey && livePairedWaterSun && wantsCloudSurface/);
assert.match(scene,/let receiverKey=livePairedWaterSun \? \(admitted\?\.volumeKey.map \{SIMD3<Float>\(\$0.direction\)\} \?\? daylightKey\):daylightKey/);
assert.match(scene,/let active=admitted != nil && receiverKey.y>0/);
assert.match(scene,/solarActive:SIMD4\(receiverKey,active \? 1:0\)/);
const wetTerrain=scene.match(/#ifdef TAILFIN_LIVE_PAIRED_WET_TERRAIN_SUN\n([^]*?)#elif defined\(TAILFIN_PAIRED_WATER_TERRAIN_SUN\)/)[1];
assert.match(wetTerrain,/admittedCoastalWet\(s,p,current,previous\)>\.001f/);
assert.match(wetTerrain,/livePairedTerrainSun\(s.world.xz,p.sun.xyz,p.grid,pairedNormalElevations,previousPairedNormalElevations,p.surface.y\):1.f/);
const block=scene.match(/        #ifdef TAILFIN_LIVE_PAIRED_WATER_SUN\n([^]*?)        #else\n        #ifdef TAILFIN_NASA_NIGHT/)[1];
assert.match(block,/liveWaterSunPosition\(s.world.xz,s.coastal.x\)/);
assert(!block.includes('s.world.y'));
assert.match(block,/liveWaterSunReceiver\(admittedCoastalWet\(s,p,current,previous\),p.ocean.y,cloudReceiver.solarActive.w\)/);
assert.match(block,/liveWaterSunTransmission\(sunlight,CLOUD_DIRECT_SUN\(waterSunPoint\)\) : sunlight/);
assert.equal(block.match(/previous,(?:mask,)?coastalSun,PAIRED_SHORE_WET/g).length,2);
assert.match(block,/const float coastalSun=sunlight;/);
const tmp=mkdtempSync(join(tmpdir(),'tailfin-water-sun-'));
try{
  const swift=join(tmp,'main.swift'),admit=join(tmp,'admit');
  writeFileSync(swift,`
for paired in [false,true] {for receiver in [false,true] {
    precondition(LivePairedWaterSunMetal.admits(pairedWater:paired,cloudReceiver:receiver)==(paired&&receiver))
}}
var rows=[Bool]()
for receiver in [false,true] {for terrain in [false,true] {for water in [false,true] {for candidate in [false,true] {
    let actual=LivePairedWaterSunMetal.needsCloudCache(receiver:receiver,terrainVisible:terrain,
        waterVisible:water,waterSun:candidate)
    let expected=receiver && (terrain || (water && candidate))
    precondition(actual==expected)
    rows.append(actual)
}}}}
precondition(rows.filter {$0}.count==5)
print("4+16")
`);
  execFileSync('swiftc',[path,swift,'-o',admit]);
  assert.equal(execFileSync(admit,{encoding:'utf8'}).trim(),'4+16');
  const cpp=join(tmp,'gate.cpp'),app=join(tmp,'gate');
  writeFileSync(cpp,`
#include <algorithm>
#include <iomanip>
#include <iostream>
using std::clamp; using std::max;
struct float2 {float x,y;};
struct float3 {float x,y,z;};
${msl}
int main(){
  std::cout<<std::setprecision(9);
  float x,z,h,w,en,a,t,c;
  while(std::cin>>x>>z>>h>>w>>en>>a>>t>>c){
    auto p=liveWaterSunPosition(float2{x,z},h);
    const bool enabled=liveWaterSunReceiver(w,en,a);
    std::cout << enabled << ' ' << p.x << ' ' << p.y << ' ' << p.z << ' ' <<
      (enabled ? liveWaterSunTransmission(t,c) : t) << '\\n';
  }
}
`);
  execFileSync(process.env.CXX??'c++',['-std=c++20','-O2',cpp,'-o',app]);
  const rows=[];
  for(const h of [-47,-.01,0,.051,5.6141,1283.5])
    for(const wet of [0,.001,.0011,.41,1])
      for(const e of [0,.5,.5001,1]) for(const a of [0,.5,.5001,1])
        for(const t of [.2,.61,1]) for(const c of [-.1,.24,.32,.697,1,1.09]) {
          const x=(rows.length%1024-41)*123.51,z=(512-rows.length%1024)*93.65;
          rows.push([x,z,h,wet,e,a,t,c].map(Math.fround));
        }
  const actual=execFileSync(app,{input:rows.map(r=>r.join(' ')).join('\n'),encoding:'utf8',maxBuffer:4*1024*1024})
    .trim().split('\n').map(r=>r.split(' ').map(Number));
  let lit=0,maxDelta=0;
  assert.equal(actual.length,rows.length);
  for(let i=0;i<rows.length;i++){
    const [x,z,h,wet,e,a,t,c]=rows[i];
    const enabled=wet>Math.fround(.001)&&e>.5&&a>.5;
    const transmission=enabled ? Math.fround(t*Math.min(Math.max(c,Math.fround(.24)),1)) : t;
    const [bound,X,Y,Z,L]=actual[i];
    assert.equal(bound,+enabled);
    assert.deepEqual([X,Y,Z].map(Math.fround),[x,Math.max(h,0),z]);
    maxDelta=Math.max(maxDelta,Math.abs(Math.fround(L)-transmission));
    if(enabled) lit++;
  }
  assert.equal(maxDelta,0);
  console.log(`4 opt-in launch and 16 cloud-cache visibility conditions; ${rows.length} literal Metal receiver rows (${lit} observed-wet/active); source sample position and transmission exact at float32. No GPU.`);
}finally{rmSync(tmp,{recursive:true,force:true});}
