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
