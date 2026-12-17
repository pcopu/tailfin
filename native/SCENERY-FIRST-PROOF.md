# Lofoten scenery-first verification

The comparison is about scenery. A native frame already shows Lofoten
mountains, dark fjord water and sunlit cloud, but also an obvious finite
terrain edge and blurry mountain textures. The earlier plane-framed
camera looks entirely below the actual Earth limb. The pale area beyond
its local terrain does **not** demonstrate matched sky. Those genuine
Metal frames are diagnostic, not original/native pairs.

## First pass: three frozen views, one shared terrain asset

Run on Dot from this checkout. Supply the actual 3,129,209-byte paired
local capsule. The two original source files are verified against their
exact fixture hashes. No model, network, pixels or provider key needed.

```sh
python3 native/scripts/plan-lofoten-scenery.py "$PRIVATE_TFPAIR1" \
  examples/lofoten.json docs/sharing.md --exact-footprint > "$PRIVATE_PLAN"
```

The plan selects three controlled cameras in the same fixed local
east/up/south metre basis. It borrows only original weather/lighting,
not the original flight trajectory or stock provider. Each arm uses the
same actual 2000 × 1300 scene and drawable, vertical FOV, camera eye
and orthonormal forward/up vectors. A deterministic source grid,
classified water alpha, RGB texels and elevation streams are pinned by
SHA-256. It does not require a GLB.

| Take | Original weather / sun | Look for |
| --- | --- | --- |
| ridge-light | Sky Clear, 24° elevation / 254° azimuth | Mountain silhouettes, close rock texture, ridge separation, leading vs shaded slopes. |
| inlet-shore | Sky Clear, 24° / 254° | Shoreline shape, water level and roughness, land/sea transition, cliff detail. |
| golden-sky | Golden Cumulus, 14° / 238° | Blue gradient and cloud volume/lighting above the geometry, then how they meet the horizon and scenery. |

Coarse 320 × 208 CPU planning samples of the pinned local mesh found
32,823 direct land rays for ridge-light; 23,068 directly classified
water and 22,218 direct land rays for inlet-shore; and 28,940 rays
above the spherical sea-level limb with no local hit for golden-sky.
These categories do **not** determine rendered visibility. A ray with
no local hit above a mathematical limb could still see a distant ridge
outside the paired pack. The same sample found, respectively, 12,538,
12,196 and 12,635 no-local-hit rays **below** the limb. Don't fill those
with presumed sky. The exact raster option projects the full local
mesh and applies the V3 two-pixel edge margin. Direct geometric support
was 1,579,943; 2,007,452; and 965,479 of 2,600,000 pixels, respectively.
This includes potentially occluded ground and excludes a legitimate sky
background, so the remainder is not a visible gap count. Its digest is
planning evidence, not a GPU object/water/cloud label output.

## Real pair required for each take

The optional, separately authorized capture runners still need scene
camera admission. Existing `--capture-framed-once`,
`--capture-framed-motion` and the private original overlay require an
exact aircraft/exterior and old Flyby camera, not these poses. Their
existing verifiers must not be bypassed or reused as scenery proof.
In addition, native `FramedCapture.prepare` currently requires Golden
Cumulus for the original display factor and refuses the original Flyby
cloud phase for Sky Clear. A new controlled scene path must pair the
actual Sky Clear optical/tonemapping values; don't force a Golden launch
but relabel it. Normal app and stock original recorder are unaffected.

Use these checkpoints before claiming a pair on either platform:

1. **Same inputs.** Both capture runners consume the identical hashed
   plan, named shot, original terrain/density inputs, explicit raster
   and asset set. Record actual active geometry, imagery resolution and
   colors, classified coastline inputs and applied material versions.
   If using a higher-resolution imagery raster, require the exact same
   admitted sampled bytes in both arms, or label the output an unscored
   texture-source comparison. No procedural extension, extrapolated
   background, streamed LOD changes, rebase, injected placeholder or
   release fallback. Provider/worldwide coverage is a different task.
2. **Same camera and time.** Lock the planned position, unit basis, FOV,
   near/far and time before any render. Capture after eight identical dry
   fixed-time history draws and one evidence draw, never a recorder
   redraw. Disable temporal weather advancement. Bind actual weather,
   sun vector, cloud config, atmospheric distance/height, per-frame
   cloud history/jitter, sky output and exposure to the completed draw.
   For Golden, use original geographic hero and six clamped original
   weather-only settle steps before history warmup; never derive phase
   from the relocated camera. Sample the same actual camera and fixed
   original virtual weather-anchor point in both arms even when aircraft
   geometry is omitted. Clear must positively confirm cloud
   density and cirrus disabled, not merely a name.
3. **Aircraft excluded, not foreground acceptance.** Prefer scene-only
   captures that turn off aircraft color, depth and shadow in **both**
   renderers. Camera, atmosphere, auto-exposure and other scenery
   inputs must not change when the plane is hidden. If it remains
   visible, use separate source-issued or blinded aircraft/shadow/occluder
   labels. Exclude the **union** of its labeled pixels in both frames
   (and uncertain shadow/reflection pixels); never inpaint. If its
   shadow, light or occlusion isn't accounted for, mark those areas
   ineligible. No airframe fidelity gate or score.
4. **Same raster and actual completed draw.** Record each unchanged
   PNG hash, exact source revision, physical GPU/backend, actual
   color/depth/drawable, relevant cloud target sizes and observed
   applied flags. Require renderer completion, not loop count, a
   stale screenshot or software fallback. Tag sRGB or produce the
   verified [same-context color
   witness](PNG-COLOR-EVIDENCE.md); do not white-balance or change
   tone/exposure after capture.
5. **Independent visibility and joint support.** Use both measured
   poses to derive the eroded dual footprint as in [V3](VISUAL-MOTION-V3.md).
   Annotate each frame independently for known direct terrain, classified
   water, cloud and clear sky. Exclude mixed/occluded edges and unknown
   pixels on both sides. A genuine above-horizon sky/cloud view and
   known visibility are required for sky scoring; a terrain polygon's
   absence is never sky labeling evidence. Report disagreements and
   excluded share first. No cross-render metric in an unpaired region.
6. **Separate results.** Review full-resolution untouched left/right
   panes for each named shot, then congruent unresized crops of ridge
   contrast, coastline and sky/cloud. Compare color only within mutual
   registered class support. Matching issued masks/poses alone does not
   demonstrate good optical pixels. Record any hard boundary, coastline
   crossing, missing texture or cloud breakup even if a crop earns low
   RGB error. Report a still pass only for the exact known local inputs.
   Motion shimmer and hardware FPS are separate measured runs.

When the wider local surface is genuinely renderer-admitted on both
sides, rerun the same three poses with a new declared input pin and an
independent geometry mask for each tier. Do not retroactively increase
coverage of this bounded pilot from CPU source availability. A
non-Lofoten terrain case and holdout sky/weather case are needed before
claiming broad scenery parity.

## Measured controlled inlet baseline

On Apple M2, Metal `ef4bbd9` and the independently built WebGPU adapter
`242b4a4d` completed their actual locked 2000 × 1300 inlet shots with the
same 257² inputs, 38° lens, clear weather, 24°/254° sun, eight warmups, zero
time, exposure 1, original output transform and bloom. Only the native
`daylightSky` factor was active. Both renderer receipts and output transfers
were admitted, including all 3,072 untagged browser swatch codes. This is
not a comparison against the original global provider.

Shared eroded local geometry covers **2,007,452 of 2,600,000 pixels**. Two
separately blinded annotators identified high-confidence interior regions.
The following errors apply only to the intersection, not the whole render:

| Interior sample | Known in both | Mean linear RGB absolute error | p95 absolute | Mean linear luminance (Metal / WebGPU) |
|---|---:|---:|---:|---:|
| Land | 114,189 | 0.03257 | 0.07435 | 0.02598 / 0.06159 |
| Water | 244,604 | 0.02391 | 0.04462 | 0.01792 / 0.04041 |

