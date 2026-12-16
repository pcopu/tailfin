# Three-second Lofoten camera and weather control

This is a staged evidence contract, not a recording command, visual
verdict or throughput benchmark. Admit a genuine pair using the
[locked Lofoten still comparison](VISUAL-COMPARISON.md) first. This cut
isolates camera movement, sunlit clouds and temporal history from
flight dynamics and streaming. A matched moving-aircraft and
multi-location flight is still necessary.

## Preregister the cut

- Use only the pinned original `examples/lofoten.json` pointer track:
  eased +82/−30 px orbit and −80 wheel total over 180 frames at 60 Hz.
  Apply it to the admitted Golden Cumulus shared frame, not the stock
  Atlas departure, clear-sky or time cues. Describe it as “original
  Lofoten camera track on locked Golden Cumulus,” not the stock video.
- Same admitted private original A350 and native decode, -180° yaw,
  original exterior materials, rig, target and fixed position
  (0, 6000, 0). No throttle, physics tick, autofocus, resize, LOD
  switching, terrain refinement or rebase. Use the exact private
  masked 257×257 paired mesh/texture, no expanded procedural offshore
  geometry or provider fallback. Unknown scenery remains unknown.
- Shot 7, 32° base lens, yaw/pitch offsets 0, zoom 1 before the track.
  The drawable and actual HDR scene buffers each must be 2000×1300
  at High and use the display normalization confirmed by the still
  pair. Keep the same material/output factors for the whole take.
- Golden Cumulus coverage 0.51, sun 14°/238°. Restore the original
  geography and six clamped weather-only settle steps. Then eight
  zero-delta history draws, with no clock or weather change. Start
  each renderer from scratch. For each numbered frame apply its
  pointer event, advance only camera and atmosphere by 1/60 s,
  render once, wait for GPU completion, record the output. No extra
  resets, extra draws or Flight Stage ticks that move the plane.
  Expected weather drift is +20/−14 m/s from the settled offset.
- Anchor indices **0, 59, 119, 179** record elapsed **1/60, 1, 2, 3 s**
  following advancement; not leading video timestamps. FOV:
  **31.984272°, 31.069875°, 30.166785°, 29.304348°**. Preserve the
  complete clip for flicker and one-frame defects. The four anchors
  alone are not continuous review.

Portable evidence, using the exact private masked local pilot:

```sh
node native/scripts/compare-lofoten-motion.mjs plan "$TAILFIN_METAL" "$WORLD_WATER" \
  "$DECODED_A350" "$ORIGINAL_A350" > "$PRIVATE_CONTRACT"
```

The actual pinned original director's pointer generation is compared
to the native `--showcase-plan` CLI for all 180 ticks. The CLI also
admits the exact local paired terrain and classified water inputs.
With both model paths, the tool pins the actual original compressed and
native decoded model bytes, then calls native read-only
`--check-framed-capture` with the exact material, color, bloom, original
phase and High drawable options. It checks the sampled pair and camera
target again and refuses a dry check that creates an album. The result
contains real start-input admission and expected camera/phase only,
`rendered:false`. Omitting both model paths runs schedule/terrain only.
Missing source or local data causes failure, not a substitute fixture.

## Future private capture, authorized hardware only

Use the native motion entry on a separately authorized Apple Silicon
Mac from an exact release build. It reuses the locked HDR renderer
and the loaded local pair, not the showroom, desktop, video encoder
or simulated pixels. Launching the normal application or the
standalone one-shot is unchanged. Use the same already-admitted
local Flyby, exact preferred unpainted A350 decode and Alpha-classified
world, with all original-color and material factors locked. This is a different command from the
zero-time still; it does not overwrite an album.

```sh
FLYBY=$(git show 522c6550e0181cd64bef41434d4a724f6037a105:docs/sharing.md |
  grep '^tf:version=1;lat=67.98178;')
# Native portable read-only check. PLAN is the stock examples/lofoten.json.
"$TAILFIN_METAL" --check-framed-motion "$PLAN" anchors --framed-flyby "$FLYBY" \
  --world-surface "$WORLD_WATER" --airframe "$DECODED_A350" \
  --airframe-rig enabled --airframe-optics experimental --renderer experimental-hdr \
  --album "$NEW_PRIVATE_ALBUM" --ocean-surface experimental --cloud-phase original-flyby \
  --output-transform original-browser --capture-drawable 2000x1300 \
  --airbus-exterior-optics experimental --airbus-self-shadow experimental \
  --source-bloom original-browser --terrain-aerial original-browser
```

Only on the admitted GPU host, replace the first flag with
`--capture-framed-motion`; keep the rest identical. Use `anchors`
first (all 180 GPU ticks, exactly four PNGs); `all` requests and
requires 180 lossless originals. The app validates physical scene
buffers, bounds the one-at-a-time PNG readback/write and refuses
fallback. It checks that the destination can preserve a 6 GiB free-space
floor plus a 1 MiB ledger allowance and its output budget (48 MB for
anchors or 2 GiB for all); measured photo bytes are admitted before each
private save. Nothing is cleaned or overwritten. Framed motion uses 8 completed warmup draws
and 180 completed timed draws. The same-drawable anchor receipts
include the actual HDR/cloud graph dimensions, sample, history
validity, packed wind and readback SHA, never an expected sample
substituted for GPU completion. A successful loop writes an ordered
`motion-frames.json` atomically; individual partial photos without
it do not establish a completed loop. The anchor-only result
explicitly says `completePNGSequence:false`. Neither mode establishes
real-time device FPS. Dot can check inputs and plan, but can neither
produce nor certify Metal pixels.

