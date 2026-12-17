// Read the actual normal-terrain shader and run the emitted wet/cache gate;
// no external map data, texture synthesis or GPU output.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

const root=fileURLToPath(new URL('../../',import.meta.url));
const native=join(root,'native','Sources','TailfinMetal');
const path=join(native,'LivePairedWaterReflectionMetal.swift');
const source=readFileSync(path,'utf8');
const main=readFileSync(join(native,'main.swift'),'utf8');
const body=source.match(/bool livePairedReflectionReceiver\([^]*?\n    \}/)[0];
const bracket=main.slice(main.indexOf('        #if defined(TAILFIN_LIVE_PAIRED_WATER_REFLECTION) || defined(TAILFIN_LIVE_PAIRED_WATER_FLASH)'),main.indexOf('        #ifdef TAILFIN_NASA_NIGHT\n',main.indexOf('        #if defined(TAILFIN_LIVE_PAIRED_WATER_REFLECTION) || defined(TAILFIN_LIVE_PAIRED_WATER_FLASH)')));
assert.match(bracket,/const float wet=admittedCoastalWet/);
assert.match(bracket,/if\(mask<=\.001f\) return half4\(half3\(TERRAIN_AERIAL\(land,s\)\)/);
assert.match(bracket,/float3 reflectance=water.sky;/);
assert.match(bracket,/if\(livePairedReflectionReceiver\(mask,wet,liveWaterCloud.camera.w,p.ocean.y\)\) \{\s*reflectance=waterCloudReflection\(s.world,water.ray,water.sky/);
assert.match(bracket,/float3 litWater=oceanComposite\(water,reflectance\);/);
assert.match(bracket,/mix\(land,litWater,mask\)/);
assert.match(main,/if waterReflections,layers.ocean,cloudSurface != nil,let hdrReflectionPSO/);
assert.match(main,/let paired=livePairedWaterReflection \|\| goldenReflection \|\| mappedVolumeKey\s*let admitted=layers.ocean && palette != nil && \(!paired \|\| pairAligned\) \? cloudSurface:nil/);
assert.match(main,/let reflectedVolumeKey=\(admittedLiveWaterReflection \|\| mappedVolumeKey\) \? admitted\?\.volumeKey:nil/);
assert.match(main,/cache.volumeKey==coveredVolumeKey &&\s*\[cache.nearField,cache.farField,cache.nearLight,cache.farLight\].allSatisfy/);
assert.match(main,/goldenReflectionBound=goldenReflection && admitted != nil/);
assert.match(main,/goldenSunBound==factor.directSun,goldenReflectionBound==factor.reflectedClouds/);
const tmp=mkdtempSync(join(tmpdir(),'tailfin-regular-water-reflection-'));
try{
 const m=join(tmp,'main.swift'), app=join(tmp,'admit'), cpp=join(tmp,'proof.cpp'), run=join(tmp,'proof');
 writeFileSync(m,`
let x=[false,true]
var seen=0
for h in x {for c in x {for p in x {for w in x {for other in x {
    precondition(LivePairedWaterReflectionMetal.admits(hdr:h,sourceClouds:c,
        classifiedPair:p,localWater:w,otherMaterial:other)==(h&&c&&p&&w && !other))
    seen+=1
}}}}}
print(seen)
`);
 execFileSync('swiftc',[path,m,'-o',app]);
 assert.equal(execFileSync(app,{encoding:'utf8'}).trim(),'32');
 writeFileSync(cpp,`
#include <iostream>
${body}
int main(){float m,o,c,w;while(std::cin>>m>>o>>c>>w)std::cout<<livePairedReflectionReceiver(m,o,c,w)<<'\\n';}
`);
 execFileSync(process.env.CXX??'c++',['-std=c++20','-O2',cpp,'-o',run]);
 const rows=[];
 for(const mask of [-1,0,.0008,.001,.00101,.21,1])for(const measured of [0,.0007,.001,.00101,.37,1])
  for(const cache of [0,.5,.5001,1])for(const enabled of [0,.5,.5001,1]){
   rows.push([mask,measured,cache,enabled]);
 }
 const actual=execFileSync(run,{input:rows.map(r=>r.join(' ')).join('\n'),encoding:'utf8'}).trim().split('\n').map(Number);
 let reflected=0;
 for(let i=0;i<rows.length;i++){
  const [m,o,c,w]=rows[i].map(Math.fround),want=+(m>Math.fround(.001)&&o>Math.fround(.001)&&c>.5&&w>.5);
  assert.equal(actual[i],want);
  reflected+=want;
 }
 assert(reflected===36);
 console.log(`32 launch conditions, ${rows.length} emitted MSL receiver cases (${reflected} admitted); regular land, base water, missing caches and unknowns retained. No GPU.`);
}finally{rmSync(tmp,{recursive:true,force:true});}