Unlabeled pixels remain unknown. The comparator distinguishes one-sided
annotation from opposite known classes. This still is **not visually matched**:
native hills are too dark and faceted, with a smoother, darker inlet. Both
views show the finite data boundary. Sky is not certified at this camera.
Keep original provider coverage, cloud shots, gameplay and performance open.

## Isolated inlet optics series

The frozen comparison adapter supplies bank distance zero and unit trust
inside its 22 km square. This is **not** a surveyed coastline or a global
provider property. Keep the same approved camera, pair, fresh process, eight
zero-time warmups and same-drawable shutter for each row. Use
`--source-daylight-sky original-browser` for every row. Each extra switch
below takes `original-browser` as its value.

| Shutter | Extra switches | Expected scope |
|---|---|---|
| Control | none | Replicate the recorded M2 baseline first. |
| Atmosphere | `--terrain-aerial` | Source extinction and inscatter on land and water. |
| Water | `--paired-water-optics` | Mapped depth, shallow scatter and breakers. No change to the water vote. |
| Land | `--terrain-land-light` | Macro normal and source illumination on eligible dry land at least 38 m high. |
| Combined | All three | Check actual composition only after the isolated exposures. |

Give each independent shutter a fresh folder and retain the evidence even
if the series stops early. The comparator requires the verified browser
release for the new water and inlet light arms. Declare each actual factor
in `shaderFactors` (`daylightSky`, `terrainAerial`, `pairedWaterOptics`,
`terrainLandLighting`, as applicable). Never combine the optical treatment
with a different input, cut, shore survey or added terrain. Do not use
color differences as masks. Revalidate the registered class interiors
before comparing errors, report regressions as well as gains and keep
defaults unchanged until the remaining views, weather and motion pass.

### M2 five-shutter result

One release binary at `45345b5a1901030c11c3eb8b1a74dd1991bb65d0`
rendered these five fresh shutters in the prescribed order. The WebGPU
reference did not change. The control reproduced the previous PNG byte
for byte. All 9,136 shared in-frustum grid knots projected within
0.000087 px of one another across the two cameras. This checks framing,
not shaded visibility. The native-only reviewer independently reconfirmed
the six prior interior rectangles for every treatment before measurement.

| Shutter | Land MAE / p95 | Water MAE / p95 | Land Y bias | Water Y bias |
|---|---:|---:|---:|---:|
| Control | 0.032566 / 0.074352 | 0.023906 / 0.044619 | −57.82% | −55.66% |
| Atmosphere | 0.027174 / 0.069953 | 0.018954 / 0.035270 | −50.82% | −47.33% |
| Water | 0.032566 / 0.074352 | 0.005231 / 0.012654 | −57.82% | −8.68% |
| Land | 0.006089 / 0.015281 | 0.023906 / 0.044619 | −6.54% | −55.66% |
| Combined | 0.000078 / 0.000000 | 0.000089 / 0.000882 | +0.12% | +0.26% |

MAE and p95 are pointwise absolute linear channel differences. Bias is the
ratio of means of linear luminance minus one. On the **same 114,189 land
and 244,604 water pixels** the water treatment changed no observed land;
the land treatment changed no observed water. Combined improved per-pixel
RGB MAE everywhere in those interiors against control. The tiny positive
brightness bias is real; a zero land p95 is not zero error in the tails.

**Reject promotion.** Outside those samples the combined view has a
conspicuous jagged dark band near the waterline. Test the restricted
38 m / alpha lighting switch separately from the controlled adapter's
mapped water vote. Keep the current combined frame as the next control.
Do not extend the interior labels into that transition. Recheck the
unscaled strip x=[105,985), y=[610,955) visually and independently
reconfirm the old class interiors; the strip is a diagnostic, not a new
score mask. No sky, motion, global-provider or other-camera pass here.

Private evidence pins (SHA-256; no imagery or local paths distributed):

- WebGPU: `9cfa6ada9aa4249f1ec97316ae2fff805680df165a3b0c77b4b40aceca54c191`.
- M2 binary: `f2b6d5a1ac0f2ed77d539e75af91364b7911ca65de62f2b5a97a7fb64ccf1edd`.
- Control: `02b864d355c69a389fc87d95225d3725a8924c5ef6f6b56b78090a7602cf9009`.
- Combined: `65d66e18a5bb2403a94394f16215162aa393075d8f6750f0d74f04c902296636`.
- Five-arm archive: `cd83e4a13a6453cce91ce4590cb2d9bc39c74a5f6e6ce4cf840d09b5a15fb6f6`.

### Diagnose the rejected shoreline, not a different picture

Use the retained combined recipe above as the control, then repeat it
with exactly one additional `--inlet-transition` option. The option is
invalid on the other cameras or without all four combined factors. No
new photograph, geometry, provider flag, exposure change or screen-space
feather is involved.

| Value | Only differences from that control |
|---|---|
| `continuous-land` | Shade the same base material under the shoreline as on the hills, before water mixing. Preserve the old water vote. |
| `grid-vote` | Preserve the elevated-only selector and apply the adapter's continuous alpha complement, source marine / inland split, sampled height and macro slope; keep the old optical inputs. |
| `composed` | Both changes together. Check for interactions at the edge. |
| `receiver` | As composed, plus the original receiver's sharpened albedo, non-mipped ring centre, sampled height and eight-tap direct terrain sunlight. |

Each treatment must report `inletTransition` in `shaderFactors`, its actual
arm and three independent booleans, plus matching land coverage and
water-classification receipts. If the base control cannot repeat, stop.
All changes are limited to the locked inlet's interior. In particular,
an alpha value of one means "not voted water" *in the diagnostic*,
not trustworthy dry land for a stock global provider. The independently
sourced 1024² measured shore mask is not used by any of these arms.

### M2 transition result

On Apple M2, `1e0f4c3` reran the exact combined control from `45345b5`
**bit for bit** and rendered four distinct alternatives from one binary.
All five captures have separate successful same-drawable and build
records. The original WebGPU image, input hashes, camera, sun, lens,
exposure, source masks and all 2,007,452 eroded geometry centers stayed
fixed. A native-only observer reconfirmed the six native rectangles on
every arm without seeing the browser image or its labels.

The serrated dark band visible in the prior control persists under
`grid-vote` alone. It disappears with continuous base shading; adding
the original water vote and receiver brings the boundary even closer.
The original error was a hard material switch before mixing, not a
missing geographic tile. Do **not** use this to hide the separate
distant coverage cutoff.

| Arm | Strip pixels with any channel >2 codes off | Strip exact RGB triples | Blinded water linear RGB MAE |
|---|---:|---:|---:|
| Retained combined | 47,179 | 216,619 | 0.0000886241 |
| Continuous land | 8,041 | 249,514 | 0.0000886251 |
| Grid vote | 47,072 | 216,620 | 0.0000886241 |
| Composed | 0 | 267,844 | 0.0000886251 |
| Receiver | 0 | 273,228 | 0.0000572300 |

The first two columns describe the previously fixed **diagnostic**
880 × 345 strip, unscaled, comparing RGB8 directly at identical
coordinates. The two-code cut is a descriptive statistic, not a tolerance
or an expansion of the class masks. The third column measures all
244,604 previously admitted water centers in linear sRGB. Receiver
reduces that error another 35.42%: 16,141 centers improved, 41 worsened,
and the rest were unchanged. Mean water luminance bias remains +0.133%.
All 114,189 admitted land centers are bit-identical to the prior control,
not necessarily to the browser. Keep receiver as the best **finite
inlet candidate**, not a new default or a whole-scene pass.

- Binary SHA-256: `561ae6f2136ec62ba751ad0a347864a368862084eba362db4e0641ff828c4730`.
- Receiver PNG: `ef0611652b7584f79a75e1ac0c86dae04a349b73829b95c0a21d7bc63b443d7a`.
- Five-arm archive: `f14efe0b6b818dda3ec79e3707dea6f601d65e4cd44c4940a82f7daccf9ecc0b`.

### Independent held views

