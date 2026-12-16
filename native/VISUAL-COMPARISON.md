# Frozen Lofoten visual comparison

This protocol separates a projection check from an original-browser visual comparison. The first Mac frame used a real A350 exterior, a verified paired 22 km local grid, the original cloud field and a completed HDR drawable. The original-browser cloud and terrain are not interchangeable with those inputs merely because the flight has the same name.

## Lock the inputs first

| Layer | Evidence required for a matched comparison |
| --- | --- |
| Image and camera | Untouched 2000 × 1300 PNGs, exact same frame time, geographic anchor, normalized eye/forward/up, 32° lens, and capture color/display transfer. Geometry precheck: same plane and landmark centers to under one pixel. |
| Aircraft | Same pinned original GLB geometry and actual exterior, rig pose, stock finish or identical admitted paint and marks. Distinguish pose compatibility from optical materials. |
| Terrain and water | Identical elevation and RGB source bytes, sampling/coverage, provenance, and independently agreed valid on-screen areas. Treat classified water and procedural offshore continuation separately. No interpolation from one screenshot, no image for unknown coverage. |
| Clouds and lighting | Same original density textures, time, world phase, weather velocity and hero center, frozen weather state, cloud coverage, sun and optical outputs. Do not use image texture differences to infer a lighting or cloud error. |

Use full-size originals without a crop, warp, sharpening, or a color edit. A registered pair may use a common validity mask and linear-light error per meaningful class (sky/cloud, aircraft, paired terrain, water), with valid pixel counts and an unoccluded view subset. If an input is not matched, label the panels separately and withhold cross-render error for that layer. An absolute difference image cannot certify parity against unregistered or differently sourced frames.

## Verified baseline and blockers

- The independently executed original camera math agrees with the Mac receipt within 0.001 projected pixel for the plane center and landmark. This is geometry, not a WebGPU screenshot.
- The actual Mac frame's hard diagonal follows the projected +X limit of the paired square (11 km from its center) within 1–2 pixels; a second clipped limit is visible at the right. Selected +X line samples have 115–123 units of adjacent-pixel change in Euclidean 8-bit RGB. This diagnoses finite terrain, not a discrepancy in the aircraft placement.
- The stock browser recorder requires its original far/mid/detail grids and applicable coastal vector coverage. The small authorized local pilot cannot satisfy the original 220 km far, 64 km mid, and 14 km detail hierarchy. At that view, roughly 26% of geometric, unoccluded sea-level projection samples fall beyond the local square; this is not a visible-pixel fraction.
- The browser also applies a geographic weather origin/hero and advances six 0.45 s weather-only ticks on restore. The baseline native screenshot is not the same sampled cloud phase. Do not field-match by shifting or repainting image pixels.
- Without a real pinned browser frame using agreed source inputs, there is no pixel score. Do not interpret diagnostic projection lines as a second rendered view.

## Native shoreline A/B

On the same authorized offline Mac and with the same original stock aircraft, exact selected world pack, camera, sun and still frame, compare the existing `--ocean-surface experimental` baseline to a new capture with `--ocean-horizon experimental`. Require separate same-drawable PNG/receipt hashes; only the second receipt may contain admitted procedural ocean segments. Compare the previously measured boundary in original pixels and mark any remaining uncovered stretch. The new apron is drawn only outside the paired grid, not new geographic data. Assess extended skyscape, ocean shading and silhouette separately; source-image comparisons outside common coverage remain out of scope.

For performance, use matched runs on the same Mac, output size and rendering quality, with warmup/collection rules declared before rendering. Report elapsed frame-time percentiles and whether CPU/GPU timed. A frozen still or Dot timing is not a head-to-head FPS result.

### Independent cloud-phase control

Use `--cloud-phase original-flyby` separately from the ocean-horizon flag
to isolate the original geographic offset and hero. The original weather
settle submits six 0.45 s updates, but its atmosphere clamps each to
0.1 s before advection. At Golden Cumulus wind this adds (+12, −8.4) metres
to the restored geographic phase, while the hero stays at the restored
anchor. Use separate same-drawable receipts for baseline, one-factor
comparisons and an optional combined frame. Do not count the changed cloud
pattern as improved original pixel fidelity without a real matched browser
render.

### Post-capture comparison and unscored diagnostics

Use the Python 3 pipeline with NumPy and Pillow. It is local-only: keep the
folder, actual PNGs, masks, receipts, logs and generated crops private.
Do not put them into Git. The tool never alters either input, launches a
renderer, transfers assets, or promotes one still into a full parity pass.

```sh
tool=native/scripts/compare-lofoten.py
# Genuine native image only, no browser claim; requires a tagged sRGB PNG.
python3 "$tool" diagnose "$ORIGINAL_NATIVE_PNG" "$SUPPORT" --private-output "$NEW_DIR"
# After both independently captured renderers are available, admit the pair.
python3 "$tool" inspect "$MANIFEST" --private-output "$NEW_INSPECT_DIR"
# After labeling each original separately, compute supported component errors.
python3 "$tool" measure "$MANIFEST" --private-output "$NEW_REPORT_DIR"
```