Use the distinct held-body original browser adapter (not the
one-shot capture or stock recorder) with the same tick order.
Stock browser recording advances physics before the cut, can issue
a second draw after advancing and needs a full map/archive. Four
separate frozen launches cannot serve as three-second anchors:
they reset the camera, weather and temporal history each time.
Do not contact a provider, publish the inputs or use another
computer without authorization.

Log the actual pose, render, time, phase and input on each tick.
Project the finite paired mesh independently against **that frame's**
camera before computing its shared geometric support mask. The
frozen still mask is not valid across changing poses. Keep all mask
digests, preserve raw 2,600,000-byte binary masks at the four
anchors. Per-component measurements must further intersect with
independent visible-component labels from both renderers. The support
mask alone cannot certify geometry visibility, transparency,
occlusion or silhouette alignment.

For the four saved anchors from the native and original-browser
operators, use the [V3 registered anchors](VISUAL-MOTION-V3.md)
check. It binds the unchanged renderer receipts and computes common
geometry independently, without asking either renderer to invent a
mask hash. The earlier V2 full-sequence contract below is not a
shortcut for grading the four anchors.

```sh
node native/scripts/compare-lofoten-motion.mjs admit "$PRIVATE_TRACE_MANIFEST"
```

This paired admission contract still requires the independent
common-mask witness and both timed renderer captures. Native
`motion-frames.json` is raw same-drawable evidence, **not** itself
a ready V2 paired manifest, and omits mask digests rather than
guessing them. Keep the standalone native result and receipts
unchanged. Enter relative local filenames,
not symbolic links. Preserve all 180 original PNGs per renderer (prepare
local storage for 360 large images) rather than a GIF, an interpolated
clip or four unrelated files. The trace's times are post-step output
cadence; neither file timestamps nor 60 Hz is proof of device FPS.
Use the ordered image sequences for synchronized review. If a local
preview encoder is used, treat the preview as playback only; preserve
the unaltered originals. The version 2 manifest contains:
- `version:2` and `native`/`browser`, each with `trace`,
  `traceSHA256`, `hardwareLog`, `hardwareLogSHA256`. Preserve actual
  build, GPU-device, capture-path and no-fallback evidence in the
  logs; hash checks do not certify a manual attestation.
- Each trace includes `version:2`, a unique capture `takeID`, exact lowercase 40-hex `revision`,
  `renderer:"Metal"` or `"WebGPU"`, `rawModelSHA256`, `quality:"high"`,
  `drawable:[2000,1300]`, `hdrScene:[2000,1300]`, `fps:60`,
  `displayEncoding:"sRGB"`, `hardwareAttested:true`, `cacheFallback:false`,
  `weather:"golden-cumulus"`, `coverage:0.51`, `sun:[14,238]`,
  `flightHeld:true`, `constantGrid:true`, `elapsedAtStart:0`,
  `zeroDeltaWarmupDraws:8`, `terrain` identical to the portable contract,
  and `frames` with all 180 completed drawable rows.
- A frame carries `index`, `time`, `weatherAdvances` (count since elapsed
  zero), `gpuCompleted:true`, `fallback:false`, `inputSHA256` (match
  `gridSHA256` from plan, but compute from observed actual sampled pair
  and geometry, not the intended inputs), `projectedMaskPoseIndex`,
  `poseMaskSHA256`, `eye`, `forward`, `up`, `fov`,
  `aircraftPosition`, `orbit:[yaw,pitch,zoom]`, `wind` and `hero`.
  Each frame also carries its relative original `png` path and `pngSHA256`;
  all are checked at full dimensions. At each anchor add a relative
  `anchorMask`, plus `anchorReceipt` and `anchorReceiptSHA256` for the
  actual renderer's same-drawable JSON. The native and browser retain
  their existing renderer-specific still receipt fields, including
  live GPU/transfer/physical-raster evidence; native must record the same
  observed exterior, shadow and bloom options as the dry start.
  The native receipt retains `cloudPhase` as **initial** launch phase
  and the original uses its actual per-frame elapsed and current wind
  in `elapsedSeconds` and `restoredWindOffset`. Both must include
  `motion:{takeID,index,time,weatherAdvances,inputSHA256,poseMaskSHA256,
  fallback,hdrScene,displayEncoding,wind,hero}`. This metadata is from
  that actual encode, not a copy of the plan. A dropped tick, mismatched
  phase/raster/camera, fallback or reused anchor PNG/mask/receipt fails
  admission. True hardware/capture provenance and sRGB transfer still
  require independent corroboration from the logs/PNG metadata.

## Review

Watch both uninterrupted original-size clips at equal cadence, then
scrub the four anchors **and** any bad frame. Record frame indices and
component for discrepancies: A350 material shimmer and silhouette
pops, coast/mountain geometry switching, cloud motion versus flicker
or ghosts, and light/color shifts with the changing lens. Flag any
newly exposed unsupported background as outside geographic scope
rather than a terrain-score penalty. Do not hand-align or retime
images to hide a discrepancy. No aggregate whole-frame score and
no implied speed result: measure performance separately with matched
hardware, renderer settings, steady-state timing and declared warmup.