Before viewing the corresponding native outputs, freeze the WebGPU
observations for three different cameras. Each used the original
`242b4a4d` build, an isolated Chrome session, independent standard SDR
swatches and the same local capsule. No aircraft. Compare native daylight
controls first; do not extrapolate the inlet shader selection to any of them.

| Shot | Exposure | Additional isolated comparison | Original PNG SHA-256 |
|---|---:|---|---|
| Ridge light | 1 | Aerial plus elevated land lighting | `0f22a1aa655f700877918a411472ee9d8cc301e6974726190761ba7f5fe893ce` |
| Golden sky | 1.0054 | Aerial only | `bdebb83df753ccec42406043c5fe5cc42db76dc9db862f62ed903de19a0cc920` |
| Upward daylight | 1.00027 | None; geometric absence of terrain alone cannot label clouds | `f610ba5214f218a1ae3d27a619d463dcf3f73e91de9668ae668867578ff88d25` |

WebGPU-only observation manifest SHA-256:
`6892485227676b90a474605378c7b622423973e54c74cbe8d17b1ebf65eb9919`.
Keep the corresponding native observer blind and intersect only after
both label records are locked. Unknown pixels are not mismatches or
matches. The Golden reference itself visibly ends at the finite terrain
extent; passing a local control would not prove original world coverage.

### M2 held-view control observations

The first staging run compiled the release but the capture operator
mistook a receipt filename for a shot name. No scene was drawn. The
corrected operator reverified the untouched tree, all three release
products, toolchain, original failure record and input files before
using that **same binary** in a fresh output directory. All five
shutters then passed independent physical build, same-drawable, PNG,
exposure and camera checks. The verified original sessions and masks are
the ones sealed above.

| Held camera and arm | Admitted common sample | Mean linear RGB error | p95 |
|---|---:|---:|---:|
| Ridge daylight | 129,672 land | 0.02590801 | 0.07574110 |
| Ridge + aerial + elevated land light | same | 0.00005865 | 0 |
| Ridge daylight | 4,756 water | 0.02453819 | 0.03475125 |
| Ridge + aerial + elevated land light | same | 0.01997157 | 0.03293713 |
| Golden daylight | 26,312 water | 0.01802138 | 0.04813201 |
| Golden + aerial | same | 0.01597654 | 0.05602774 |
| Upward daylight | 26,136 clear sky | 0.00004123 | 0 |

The ridge light adjustment transfers to the labeled hills (99.77%
lower mean error) but leaves a visible strip at the water and reduces
the held water error only 18.61%. On Golden water, aerial perspective
alone lowers the mean 11.35% but **raises p95 16.4%**. Golden land
interior rectangles do not overlap between observers. Of the two
lower shots, only 1,579,943 and 965,479 geometry centers respectively
survive the common-support test, and neither lower sky is geometrically
certified. The substantial Golden cloud bank is a visual comparison,
not a cloud-class score. All 2,600,000 upward rays exclude terrain;
only 26,136 pixels have joint clear-sky labels and none has a joint
cloud label. Neither missing labels nor p95 of zero means identical
screens. The finite cutoff and missing global provider data persist.
The next experiment repeats the exact lit ridge and aerial Golden
controls before applying the identical receiver to each.

Evidence pins (SHA-256; `1e0f4c3`, M2, 2000 × 1300, same camera position,
sun, exposure and local pair per shot):

- Release binary: `389dd8be4d9e4c054d465c4023a92c76f3a9c768008bf50321f55ed6d0343a1b`.
- Initial preflight record: `46d0df895bbda207243bf5e3733246aafb6ae541a5564b9aafafc6670d123fcc`.
- Native archive: `2fd7cd37d416f586c3861eba4f757ad21f3d9aae14310b7f070b42084ce387a2`.
- Lit ridge PNG: `f1caa701a0e922cc29184699f48076a97ae8e94e5dbc12f7e77e71b7723569bf`.
- Golden aerial PNG: `6d99633a98450d2d54c0f1aec745802fbcecfb4669260252f01ee61867ac9db1`.
- Upward PNG: `ce861af71eb0c7dbd1aa257977ef6435292fd21b6b862e5d63f95ffbe9b072e1`.

### Carry the receiver to the held geography, not the product

Use the same source math on the **same** 257² mesh under the two other
predefined downward-facing cameras. Only `ridge-light` and `golden-sky`
admit this isolated camera experiment. Supply the following as one exact
combination:

```sh
--source-daylight-sky original-browser --terrain-aerial original-browser \
--terrain-land-light original-browser --paired-water-optics original-browser \
--held-surface receiver
```

The final argument is distinct from the inlet A/B: it cannot select an
individual subfactor or any other combination. Use
`["daylightSky","terrainAerial","terrainLandLighting","pairedWaterOptics","heldSurface"]`
as the declared factors. Require the verified prebuilt browser reference,
the actual 257-square sRGB surface, HDR color, matching aerial and
continuous-land receipts, and the new `finite-held-adapter-optics` and
`finite-held-surface-transition` witnesses. Reject added spatial inputs,
a fine mesh, any old inlet treatment, or the upward-only shot. The
renderer uses the very same shader defines as the inlet receiver. No
new scene-specific weights, colors, thresholds or exposure changes.

Portable CLI admission: all five prior inlet recipes and both positive
holdout plans passed; 20 incomplete or mixed cases refused. These are
**not** M2 receiver captures. Retain exact new controls and compare
against the independently sealed reference masks before drawing
conclusions about transfer. No default or live flight path changes.

### M2 receiver transfer result

All four 2000 × 1300 captures on one M2 build of `6af0e95` passed
their input, generated shader, same-drawable and raster checks. The two
controls repeated their `1e0f4c3` PNG and unfiltered scanlines exactly.
The native-only observer confirmed the prior boxes and supplied additional
conservative boxes for **both** the control and its treatment, still blind
to all browser labels. The original annotations remained sealed. Thus the
sample counts below differ from the earlier table. Compare **within a row**
only. Lower-camera sky is still not admitted.

| Shared interior | Pixels | Control MAE → receiver MAE | Control p95 → receiver p95 | Better / worse |
|---|---:|---:|---:|---:|
| Ridge land | 149,227 | 0.000066025 → 0.000066022 | 0 → 0 | 1 / 0 |
| Ridge water | 4,810 | 0.02003821 → 0.00020659 | 0.03280953 → 0.00224850 | 4,810 / 0 |
| Golden land | 4,855 | 0.02662997 → 0.00031079 | 0.07978465 → 0.00224850 | 4,854 / 1 |
| Golden water | 29,768 | 0.01578727 → 0.01935816 | 0.05394085 → 0.06518569 | 8,747 / 21,021 |

Mean absolute error here is computed in linear RGB. Ridge water
improves by 98.97% and Golden land by 98.83%. **Reject global promotion:**
Golden water error rises by 22.62%. Its mean linear luminance shifts
from 0.11430 to 0.12375, away from WebGPU's 0.10656. The glancing
bright patches are a concrete reason to isolate sunlight and reflection
terms next, not to darken all water or alter the expected colors. The
finite extent and stock-provider mismatch persist.

Evidence pins (SHA-256, separate private archive, no scene included):

- Release binary: `cfbdf3d777b0f64ea44290a40e80d64dbbd5c932f7f97bfa9b251015e26ff1a2`.
- Four-arm receipt archive: `dceacb9e764e0c9b6dedd771fdc588784c0c34db121fc9c62530013e3329513e`.
- Ridge receiver: `0de8ba2d4d50f8da5e49b214a8856c770d417a4e8d2b198f7ba28ff465cc65b5`.
- Golden receiver: `5e23b93c665cee08c2cb25f3a37bedb4b447416e0dc1c8599a767d9d5ace4c0b`.

### Isolate Golden cloud light

The original terrain shader clamps the cloud visibility to [0.24, 1],
multiplies by terrain visibility before illuminating land and water,
and samples the cloud field along the water's reflection ray. The
finite receiver currently samples terrain visibility but no cloud
caches, and uses the unoccluded water sky directly. This is a causal
hypothesis for the bright Golden receiver, not a reason to retint it.

