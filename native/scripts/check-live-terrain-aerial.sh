#!/usr/bin/env bash
# Exact Swift runtime admission seam. The existing TSL/MSL differential
# covers the final terrain shader; this exercises the new source stage policy.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd -P)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cat >"$scratch/main.swift" <<'EOF'
import Foundation
let values=[false,true]
var admission=0,launch=0,liveRetained=0
for hdr in values {
    for original in values {
        for pair in values {
            for outer in values {
                let selected=TerrainAerialMetal.admitsLive(hdr:hdr,originalClouds:original,localPair:pair,proceduralHorizon:outer)
                precondition(selected == (hdr && original && pair && !outer))
                launch+=1
            }
        }
    }
    for validPair in values {
        for land in values {
            for moving in values {
                for live in values {
                    let mode=TerrainAerialMetal.admission(live:live,hdr:hdr,paired:validPair,visibleLand:land,blending:moving)
                    let want:TerrainAerialMetal.Admission
                    if live && !hdr {want = .inactive}
                    else if hdr && validPair && (live || (land && !moving)) {want = .bind}
                    else {want = .refuse}
                    precondition(mode==want)
                    if live && hdr && validPair && moving {
                        precondition(mode == .bind)
                        liveRetained+=1
                    }
                    admission+=1
                }
            }
        }
    }
}
var polarAdmissions=0
let optionsA:[Int?]=[nil,129,256], optionsB:[Int?]=[nil,257,256]
for known in values {for clipmap in values {for far in optionsA {for mid in optionsB {for detail in optionsA {
    let polar=TerrainAerialMetal.admitsAnalyticPolar(known:known,clipmap:clipmap,far:far,mid:mid,detail:detail)
    precondition(polar == (known && clipmap && far==256 && mid==256 && detail==256))
    for hdr in values {for original in values {for outer in values {
        precondition(TerrainAerialMetal.admitsLive(hdr:hdr,originalClouds:original,localPair:false,
            proceduralHorizon:outer,analyticPolar:polar)==(polar && hdr && original && !outer))
        polarAdmissions+=1
    }}}
}}}}}
precondition(polarAdmissions==864)
var mapzenCases=0
for curved in values {for mesh in values {for stream in values {for other in values {
    let supported=TerrainAerialMetal.admitsMapzen(curved:curved,measured:mesh,stream:stream,otherSource:other)
    precondition(supported == (curved && mesh && stream && !other))
    for hdr in values {for original in values {for apron in values {
        let admitted=TerrainAerialMetal.admitsLive(hdr:hdr,originalClouds:original,localPair:false,
            proceduralHorizon:apron,mapzenElevation:supported)
        precondition(admitted == (supported && hdr && original && !apron))
        mapzenCases+=1
    }}}
}}}}
precondition(mapzenCases==128)
let opt=TerrainAerialMetal.enabled
let baseline=TerrainAerialMetal.disabled
precondition(opt.contains("[[buffer(17)]]")&&baseline.contains("(color)") && !baseline.contains("terrainAerial("))
print("{\"rendered\":false,\"launchAdmissions\":\(launch),\"frameAdmissions\":\(admission),\"liveMovingSurfaceAdmitted\":\(liveRetained)}")
EOF
node --no-warnings --input-type=module - "$root" <<'JS'
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';
const root=process.argv[2],cli=join(root,'native/.build/debug/TailfinMetal');
const check=(...a)=>JSON.parse(execFileSync(cli,['--check-polar-atmosphere-option',...a],{encoding:'utf8'}));
const fail=(...a)=>{const r=spawnSync(cli,['--check-polar-atmosphere-option',...a],{encoding:'utf8'});
  assert.equal(r.status,1);assert.equal(r.stdout,'');};
const w=['--polar-coverage','original-browser'],h=['--renderer','experimental-hdr'];
const air=['--terrain-aerial','original-browser'],sky=['--sky-radiance','original-browser'];
for(const kind of ['arctic','antarctic']){
 const p=['--polar-surface',kind],both=check(...p,...w,...h,...air,...sky);
 assert.deepEqual(both,{kind,wide:true,water:false,sky:true,aerial:true,normals:false,terrainSun:false,landMaterial:false,detailProfile:false,waterClouds:false,rendered:false,provider:false});
 assert.equal(check(...p,...h,...sky).aerial,false);
 assert.equal(check(...p,...w,...h).aerial,false);
 fail(...p,...h,...air);fail(...p,...w,...air);fail(...p,...sky);fail(...p,...w,...h,...sky,...sky);
}
const main=readFileSync(join(root,'native/Sources/TailfinMetal/main.swift'),'utf8');
assert.match(main,/if polarAerial,actualHDR \{[^]*guard hasPairedBuffer,polarCoverage != nil,terrainClipmap != nil,blend==nil/);
assert.match(main,/TERRAIN_AERIAL\(mix\(land,oceanComposite\(lead,lead\.sky\),wet\.x\),s\)/);
assert.match(main,/let directMapzen=mapzenAerial && surface==nil && terrainStream != nil && blend==nil[^]*MemoryLayout<Float>\.stride==samples\.length/);
assert.match(main,/let hasPairedBuffer=surface\.map \{\$0\.heights === samples\}==true \|\| directMapzen/);
JS
swiftc "$root/native/Sources/TailfinMetal/TerrainAerialMetal.swift" "$scratch/main.swift" -o "$scratch/check"
"$scratch/check"
