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
node native/scripts/compare-lofoten-motion.mjs plan "$TAILFIN_METAL" "$WORLD_WATER" > "$PRIVATE_CONTRACT"
```

The actual pinned original director's pointer generation is compared
to the native `--showcase-plan` CLI for all 180 ticks. The CLI also
admits the exact local paired terrain and classified water inputs.
The result contains expected camera/phase values, `rendered:false`.
Missing source or local data causes failure, not a substitute fixture.

## Future private capture, authorized hardware only

The native one-shot and paired original overlay **do not yet expose
this timed, camera-only loop**. Add bounded wrappers reusing the
actual renderers/inputs and record at their completed drawable; never
animate an existing PNG to fill this gap. The stock browser recorder
moves the body before starting the cut and needs a full map/archive,
so do not substitute its warmup/provider flow. Its original source,
rights, hardware WebGPU, provenance and private loopback controls
still apply. Do not contact a provider, publish the inputs or use
another computer without the needed authorization.

Log the actual pose, render, time, phase and input on each tick.
Project the finite paired mesh independently against **that frame's**
camera before computing its shared geometric support mask. The
frozen still mask is not valid across changing poses. Keep all mask
digests, preserve raw 2,600,000-byte binary masks at the four
anchors. Per-component measurements must further intersect with
independent visible-component labels from both renderers. The support
mask alone cannot certify geometry visibility, transparency,
occlusion or silhouette alignment.

```sh
node native/scripts/compare-lofoten-motion.mjs admit "$PRIVATE_TRACE_MANIFEST"
```

The manifest lives in a private folder. Enter relative local filenames,
not symbolic links. It contains:
- `version:1` and `native`/`browser`, each with `trace`,
  `traceSHA256`, `hardwareLog`, `hardwareLogSHA256`. Preserve actual
  build, GPU-device, capture-path and no-fallback evidence in the
  logs; hash checks do not certify a manual attestation.
- Each trace includes `version:1`, exact lowercase 40-hex `revision`,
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
  At each anchor also provide `anchorPNG`, `anchorPNGSHA256`,
  and `anchorMask` for the original-size PNG and raw binary mask.
  A dropped tick, mismatched camera, fallback or reused anchor
  frame/mask fails admission. True hardware and sRGB capture provenance
  still require operator corroboration from the logs/PNG metadata.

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