Repeat the exact `6af0e95` Golden receiver first; require its PNG **and**
decoded scanline hashes above/below. Add exactly one switch to that
full recipe on `golden-sky` only:

| Additional option | Direct visibility | Three-band cloud reflection |
|---|---|---|
| none | terrain only | off |
| `--golden-cloud-light direct` | terrain × cloud | off |
| `--golden-cloud-light reflection` | terrain only | on |
| `--golden-cloud-light both` | terrain × cloud | on |

Control scanlines SHA-256: `32bd1ca5d74162f2271602120dbaa576de047f19e349e3a9c5d7563749193b5e`.
Require the same command's original, full-size 3D near/far fields and
light caches for each treatment; reject a missing resource, alternate
pipeline or wrong active binding. No default change. At identical
exposure, camera and geometry, reuse the registered common labels, not
cherry-picked new boxes. Compare mean and p95 on the 29,768 water and
4,855 land centers separately against receiver **and** retained aerial
control. A gain over receiver alone is not evidence of an overall gain.
The cloud bank and unpaired distance remain outside the quality score.

On Dot the portable debug build and Apple syntax parse succeeded, with
three positive dry recipes, exact retained receiver preflight and 33
negative invocations refused. The four emitted shader variants had
distinct bodies, non-overlapping receiver bindings and expected
lighting terms after preprocessing. These are **not** MSL compilation,
physical rendering or evidence of any visual improvement.

### M2 Golden direct-only result

One physical M2 build of `3e59857` produced verified same-drawable
receiver and direct-only PNGs. The receiver repeated the prior control
exactly. On the **same 29,768 independently labeled water interiors**:

| Finite Golden arm | Mean absolute linear RGB error | Native PNG digest prefix |
|---|---:|---|
| Older aerial-only control | 0.01578727 | Retained control |
| Receiver control | 0.01935816 | `5e23b93c` |
| Receiver + direct cloud sunlight | 0.01645207 | `1ec40670` |

The direct term lowered mean error **15.01% versus the receiver** but
is still **4.21% worse than the older aerial arm**. P95 stayed
0.06518569 versus the receiver; the cloud bank and sky
remain ungraded in this camera. Keep the direct option experimental.
The reflection branch built but produced no verified same-drawable receipt
in that session. The isolated MSL reflection fix at `8defd5e` and its
separate “both” arm still need a verified native same-case capture. No
stock provider, motion, or visual-parity result follows from these data.

### Matched original-repeat envelope

Calibrate repeat noise **before** evaluating subsequent candidates. First
pair: upward daylight and inlet shore. Keep the original PNG unmodified.
For each shot take exactly two more independent launches on the same
hardware, driver and Chrome release, using fresh profiles, the original
web build, the same input capsule and protocol, and the same script,
weather, time, warmup sequence and camera. A visually identical capture
is allowed; reusing its session, log or completion is not. Preserve
separate physical-GPU and standard SDR 3,072-code witnesses. No adjustment
to the Metal image, pose, masks or camera is permitted.

Add `browserRepeats` to a private manifest as a list of **two** complete
`browser` entries using independent relative evidence paths, run
`compare-scenery.py MANIFEST --measure-independent-labels`, and require
each additional entry to pass the same build, physical-GPU, pose, exposure,
transfer, PNG and output checks as the original. The comparator rejects
mixed refinement, photo or alternate shore inputs for this finite protocol.
The primary original is still the target for raw mean / p50 / p95
per-channel linear sRGB errors. Missing calibration is `null`, never zero.

On the joint independently labeled and geometrically admitted pixels
only, record the per-channel min and max observed sRGB8 codes across the
three WebGPU sessions. Report the fraction of pixels varying in at least
one channel, p95 and maximum channel spread in codes, and the fraction of
native pixels with **any** channel outside that envelope. Separately
report sensitivity to one more code on either side: two independent
nearest-code roundings have up to one code of combined uncertainty. The
latter is not an automatic pass criterion or a post-hoc rejection of
smaller differences. Three captures do not estimate all possible GPU
variation. These are descriptive controls of the local adapter, not
measurements of the stock worldwide provider or of temporal motion.
An empty intersection has no metric. This cannot rescue a visible defect.

### M2 original-repeat observation

All six independent WebGPU sessions passed the `e257709` calibration
protocol. Both additional inlet PNGs are byte-identical to the anchor.
The three upward PNGs differ: among 2,600,000 decoded pixels, 32,881
vary by exactly one code in at least one channel. No channel varies by
more than one. These are whole-frame **repeat** observations, not whole-
frame Metal comparisons.

| Independent common interior vs `1e0f4c3` | Pixels | WebGPU varying | Metal outside observed band | Metal outside band + 1 code |
|---|---:|---:|---:|---:|
| Upward clear sky | 26,136 | 227 | 2,379 | 0 |
| Inlet land, receiver | 114,189 | 0 | 14,621 | 15 |
| Inlet water, receiver | 244,604 | 0 | 26,430 | 0 |

Median linear absolute error and p95 observed repeat spread are zero in
each row. These do **not** imply equality. The strictly observed band,
one-code sensitivity report and acceptance decision remain separate.
No inherited tolerance applies to ridge, Golden, cloud, shore transition
or unseen scenes. The calibration did not change any reference image.

Private repeat archive SHA-256:

- Upward #2: `b957d68f4005b1346e20a2df191161040d82dd190861d0444a5b76221d0c28f6`.
- Upward #3: `3a3f661f1e4ed963cd2f8811ddb99bdf05282041f7bfbdec3a70de6f662be0d4`.
- Inlet #2: `87d5bdad7c92b495ee947472d3d21214158388f1842c13c78b01938172f3ee32`.
- Inlet #3: `429b4e00dd7676bf3b7917276cbb3143eac039507c5e88711f04656871cc670c`.

## Native camera entry

The private native diagnostic now accepts these exact poses without a GLB.
This does not change interactive Flight, Flyby, Album or the original side.
Use a new result directory per case. The usual physical Apple GPU and
bounded free-space checks apply; the dry check runs on Dot and writes nothing.

```sh
"$APP" --check-scenery-once "$PRIVATE_PLAN" inlet-shore "$WORLD" "$NEW_RESULT"
# Run only in the coordinated Apple test slot:
"$APP" --capture-scenery-once "$PRIVATE_PLAN" inlet-shore "$WORLD" "$NEW_RESULT"
```

Substitute `ridge-light` or `golden-sky` explicitly. Both commands require
the same exact classified Lofoten pair. They refuse a changed preset's
view, simulation time, near/far, drawable lock, source digests or other
name. All three use native HDR and the original ACES/sRGB output path
with bloom; Clear must actually skip clouds, Golden must present the
settled original field. The virtual weather anchor is not rendered.
The captured frame must have zero aircraft draws, terrain/depth at
2000 × 1300, eight completed fixed-time warmups and one evidence draw.
The output is only `scene.png` and `receipt.json`, published together
after completion, not a fake aircraft album entry. Normal interactive
flight state and old frozen-flight commands remain unchanged.

Omit optional factors to keep the default diagnostic control. For
separate same-build A/Bs, add exactly one of `--terrain-aerial original-browser`,
`--wet-terrain-sun original-browser` or `--terrain-photo-raster "$PHOTO"`.
Admission and runtime evidence are different; the dry check does not
verify an image and does not establish appearance parity or broad coverage.

### Finite six-tile outer ring

The scenery-only command also accepts `--terrain-outer "$OUTER"` for the
separately prepared, authorized z10 Mapzen/Sentinel-2 package. This option
is off by default and does not load a provider, alter the fine elevation or
RGBA, extend physics, or use the procedural ocean apron. The renderer first
draws the unchanged fine square. It draws the outer cells with measured
geometry and photo data at the exact welded edge, counts one same-command
draw, omits all 65,536 interior cells, and uses the same Earth curvature
and clipping. The 768 × 512 area-centered sRGB atlas is not sampled using
fine-grid UVs. The pair hashes, all eight payloads and 1,024 raw shared
height samples are rechecked; mismatches fail before output.

