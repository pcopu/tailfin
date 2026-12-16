# V3 Lofoten motion-anchor acceptance

This checks the four shared masked-pilot anchors, not worldwide provider
coverage or full visual parity. Use the actual outputs of
[the held-body motion runs](VISUAL-MOTION.md), not stock movie files,
reconstructed frames, PNG interpolation, a still repeated at four clocks,
or software-rendered images. The native raw capture and original-browser
driver intentionally supply no GPU “visibility masks.” V3 derives direct
common geometric support independently from the actual matched poses.

## Inputs and command

Keep both captures, the exact paired capsule and any manually reviewed
labels in one private local folder. Nothing is sent or fetched. Run
Python 3 with NumPy and Pillow:

```sh
python3 native/scripts/compare-lofoten-motion-v3.py grade "$MANIFEST" "$NEW_PRIVATE_REPORT"
```

Manifest version 3, with relative evidence paths (no symlinks):

- `capsule`: the bounded raw `TFPAIR1` paired Lofoten capsule used by the
  original overlay. It must be the exact known 3,129,209-byte file
  (SHA-256 `8fe11358605b5c5dcedbbb870274c625d11d1e96af6c0194c47ac21f304f629c`).
  Its terrain samples, RGBA and archived static projection are verified
  separately. The static projection is **never** reused for motion.
- `native`: `trace` (untouched native `motion-frames.json`),
  `traceSHA256`, exact `revision` (40 lowercase hex from the approved release),
  `logs`, `logsSHA256` (native build/capture corroboration),
  physical `hardware` description including the measured Metal device
  name. Its PNG needs the direct sRGB tag.
- `browser`: analogous fields (plus `srgbEvidence` only when an
  untagged original PNG is used for color measurement), using the untouched
  `original-motion-trace.json` and its own `browser-evidence.jsonl`.
  The trace pins original `522c6550e0181cd64bef41434d4a724f6037a105`;
  the browser log must report the same Apple vendor/Metal renderer and
  enabled hardware WebGPU both before and after, with no blocked
  requests or browser runtime errors. Hardware notes and hashes document
  the operator's verification, not a signed attestation.
- `anchors`: four entries, exactly `[{"index":0},{"index":59},{"index":119},{"index":179}]`
  in order. Each can add `labels` for color comparison. No manually
  translated second copy of the capture manifests is needed: each manifest
  uses its renderer's native filenames and per-anchor digest links.

Each source trace keeps its own take ID. V3 checks all 180 expected
physics hold, camera poses, clocks, surfaces and cloud samples, then
registers both trace camera bases. It verifies the eight unchanged
same-drawable receipts and hashes the eight original-size PNGs. Neither a
PNG hash in an unsaved tick nor a 60 Hz simulation schedule proves a
saved continuous image sequence or actual FPS. Currently the browser
operator preserves the **four** anchor PNGs, not the motion movie.

## What the masks and scores establish

For each anchor, rasterize the actual admitted grid triangles at pixel
centers in the registered original camera as canonical pose, using the
original crop limits and shared camera-relative curvature. Independently
rasterize in the observed Metal camera, intersect the coverage, and erode
the common support by two Chebyshev pixels (including the viewport
border) to avoid ambiguous nearest-edge samples. A large measured
disagreement between the two projected footprints fails the gate. Return
the raw 0/1 mask and digest, counts before erosion, missing/border count,
and the exact PNG and receipt digest links. It starts writing results
only after all four registered poses and any supplied labels are checked.
Four different views do not
inherit the frozen footprint. The projection doesn't determine whether
there is opaque terrain, water, aircraft or cloud at that pixel.

Optional `anchors[i].labels` follows the first still verifier:
`method` (`renderer-components` or `separate-blinded-annotation`),
`evidence`, `evidenceSHA256`; separately `native` and `browser` with
`mask`, `maskSHA256` and matching source `pngSHA256`. The label map is
an 8-bit grayscale PNG: 0 unknown or occluded, 1 visible aircraft,
2 clear sky, 3 cloud, 4 direct paired land, 5 direct paired water.
Classify mixed edges and unresolved background as 0. Use independent
renderer component outputs or separate blinded annotations; a binary
geometry mask is **not** a visibility label map. In particular it cannot
label sky behind unsupported terrain, or infer the terrain through
volumetric cloud. Report class disagreement and unknowns separately
from display-linear RGB distances. Land/water are confined to the
eroded common mask; visible aircraft/sky/cloud use only separately
mutual labels. No whole-frame scores, no aggregate across anchors.

Numerical color distances are withheld if measured exposure differs
or the original sRGB transfer cannot be verified. A consistent PNG sRGB
chunk is direct evidence. Untagged original PNGs require the structured
same-context swatch and the actual anchor receipt described in
[PNG color evidence](PNG-COLOR-EVIDENCE.md). A written assertion or a
profile/gamma guess cannot admit the file. A geometry check does not
imply matching optical bytes, good cloud history or continuity between
anchor images. Timing measurements are another same-hardware run,
never derived from file counts or render-tick labels.

## Dot-only geometry rehearsal

```sh
python3 native/scripts/compare-lofoten-motion-v3.py geometry \
  "$CAPSULE" "$FOUR_PORTABLE_POSES_JSONL" "$NEW_PRIVATE_MASK_FOLDER"
```

Use four ordered rows with `index`, `eye`, `forward`, `up`, and `fov`;
it validates the expected original formation geometry and the exact
capsule. This lane outputs geometry only and never uses a frame image.
On the actual masked pilot and the compiled Swift held-camera pose
outputs, the results were:

| Tick | Canonical raster support | After 2 px margin | Unsupported or margin |
| ---: | ---: | ---: | ---: |
| 0 | 1,937,768 | 1,924,902 | 675,098 |
| 59 | 1,948,087 | 1,935,194 | 664,806 |
| 119 | 1,951,871 | 1,939,042 | 660,958 |
| 179 | 1,965,128 | 1,952,288 | 647,712 |

The real grader uses both actual poses and the measured common clip
bounds; the counts above are a reproducible planning check, **not**
paired color, GPU evidence or visible coverage.
