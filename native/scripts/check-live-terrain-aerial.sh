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
let opt=TerrainAerialMetal.enabled
let baseline=TerrainAerialMetal.disabled
precondition(opt.contains("[[buffer(17)]]")&&baseline.contains("(color)") && !baseline.contains("terrainAerial("))
print("{\"rendered\":false,\"launchAdmissions\":\(launch),\"frameAdmissions\":\(admission),\"liveMovingSurfaceAdmitted\":\(liveRetained)}")
EOF
swiftc "$root/native/Sources/TailfinMetal/TerrainAerialMetal.swift" "$scratch/main.swift" -o "$scratch/check"
"$scratch/check"