The synchronized receipt records the actual admitted outer mesh and color,
water and unknown payloads separately. A water material is allowed only for a
known exterior cell with a fully known four-texel classification footprint
and positive measured water fraction; an uncertain region shows observed
image color, not an assumed wet/dry material. The complete data cover
148,840 exterior triangles; 8,448 transition and 2,540 unknown cells are
explicitly ungraded. The six tiles cannot add an actual higher distant
skyline or perfectly blend materials at every seam. The northern/eastern
remaining source boundaries are unresolved. This opt-in is not part of the
existing registered core/stock comparison, and no Apple render is claimed
until a separate GPU-assigned capture is verified.

### Isolated finite macro-normal factor

For an independent same-binary inlet-shore or ridge-light A/B, add
`--terrain-normals original-browser` only on the treatment. The exact
257² raw DEM's endpoint-clamped one-cell gradients and normal Y floor
replace only the fine mesh's diffuse land normal. The vertices, camera,
curvature, shoreline/wet-sun inputs, geometric water slope, and coarse
ring are untouched. This can change obvious triangular shading without
making a smooth silhouette or claiming finer real terrain. The receipt
is emitted only if the exact scene height buffer is actually bound.
Use `python3 native/scripts/check-paired-terrain-normal.py` to reproduce
the portable equation check. Add `--height-stdin` and pipe the verified
raw 257² Float32 elevation layer from the paired capsule for the real
fixture. Neither test renders a pixel.

### Daylight sky factor

`--source-daylight-sky original-browser` selects the source visible daytime
sky on the *same* native HDR pass: Earth's altitude-dependent dip, the
horizon, sunward and antisolar bands, mid-sky to zenith falloff, forward
scatter and sun disc, and high cirrus sampling on the original noise/phase.
Terrain, water optics, cloud raymarch and PMREM keep their own sampling.
The day-only gate refuses a non-daylight input instead of substituting a
night sky or claiming moon/stars. The most informative pair is Golden sky
at the actual above-limb camera, not the prior downward-looking plane.

`node native/scripts/check-visible-sky.mjs` compares the production helper
to the executed pinned TSL with controlled repeat texture fetches and actual
clear/Golden palette and camera inputs. This is arithmetic and coordinate
proof, not a GPU image or the texture-sampler/half-float result. The GPU
receipt names the executed background, dip, visibility and cirrus strength.
Judge known visible sky separately; changes in uncovered below-limb
background are not scored as sky or counted as restored terrain.

### Measured interior ridge relief

For a separate `ridge-light` pair, add only
`--terrain-fine-geometry local-z11`. This reuses the already admitted sixteen
Mapzen Terrarium z11 files and the same 22 km footprint. Those decoded files
and every previous 257² height knot must match before draw; there is no
new provider or interpolation presented as new DEM. This is local z11
detail, not the original's z13 detail extent or a new data source.

The indexed 769² address grid (28.65 m pitch) refines only interior cells
with four original heights at least 38 m and no positive classified water,
where source texels contribute measurable relief. It reduces lift or cut
toward the 38 m floor, stitches edges back to the original raster, and
keeps the old coastal scalar, imagery, water classification, weather, and
physics. Cells adjacent to a refined cell can split their old triangles for
a closed seam without gaining relief. The source/geometry hashes and actual
triangles are recorded as a separate same-drawable witness. The fixed ridge camera can optionally combine this measured
geometry with the independently admitted same-extent `--terrain-photo-raster`.
Both receipts remain distinct: z11 geometry keeps the old extent and SCL
classification, texture still supplies only land color. Keep exact single-factor
controls before grading the combination. An outer ring, original low-raster
land-light taps, macro normals, or any other extra treatment still refuses on the
geometry arm. A separate matching-source ridge capture may use
`--terrain-fine-geometry local-z11` and `--source-daylight-sky original-browser`
with the unchanged base photo, or add the exact admitted 2048² photo as
described below. Apple verified the individual z11 mesh at `3f5f17d` and
the same finer geometry with the higher photo at `4839b73`. Those were
native-only treatments; neither verifies the paired WebGPU recipe below.

For portable topology and source differential with the authorized local
TFPAIR1 (independent NumPy reference, no GPU or asset files written):

```sh
python3 native/scripts/check-fine-scenery.py "$APP" "$PRIVATE_PLAN" "$WORLD" "$TFPAIR1"
```

To stage the *same indexed geometry* for a separately authorized original
diagnostic, add `--emit-comparison-geometry "$NEW_PRIVATE_FILE"`. The writer
requires a new file in a real local directory (owner-readable only), and
exports only after the independent relief and topology calculation matches
the exact native staging report. The file is 13,730,368 little-endian bytes:
769² Float32x4 sites (height, rendered height, coast, zero) followed by
355,716 UInt32 triangles in native winding. The SHA-256 is
`46364c32245bd0ec406055d8b679a44473c4751ec23c466e34f64668ad530a21`.
This is derived local data: do not add it to Git, publicly distribute it,
or pass it off as an original browser capture. Classify coverage from the
refined mesh in each actually observed camera, not the old 257² mask.

### Separate upward atmosphere holdout

`native/scripts/scenery-upward-plan.json` defines `upward-daylight`, not
a replacement for `golden-sky`. Use the same previously admitted local pair
only to keep all other render inputs honest. At 11,500 m every in-frustum
ray points upward, and the whole view volume starts above an explicit
10,000 m terrain envelope. A ray's vertical sign is affine across the
unnormalized frustum, so checking all four corners proves the entire
raster cannot intersect that envelope; actual cloud visibility and clear
sky still require separate labels.

```sh
"$APP" --check-scenery-once native/scripts/scenery-upward-plan.json upward-daylight "$WORLD" "$CONTROL"
"$APP" --check-scenery-once native/scripts/scenery-upward-plan.json upward-daylight "$WORLD" "$DAYLIGHT" --source-daylight-sky original-browser
```

Only the same Golden weather, upward camera and optional daylight draw may
select this dedicated input; other factors, old plan/new name, and new
plan/old name are rejected. For an approved GPU run substitute
`--capture-scenery-once`. Exact same-drawable evidence includes the camera
and the positive minimum corner ray elevation component, eight completed
warm-ups, weather phase, physical GPU, source inputs and full depth/scene
dimensions. A native-only A/B can prove the stage and its isolation. Original
visual comparison additionally requires the independently built original
WebGPU mode with the same upward plan/hash and the same-display capture check.

### Bounded finer shoreline evidence

`--terrain-shore-mask "$SHORE"` is separate and only admitted for
`inlet-shore`. It replaces the supplemental 257² positive SCL water signal
where all four neighboring 1024² area-centered inputs are known. The only
admitted source classes are vegetation/bare terrain (4/5) or positively
observed water (6). Any unknown class keeps previous rendering, not a
new wet/dry claim. Geometry, geometric slope, original spectral Fresnel/reef
logic, source imagery, water optical colors, physics, and geographic extent
do not change. This is from a retained 2024 Sentinel classification, not
an original stock provider/shore bank or vector replacement. 968,367 texels
are positively classified, 80,209 remain unknown, and 1,549 change the
known wet fraction by over 0.5 relative to the old 257² inputs.

```sh
# Run only on authorized, retained local SCL and TFPAIR1, never a remote URL.
python3 native/scripts/prepare-paired-shore.py "$SCL" "$TFPAIR1" "$NEW_PRIVATE_SHORE"
python3 native/scripts/check-paired-shore.py "$APP" "$PRIVATE_PLAN" "$WORLD" "$NEW_PRIVATE_SHORE"
"$APP" --check-scenery-once "$PRIVATE_PLAN" inlet-shore "$WORLD" "$NEW_RESULT" --terrain-shore-mask "$NEW_PRIVATE_SHORE"
```

The matched prior terrain and RGB/alpha hashes plus the exact local SCL
source and new two-channel bytes are checked before rendering. All other
treatments and cameras refuse on this arm. Proposed GPU validation is a
same-binary A/B with the separate authorized input already in hand; do not
grade unknown/transition cells, replace the broader coastline, or call the
held finite-boundary result exact original scenery. Keep attribution
“Contains modified Copernicus Sentinel data 2024” with any authorized output.

