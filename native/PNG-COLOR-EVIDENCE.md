# Verify the encoded display color without changing the scene images

This is a gate for **display-referred RGB numbers**, not a matched picture,
tone-mapping proof, HDR desktop capture, or permission to color-correct
one renderer toward the other. The input PNGs remain untouched. The
grader maps admitted sRGB codes into display-linear numbers for statistics
only. Independent visibility masks, equal scene inputs and exposure, real
Metal/WebGPU receipts and render provenance are still separate requirements.

## Native path and original path

Native experimental HDR presents into BGRA8Unorm, not an sRGB render
attachment that would apply another hardware OETF. The selected output
shader handles transfer; source-style presentation also applies the
original-browser ACES/exposure path. `FlightPhotoMetal` blits the same
completed drawable, describes those byte lanes with Core Graphics sRGB
and writes PNG through ImageIO. The known earlier native Lofoten PNG
(SHA-256 `564ecd8a584e595614e80493eca91310210457d6c3ebbabd87289ccc9bc2afde`)
has an unambiguous sRGB declaration and was admitted from its bytes. It is
not a new Apple run, source-original capture or newer material benchmark.

The original pins Three r187, selects `renderer.outputColorSpace =
THREE.SRGBColorSpace`, and uses Three's [output color-space conversion](https://github.com/mrdoob/three.js/blob/r187/src/nodes/display/ColorSpaceNode.js#L80-L112)
to apply its sRGB OETF. The controlled path presents the actual WebGPU
canvas and already uses
`canvas.toBlob(..., "image/png")` in the same turn as the submitted draw.
No desktop screenshot or 2D resizing occurs in that controlled path.
[WebGPUBackend r187](https://github.com/mrdoob/three.js/blob/r187/src/renderers/webgpu/WebGPUBackend.js#L313-L342)
configures the preferred present format and standard/extended mode from
the output options. WebGPU's canvas configuration defaults to sRGB, and
`getConfiguration()` can expose the selected configuration.
[WebGPU canvas configuration](https://www.w3.org/TR/webgpu/#canvas-context-configuration).
The source setting and specification are not themselves observations of
which encodings an untagged PNG carried on that device.

## Admission rules

- A truecolor, noninterlaced 8-bit PNG with valid CRCs and a single
  `sRGB` declaration is accepted when there is no conflicting metadata.
  The PNG specification permits compatibility `gAMA` and `cHRM`; only
  the exact standard sRGB companions are permitted alongside the tag.
  [PNG sRGB chunk and companion values](https://www.w3.org/TR/png/#11sRGB).
  Neither gamma alone nor chromaticity alone establishes sRGB. This gate
  deliberately withholds color for an unreviewed ICC or HDR profile
  instead of adapting it. RGB(A) must be opaque and not carry a separate
  transparency chunk or APNG animation controls.
- An untagged original WebGPU PNG is eligible only with **live** evidence
  from its canvas context (standard SDR, sRGB, BGRA8/RGBA8 UNORM, no
  alternate view format), a separately captured companion swatch PNG
  and a receipt binding that exact swatch hash and actual scene PNG hash to the recorded browser capture session.
  The swatch tests transfer/quantization/channel order of the transport,
  not the original ACES or scene logic. For an untagged scene the swatch
  must have been exported untagged as well; no inferred profile naming,
  no free-text attestation. An untagged native PNG is not admitted by
  this browser-specific evidence. Unknown modes and ICC profiles need
  additional independent review, not metadata stripping.
- Still `inspect`/`measure` must admit color before emitting viewable
  crops. V3 can still report geometry/registration with color withheld.
  Nonmatching readback exposure also withholds V3 color. Never call
  color compatibility scene equality.

## Add the live probe to the private original overlay

`native/scripts/webgpu-png-transport-probe.mjs` is an optional helper for
the existing paired browser capture operator. Stage it with the pinned
private original overlay, not the public build. This is a source-only
calibrator. The unmodified operator doesn't generate its evidence yet.
Run it only on the same already authorized physical WebGPU device/profile
using the existing paired loopback and physical GPU checks.

After the controlled original scene is in its held/manual state and the
canvas context is configured, initialize **once per page**. The detached
256×4 swatch canvas uses the actual scene's GPU device and observed
standard-sRGB canvas configuration. Its WGSL emits explicit 8-bit code
values as normalized RGB(A). There are all 256 grayscale levels plus
three channel-distinct stripes; all 3,072 channel bytes must match under
the lossless decoder. The probe never touches the live scene, clock,
viewport, display profile, frame colors or cloud sample count.

```js
// Inside the private capture adapter, with original renderer and canvas.
const witness = await preparePNGTransportProbe(renderer, canvas);
// Return witness.calibrationPNG unchanged once to the local CDP collector.
// In the original capture instead of its final draw + toBlob + queue wait:
const { png, colorTransport } = await witness.capture(() => input.draw());
// Preserve current production validation and renderer-specific receipt fields.
// Add colorTransport to THAT receipt; its capture hash must equal pngSHA256.
```

For motion keep exactly the existing eight live warmup draws and one
draw per timed sample. The detached swatch is not a Tailfin draw or a
browser motion frame. Install the helper on the existing paired
capture path, never by redrawing a post-capture frame, putting the
scene PNG on a second canvas, or calling CDP `Page.captureScreenshot`.
[HTML canvas serialization](https://html.spec.whatwg.org/multipage/canvas.html#serialising-bitmaps-to-a-file)
writes the canvas bitmap; don't substitute an OS screenshot. Keep the
swatch/actual frame bytes and hashes, browser/canvas configuration and
same-session hardware/runtime evidence together. Do not run the frozen
scene or this calibration on the person's Mac unless separately authorized.

The still/V3 browser manifest entry uses this only for untagged PNGs:

```json
"srgbEvidence": {
  "probePNG": "browser/transport-swatches.png",
  "probePNGSHA256": "sha256-of-the-unchanged-probe-file"
}
```

The private collector also has to add a structured `colorTransport`
entry to the same SHA-pinned browser hardware log the manifest already
references. That entry contains `sessionID`, `probePNGSHA256`,
`context`, `probeContext`, and the `capturePNGSHA256s` actually preserved
from that witnessed page. Take these from the live helper receipts, not
a hand-written substitute. Record the physical Apple WebGPU backend
before and after even for the still. The grader requires an unchanged
Apple hardware renderer, zero blocked requests/runtime errors, and
both observed configurations in the same log bound to the image
receipt and swatch. The helper asserts the exact JS device and live
context handles before/after capturing; both observed SDR configurations
must match, with no alternate view format. The log is operator-collected
runtime evidence, not a signed hardware attestation.
Do not reuse a swatch from a different take/browser/device/configuration.
If `getConfiguration()` is unavailable or returns a different format/
space/mapping, or the calibration introduces even one code error, don't
infer sRGB for an untagged file. Use the independent geometry result.
For a known tagged PNG no live swatch is needed.

Current Dot proof is the genuine tagged native PNG and synthetic swatch
format/refusal checks only. A physical Chrome swatch and original
Tailfin receipt from that same capture session are still not measured.

```sh
python3 native/scripts/paired-png-color.py scene-file "$NATIVE_PNG"
python3 native/scripts/paired-png-color.py swatch "$LIVE_CHROME_SWATCH_PNG"
```
