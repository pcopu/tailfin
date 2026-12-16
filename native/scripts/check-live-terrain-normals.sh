#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat >"$tmp/main.swift" <<'SWIFT'
let states=[false,true]
var launches=0,frames=0
for hdr in states {
    for clouds in states { for pair in states { for other in states {
        precondition(LivePairedTerrainNormalMetal.admitsLaunch(hdr:hdr,originalClouds:clouds,
            localPair:pair,otherTerrainShader:other)==(hdr && clouds && pair && !other))
        launches+=1
    }}}
    for pair in states { for visible in states { for blending in states { for aligned in states {
        let expected:LivePairedTerrainNormalMetal.Admission = !hdr || !visible ? .inactive :
            (pair && (!blending || aligned) ? .bind:.refuse)
        precondition(LivePairedTerrainNormalMetal.admission(hdr:hdr,paired:pair,visibleLand:visible,
            blending:blending,previousAligned:aligned)==expected)
        frames+=1
    }}}}
}
precondition(LivePairedTerrainNormalMetal.shader.contains("[[buffer(19)]]") &&
    LivePairedTerrainNormalMetal.shader.contains("[[buffer(20)]]"))
var lighting=0
for pair in states { for classified in states { for ocean in states {
    precondition(LivePairedLandLightingMetal.admitsLaunch(pairedNormals:pair,
        classifiedPair:classified,originalOcean:ocean)==(pair && classified && ocean))
    lighting+=1
}}}
print("\(launches) normals launch, \(frames) runtime binding/refusal, \(lighting) elevated light launch cases; no GPU claim.")
SWIFT
swiftc "$root/native/Sources/TailfinMetal/LivePairedTerrainNormalMetal.swift" \
       "$root/native/Sources/TailfinMetal/LivePairedLandLightingMetal.swift" "$tmp/main.swift" -o "$tmp/check"
"$tmp/check"