### Independent two-renderer scenery admission

Use `compare-scenery.py` with the exact two real renderer captures, not the
old aircraft-specific still/motion grader. Prepare a local JSON object
`{"version":1,"scope":"paired-no-aircraft-scenery-v1", ...}` with:

- `shot`, `plan` and `tfpair` (relative files below the manifest). The three
  original poses require the exact first plan; the separate upward shot uses
  the exact committed upward plan.
- `native` and `browser` entries, each with `png`, `receipt`, `logs`,
  `logsSHA256`, exact `revision`, and actual physical `hardware`. The
  native hardware log must contain actual `apple-build` and
  `same-drawable-evidence` success records naming this revision and capture
  SHA. It also needs an explicit `shaderFactors` list naming the exact
  original-form native treatment keys in the receipt (for the upward shot
  this is only `["daylightSky"]`). The browser includes `completion` and
  `completionSHA256` from the isolated runner's successful raw artifacts.
  An untagged original WebGPU PNG additionally uses the runner's actual
  `srgbEvidence` (same-page swatch filename and SHA256).
- Optional `fineGeometry` (relative standalone exact raw ridge export). This
  selects the separate refined `ridge-light` comparison only. Native must
  report the exact completed fine index draw, and the isolated original
  `ridge-light&terrain=local-z11` must report the same geometry in its scene
  receipt **and** completion. Use original daylight with the base photo on
  the native arm. Do not reuse the older native fine-only GPU receipt: it
  does not establish the selected source daylight witness. Both sides keep
  the base raster and full original color transfer; this option makes the
  spatial input the same, not the pictures. If either proof or the actual
  input is absent, the run cannot fall back to coarse geometry.
- Optionally, independent masks `labels.native`, `labels.browser` with the
  exact PNG and mask hashes, a `method` of `renderer-components` or
  `separate-blinded-annotation`, and `evidence` plus `evidenceSHA256`.
  Mask values are 0 unknown, 2 clear sky, 3 cloud, 4 paired land,
  5 paired water; label 1 (aircraft) has no place in these captures.

```sh
python3 native/scripts/compare-scenery.py "$EVIDENCE"
python3 native/scripts/compare-scenery.py "$EVIDENCE" --measure-independent-labels
```

Both commands refuse absent/stale nonphysical renderer logs, a second use of
the same image, wrong camera/clock/settle/exposure/raster, mapped-data
substitution, or an unresolved display encoding. They independently project
and intersect the finite local pair in the two observed camera bases and erode
two pixels. The three lower cameras certify no unsupported pixels as sky;
clouds in those frames are scored only inside conservative known projected
geometry with both visible labels agreed. The independent higher upward camera
certifies an atmosphere-only geometry envelope but still needs cloud/clear sky
annotations, and may not be assigned land/water labels. The new
high-photo/outer/geometry/SCL treatments require a new same-data protocol for
both renderers rather than being silently mixed with the original fixed pair.
No aggregate parity verdict, simulated GPU proof, or original coverage claim.

### Opt-in sky radiance during ordinary flight

The same source daylight radiance can be selected in ordinary native flight
with an explicit original cloud field and experimental HDR:

```sh
"$APP" --renderer experimental-hdr --cloud-field original --sky-radiance original-browser --world-surface "$WORLD"
```

The live-only source branch adds the original fixed moon direction, lunar
disc and halo, and star hashing with original sun-elevation, cloud-cover
and storm attenuation. Daytime uses the same tested cirrus and sun glow
and stays coupled to the current camera and active weather inputs. Ordinary
launch and prior frozen daylight captures remain off by default and cannot
accidentally inherit the night opt-in. On a legacy HDR fallback the separate
sky is bypassed and the HUD explicitly says it is inactive. The selected raw
radiance is intentionally independent from exposure, cloud transfer/temporal
cadence, source display transform and geographic terrain data; do not infer
live appearance parity from the frozen graph.

```sh
node native/scripts/check-visible-sky.mjs
node native/scripts/check-live-sky-celestial.mjs
```

The tests run the exact original TSL and emitted MSL arithmetic off-Apple:
full daylight regression plus positive night/star/lunar cases, terrain limb
and disabled regions, full cloud and storm extinction and the original
twilight cutoffs. Live motion, weather change, and cross-renderer Apple
pixels still require separate tests.

### Opt-in live original terrain aerial perspective

During ordinary flight over an admitted caller-supplied local pair, opt in
to the original altitude-integrated atmospheric extinction and in-scatter:

```sh
"$APP" --renderer experimental-hdr --cloud-field original --world-surface "$WORLD" --terrain-aerial original-browser
```

The existing finite terrain treatment is applied to the **actual** moving
scene position/camera/solar palette. It remains bound during existing local
paired crossfades because the scatter is a post-material path integral; it
does not consume series of terrain/imagery samples or alter relative LOD
weights. The water-only view of the same admitted pair still carries valid
atmospheric scatter. Unsupported world/legacy launch combinations and
synthetic horizon continuations are excluded. On live fallback the HUD
discloses that original aerial perspective is inactive. Frozen source tests
still require an unchanged, non-blended, visible paired terrain draw, and
use an explicit encode witness. Default live rendering still does not
select this option.

Off-Apple checks: `bash native/scripts/check-live-terrain-aerial.sh`
verifies the actual launch/frame admission policy; `node native/scripts/check-terrain-aerial.mjs`
checks the matching original shader equations. Genuine moving Apple frames
and comparison to the original are separate validation, not implied by these
controls.

### Measured exterior photography

`native/scripts/prepare-outer-color.py OUTER LOCAL_TCI LOCAL_SCL NEW_PRIVATE_DIR`
uses the *already held* Sentinel-2 Level-2A observation over the identical six
z10 outer-tile area. It admits the exact existing mesh, color, and water/unknown
files before projecting any photo. The result contains only color, no changed
height or shoreline classifications: 1536 × 1024 at 28.656 m/texel (old 57.313 m),
11 authored linear-light levels and 8,388,604 RGBA8 bytes. Modified Copernicus
Sentinel data (2024), EPSG:32632 to the existing exact locally projected chart.
No live downloads, no implied approval to share data, and not stock Esri imagery.
Keep the derived files private and out of Git.

On the fixed held extent, a portable same-site calibration finds 2.71× mean
horizontal linear edge gradient for 81,798 known exterior land comparisons.
The measure excludes the fine square, existing water and unclassified
texels. It is a projected input test, not detail observed in a GPU image;
the mesh boundary and unknown area do not improve by sharpening.

For the separate inlet photo-only treatment, add the generated directory as
`--terrain-outer-photo "$PRIVATE_OUTER_PHOTO"` **alongside** the exact existing
`--terrain-outer "$OUTER"`. The renderer uses these new 11 mip levels only
on positively classified dry outer land. Wet or partly wet fragments and
unclassified land/water keep exactly the base outer color as before, as
does the entire original 257² fine interior. This arm doesn't combine with
other shader or scenery treatments. The completed capture receipt names
`terrainOuterPhoto` separately from its unchanged `terrainOuter` shape
and mask witness.

`native/scripts/check-outer-color.py "$APP" "$PLAN" "$WORLD" "$OUTER" "$PRIVATE_OUTER_PHOTO"`
checks that actual portable native preflight accepts only that new witness,
keeps all other selections and files intact, and refuses misplaced, combined,
linked and modified inputs. Real same-binary M2 images with this attachment
are still needed. The old outer geometry proof does not prove these sharper
photos.

### Measured inlet shoreline trust

The separate, opt-in `--shore-survey-trust original-browser` arm requires
`--terrain-shore-mask "$PRIVATE_SHORE"` and the fixed `inlet-shore` shot,
in the isolated A/B. For a complete four-tap measured survey
footprint, its wet/dry coverage replaces rather than adds to the old
spectral estimate. The original marine/inland weighting and inland slope
suppression still apply: for a complete dry survey, neither water branch
is admitted. Missing or partial survey support keeps the old spectral
estimate. The neighboring default measured-mask arm remains additive.