`SUPPORT` is the raw 2,600,000-byte `supported.u8` from the pinned local
paired capsule, not the colorized visualization. Its SHA-256 is
`4e1389f7b6db101a5027881131084a6778d420c186d3e5d1efffc0ffd4f1f283`.
`diagnose` measures the first supported row in each usable column,
including obscured stretches, and compares it with small local controls
on both sides. On the actual earlier native baseline PNG (SHA-256
`564ecd8a584e595614e80493eca91310210457d6c3ebbabd87289ccc9bc2afde`)
it measured 2,000 usable columns: crossing RGB8 vector distance median
44.05, p90 136.80, versus nearby inside median 1.73 and outside median
1.00. This diagnoses a frequent visible boundary but is neither a
browser comparison nor a land/sea classification.

#### Private manifest contract

One JSON object under a folder holding all evidence files. Use relative paths
without symlinks. SHA-256 fields hash exact file bytes. Required capture keys:

| Key | Value |
| --- | --- |
| `version` | `1` |
| `native`, `browser` | Each has `png`, `receipt`, `revision` (40-hex), `logs`, `logsSHA256`, and `hardware`. An untagged browser PNG also needs `srgbEvidence`. Chrome logs must include hardware WebGPU/backend evidence, dependency/source provenance, stock-provider refusal and no fallback or foreign requests. The native log must include the `apple-build` and `same-drawable-evidence` JSON lines from one exact `accept-flight.py launch` run. |
| `hardware` inside each capture | Operator-checked hardware/GPU/backend identification, backed by the actual private logs. Never identify a software renderer as hardware. |
| `srgbEvidence` inside each capture | Omit for a consistent PNG sRGB declaration. For an untagged original WebGPU PNG this must be a structured checked probe, as described in [PNG color evidence](PNG-COLOR-EVIDENCE.md). A written assertion no longer admits an untagged file. Decoding sRGB codes for statistics does not undo tonemapping. |
| `support` | Path to pinned raw `supported.u8`, whose hash and population are verified. |
| `labels` (measure only) | `method` is `renderer-components` or `separate-blinded-annotation`; `evidence` is a note on label provenance and ambiguity, pinned by `evidenceSHA256`. `native` and `browser` here each have `mask`, `maskSHA256`, and source `pngSHA256`. |

Use two independent 2000×1300 8-bit grayscale class maps. Pixel **values**
are IDs, not intensities to interpolate. 0 unknown/ambiguous/background
gap, 1 visible A350, 2 visible clear sky, 3 visible cloud, 4 visible
direct paired land, 5 visible direct paired water. Use 0 for mixed edges
and unclear or occluded areas. Label the original separately, not by
copying the other renderer's masks, the geometric support map, or a color
difference. Record who/what produced each map and how unknown pixels were
handled before viewing any metrics. These notes are an operator
attestation; file hashes prevent accidental swapping, not fabrication.

Report each common class separately. Paired land and water additionally
require geometric support. There are **1,937,442** supported geometric
pixels and **662,558** unsupported; projection alone cannot identify the
visible surface. The report preserves the number dropped, common versus
union area, conflicting labels and unknown labels, so masking the
silhouette or coastline cannot make an apparent alignment good. It
withholds RGB distances for intersections smaller than 128 pixels and
never supplies an aggregate similarity number. A low error in a small
common subset isn't parity. Review the original PNGs and corresponding
unresized geometry/airframe, coastline, cloud and boundary crops. Record
remaining mismatches and concessions for that exact run even if the
metrics are low. This still has no rights or evidence to certify
worldwide coverage or speed. Measure performance separately on the same
hardware and viewport with comparable render settings and a declared
warmup/time window.

### Independent color and exterior material gates

On one already-locked source phase, a new Metal still with
`--output-transform original-browser` restores the browser's r187 ACES
and display exposure, checked as a separate same-drawable factor. The
Metal default clamp+display/shading remains available as the control.
`--airbus-exterior-optics experimental` separately stages the physical
A350 material candidate. The frozen gate requires encoded exterior
parts and the actual prepared environment; the photo reports the
number of shaded and clearcoated draws. Neither factor corrects absent
provider terrain or substitutes for a real browser/WebGPU baseline.

### Physical raster and renderer quality

On the Metal host select `--capture-drawable 2000x1300` for a registered
comparison, including any selected cloud/color/airframe factors. This
forces the actual MTK drawable; it is not a PNG resize or the AppKit
window's point dimensions. It also locks rendering to High and refuses
a scene whose actual HDR color or depth target is not 2000×1300. The
same receipt records the three target sizes, quality and Metal device.
Prior Metal photos remain valid visual diagnostics without this receipt,
but are not full-resolution pair evidence: the previous Balanced HDR
budget reduced the internal scene to fit 2.3328 million pixels before
display, even when the resulting PNG was 2.6 million pixels. The native
opt-in does not change the normal interactive quality.

The comparator now requires that physical raster receipt, along with
the prior exact model, phase and scene inputs. This proves no enlarged
full-scene target, not that all cloud intermediate samples or visual
effects have the same result. A failed locked drawable, shader compile,
encoder or command buffer stops the capture and retains the concrete
reason; it does not report a fallback as a successful photo.

The source bloom and exterior self-shadow are two further independent
factors. `--source-bloom original-browser` adds the original bloom
pyramid before ACES, and requires both the locked drawable and the
original-browser output. `--airbus-self-shadow experimental` requires the
locked drawable and the separate exterior material option; its 2,048 ×
2,048 map covers only original A350 exterior casters/receivers. The
exterior shadow receipt is not proof of terrain, cockpit, city or
aircraft-to-ground shadows. Compare each against the same-frame rounded
source inputs without enabling the other factor, before scoring all
candidates together. Neither CPU math nor an armed option by itself
counts as a visual result.