This uses the already held Sentinel-2 classification, not the stock
browser’s vector labels, bridges or data sources. Neither the terrain
extent nor the wave/light code changes. The completed proof reports this
transform and the exact mask separately from the mask-only control;
the paired grader admits it only on the newly guarded, same-input browser
route below. An ordinary original capture is not that reference.

`node native/scripts/check-shore-survey.mjs "$APP" "$PLAN" "$WORLD" "$PRIVATE_SHORE"`
compares the source rule with the independently executed shader arithmetic,
then checks the exact built native admission and unsupported combinations.
Same-binary Apple pixels are not yet available.

### Opt-in live terrain macro normals

During ordinary flight over a caller-supplied local pair,
`--terrain-normals original-browser` uses the same original local
macro-normal rule tested in the finite held landscape. Enable it with
`--renderer experimental-hdr --cloud-field original --world-surface "$WORLD"`.
It replaces the constant-per-triangle diffuse land normal with normalized
one-cell raw DEM gradients at the actual fragment, including the original
vertical floor. It changes neither the triangles nor shoreline/water
slope, bathymetry, photo, distant apron or other material paths.

During real paired movements the two previously aligned native height
buffers are sampled at identical world points and blended **before**
normalization with the same per-frame mesh fraction. The opt-in refuses
an unmatched previous grid and does not affect native legacy fallback,
packed/global cascades or stock frozen captures. The HUD reports the
admitted live rule or legacy inactivity. This is the controlled finite
rule, not the original's stock global multiscale normal atlas.

Off Apple, `bash native/scripts/check-live-terrain-normals.sh` checks
runtime admission and `python native/scripts/check-paired-terrain-normal.py --live`
runs the actual shader arithmetic under an independent barycentric
reference across both aligned DEMs and seven fractions. Native moving
images and original browser comparison are still required.

For the controlled original comparison, select the same native trust and
mask plus `--source-daylight-sky original-browser`. The private original
diagnostic route `?tailfin-compare=inlet-shore&shore=measured-scl` uses
the exact same measured bytes with the existing original terrain
shader. It must be a distinct, authorized physical WebGPU run, with both
independent same-drawable receipts and original completion witness.

Supply the same SHA-pinned binary through `"measuredShore"` in the private
comparison manifest, mutually exclusive with `"fineGeometry"`.
`compare-scenery.py` checks measurement policy and input witness in
both runtimes. A terrain cell participates only when every source tap
within the entire cell is known. The grader removes every projected
unknown cell in either registered camera, even if it might lie behind
known terrain, before the existing two-pixel erosion and independent
visibility labels. It reports how many previously supported pixels were
excluded; that does not expand capture coverage or classify missing sky.

`python native/scripts/check-measured-shore-support.py "$MASK_RG8" "$TFPAIR1" "$PLAN"`
reproduces the exact held-input support and refusal gates without images.
No complete paired WebGPU/Metal result or stock vector claim is implied.

### Matched refined ridge and authored photograph

The ridge-only paired operator may use the exact refined draw list plus
the same 2048², twelve-level authored mip chain privately held by the
native operator. To check the scoped recipe:

```sh
"$APP" --check-scenery-once "$PRIVATE_PLAN" ridge-light "$WORLD" "$NEW_RESULT" \
  --terrain-fine-geometry local-z11 --terrain-photo-raster "$PRIVATE_PHOTO" \
  --source-daylight-sky original-browser
```

Select the separate controlled original route
`?tailfin-compare=ridge-light&terrain=local-z11&photo=locked-mips`.
It samples the same area-centered photograph for land color only,
leaving the coarse classified source independent. It has to report a
real 2048² sRGB GPU texture with all twelve authored levels after the
same completed warmups. The grader takes `"ridgePhoto"` (raw mip
chain) **and** `"fineGeometry"` in the manifest, verifies both actual
receipts and original completion, and lays support over the same
indexed mesh. An unbound photo, stale proof, generic coarse capture
or different input cannot qualify. None of this claims identical
filtering or shade/texture pixels across GPU backends.

`python native/scripts/check-matched-ridge-photo.py "$APP" "$PLAN" "$WORLD" "$PRIVATE_PHOTO"`
runs the exact portable chain/profile admission. The already proved
native-only ridge composite is not the paired proof. No data transfer is
implied; keep the Copernicus-derived files private and outside Git.

### M2 original Ridge source detail

Three independent 2000 × 1300 Chrome WebGPU records on the same physical
Apple M2 locked the clear Ridge camera, receiver pair, lighting, exposure,
clock and eight completed zero-delta warmups. Their PNGs, independent
physical-renderer logs and full 3,072-code color-transport witnesses pass
the existing original-side admission. The original's full stock streaming
and map providers are not enabled.

| Same-original input | Fingerprint (first 8 SHA-256 characters) | What changed |
|---|---|---|
| 257² paired coarse | `0f22a1aa` | Baseline. |
| Exact refined geometry | `06839864` | 355,716 triangles; same albedo and classification. |
| Same relief plus authored photo | `abf666b2` | Same triangles; add only the 12-level 2048² land photo. |

The independent CPU-projected, two-pixel-eroded **intersection** has
1,579,872 supported centers, not all visible terrain. Analyze only the
509,436 unchanged observed land-interior labels and 20,172 unchanged
water-interior labels inside that intersection. Using the largest
absolute channel change per pixel, original coarse → fine gives land
median / p95 **1 / 2 sRGB8 codes** (21,734 exceed two). Adding the photo
gives **17 / 52 codes** (505,224 exceed two). The photo increases mean
absolute within-land adjacent linear-luminance gradients **2.29×**;
only 70 labeled water pixels change at all, three by more than two codes.
These labels are conservative rectangles, not a complete shoreline or
sky assessment.

### M2 matched Ridge: original versus Metal

The separate native `8defd5e` single-build run captured all three Ridge
arms at 2000 × 1300 High using the same physical Apple M2, identical
data per arm, original daylight background, and the same fixed camera,
weather, exposure and eight zero-delta warmups. The coarse PNG and its
decoded scanlines match the previous known baseline exactly. Both
renderers attest real scene, depth and drawable sizes; no aircraft or
fallback was admitted. Each native output was matched to the independent
WebGPU output in the table above, including their color-transport proof.

| Shared input | Metal PNG fingerprint | Joint projected support | Land RGB error | Water RGB error |
|---|---|---:|---:|---:|
| Coarse | `95a7b73d` | 1,579,943 | 0.033658 | 0.024137 |
| Fine mesh, same imagery | `a9312226` | 1,581,006 | 0.033723 | 0.024137 |
| Same fine mesh, 2048² photo | `1e6bc70b` | 1,581,006 | 0.026064 | 0.024137 |

Errors are mean absolute display-linear RGB channel differences on a
fixed intersection of **257,484** independently observed land pixels and
**4,770** independently observed water pixels common to all six frames.
Native interiors were examined independently of the earlier browser
labels, then clipped to both physical projections with an inward edge
margin. Projection support is not the label count. Unclassified shore,
uncovered areas, and sky are not graded here.

The finer mesh visibly reduces Metal faceting but hardly changes the
land color difference. At identical fine geometry, the sharper source
photo lowers the land gap by **22.7%**. The highest-detail Metal shot is
still darker on average (signed linear luminance **−0.03022** on the
observed land). Median / p95 largest-channel gaps remain **23 / 42**
sRGB8 codes on land and **10 / 16** on water. Thus the holdout confirms a
material/illumination difference after the same texture and mesh are
bound; it does not itself isolate the remaining optical cause. The
water sample does not improve from either land input. Real local,
finite-source evidence is not the original stock provider view,
worldwide coverage, motion, or visual parity. Raw images and per-run
hardware evidence are retained separately rather than distributed here.

### Isolate original high-photo dry land material

The physical browser photo run feeds the authored mip color into the
starting land pigment and glacier tint. It intentionally keeps the 257²
source albedo for the snow/forest/noise decisions, perturbation and coast.
Native high-photo control previously sampled the same bytes but simply
multiplied the high color by the coarse terrain light. Repeat the exact
matched photo arm with no added option first. Then take two separate
arms, with `--ridge-photo-land-material coarse-control` and
`--ridge-photo-land-material original-browser` respectively. Both use
the same original-based material on elevated dry sites (at least 38 m
and the existing dry-candidate alpha), but only the second feeds the
high photo into the pigment slot. Compare those two to isolate the
pigment from the lighting change. Snow/forest terms, coarse color
gradients, shore partition, geometry, photo footprint and display
settings do not change between the two arms. Unknown or ambiguous
shore stays out. Other land model parity gaps remain.

Requires the exact refined Ridge geometry, daylight background and
authored photo. Ordinary flight, alternate scenery and other optical
experiments are refused or unchanged. The actual draw receipt must bind
the same named fine mesh and 12-level sRGB texture, and the grader
requires the verified WebGPU build and explicit `terrainLandLighting`
factor. `node native/scripts/check-ridge-land-material.mjs` runs the
literal compiled pigment expressions against the pinned shader on both
branches. The scope is source/portable only until separately captured
and independently labeled on Apple hardware. Do not promote the arm
or infer a water, sky, stock scenery or motion improvement from it.

### Isolate clear Ridge water without changing its classification

The earlier coarse, combined receiver was promising on Ridge water but
failed on Golden water. At exact high detail, use the independent
`--ridge-water-receiver original-browser` arm with the refined Ridge,
authored land photo, and original daylight **only**. It retains the
original native land and photo, geometry, output and water mask. A
fragment can consume the existing original-source water radiance only
if the sealed coarse classified input, old mask and the source optical
partition all independently agree it is fully wet, with admitted height
at or below 9 m. The native water weight is still used in compositing.
Unknown/ambiguous shoreline, atmosphere, and all dry cells use the
same native branch as the exact high-detail control.

The receipt declares `ridgeWaterReceiver`, not a new coastline survey.
Use the paired high-detail browser reference, independently attest land
unchanged on identical captures, and compare only held water interiors.
Do not assume the earlier coarse and composed improvement transfers.
No default, live weather, or Golden change is implied. The shader and
portable proof can select this path; Apple GPU evidence is still needed.

### Opt-in live elevated terrain lighting

Ordinary paired flight can select `--terrain-land-light original-browser`
with original-cloud HDR, `--ocean-surface experimental`, and a supplied
classified local `--world-surface`. It applies the original land
illumination transport beyond the ambiguous shore, keeping all water
classification, coastline optics and base geometry intact. The same
admitted pair drives color taps and both earlier/current DEMs. The sun
horizon traces the blended finite geometry at the same eight source
probe distances before the existing cloud shadow and land material.
When the live pair moves, the same native transition fraction fades
the candidate's elevated terrain contribution; do not claim the unknown
outside is dry land. Below 38 m and wherever neither image supplies a
dry-eligible land pixel, the former shading is unchanged. Default
rendering, stock global cascades and the frozen test remain distinct.

`python native/scripts/check-live-paired-land.py "$TFPAIR1"` compares
the actual live arithmetic with the source previously verified on the
fixed grid and independently evaluates its elevated transition weight.
`node native/scripts/check-paired-land-light.mjs` still checks the original
direct/ambient/material transport. Moving pixels need physical validation.

### Bounded dry albedo at the six-tile weld

The held fine imagery and coarse outer imagery do not quite agree at
the shared geometry edge. The inlet camera has 990 tested in-frustum
border sites with measured dry source support and elevation at least
38 m. The input linear-RGB difference has p95 about 0.033 and peaks at
0.152. These are perimeter source samples, not visible GPU pixels, and
do not measure geometry-normal or wet/water discontinuities.

For an independent same-binary inlet treatment add
`--terrain-outer-seam measured-albedo` alongside `--terrain-outer "$OUTER"`.
It samples the admitted fine RGB exactly at the already welded edge and
fades into the existing outer RGB over at most 512 m of existing mapped
transition, only on elevated known dry land. Both ends of the smooth
weight are continuous. Neither the fine interior, geometry, water and
unknown classification, footprint, cloud path, nor more distant exterior
photos change. Separate source/color continuity is not proof that the
actual lit seam is invisible. This opt-in is deliberately incompatible
with the sharper outer-photo arm and unrelated factors. Actual results
include a dedicated `terrainOuterSeam` witness; this is not stock-provider
or original pixel parity.

`python native/scripts/check-outer-weld.py "$APP" "$PLAN" "$WORLD" "$OUTER" "$TFPAIR1"`
checks the real held color difference, explicit input gate and emitted
fade curve before a separately scheduled Apple test.

### Original dependency handoff

**Original dependency handoff.** The read-only `python native/scripts/plan-original-offline.py --include-exact-files`
prints the exact npm archive integrity references from the original's
unaltered two-document lockfile. The Doppler Linux x64/glibc closure is
225 app archives plus two pnpm tool archives; the historical first-party
CI installed the same 225 app packages. The optional `--archives`
directory checks supplied raw tarballs by their exact pinned SHA-512
identity without loading, extracting, contacting or changing anything.
A complete raw archive set is not a verified pnpm store or a browser
build. This inventory remains useful for an untouched stock build. The
separate comparison build below does not replace stock playtest or
fleet smoke. This tool does not authorize downloads or Mac builds.

### Verified comparison release

The isolated original-WebGPU adapter now has a precompiled **scenery-only**
build. The standalone source commit `242b4a4d` skips cold aircraft
selection as well as preloading. Prior builds could still attempt to load
a model. Do not use those for this comparison. Keep the comparison
inputs separate from the served code. On Doppler, with the exact
unaltered release and its matching provenance:

```sh
python3 native/scripts/reference-scene-build.py "$PROVENANCE" "$ARCHIVE"
```

This verifies SHA-256 for both files before parsing the tar, checks the
Cloudflare build UUID, commit, upstream pin, dependency lock, toolchain,
42 archive members and 3,749,703 expanded bytes. It runs no browser and
never executes or extracts the archive. A passing receipt is **not**
evidence of any rendering.

For the sealed offline capture, add `browser.prebuilt` to the existing
scenery manifest with relative `provenance`, `archive` and `proof`
paths. The last is the capture operator's unmodified `verified-build.json`.
The grader binds its exact build, scenery capsule, shot and completion
digest before the ordinary hardware, calibration, image and pose checks.
Only this prebuilt path reports `referenceBuild`; independently installed
local source checks are still identified by their existing receipts.
No homepage screenshot or hosted preview substitutes for those receipts.

### Original live cloud history cuts

On an ordinary original-cloud HDR launch, `--cloud-history original-browser`
adopts the browser's discrete conditions for discarding old cloud
illumination and shape history. It triggers at a sun elevation change of
at least 1° or an azimuth jump greater than 2° since the prior update, and
on a changed camera, aircraft, weather, launch-region identity, or actual
cloud-active state. Existing native terrain/navigation transaction resets
remain separate. Discarding a history frame does not reset the 4096-step
sampling sequence, move the weather origin or invent an extra draw.
The opt-in does not affect ordinary defaults, fixed captures or video
timing.

`node native/scripts/check-live-cloud-history.mjs` directly executes the
pinned original condition expressions and native Swift with threshold,
mode, day/night and invalid-input control sequences. It proves the
history and pending-wind decision, not the visible quality of subsequent
physical Metal frames.

With `--cloud-history original-browser` and the existing
`--world-rebase experimental`, a proven pure paired chart **translation**
now carries the previous cloud projection and wind offset together,
as the source rebase does. A real wind step still advects only once.
A latitude-dependent scale change, missing history, busy encoder or
pending discrete invalidation continues to take the old complete reset.
This is intentional: a scaled camera/depth transform is not the
original's translation. The independent control executes the pinned
rebase sequence and compares the prior scene point, retained temporal
sample and true wind after 25 different signed translations.
