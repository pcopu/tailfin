# Porting the browser display transform

At the frozen Flyby baseline, the diagonal visible through clouds follows the known 22 km local terrain limit. It is not evidence of a straight cloud boundary. The verified M2 PNG used the prior linear-to-sRGB viewer, and is not paired with an original browser PNG.

A separate source discrepancy exists even with identical linear RGB: Tailfin applies the Three.js r187 ACES Filmic fit and the renderer exposure before display conversion. The native experimental HDR viewer clamps channels to [0, 1] before sRGB conversion. This loses highlight and color information before the PNG can be compared. For example, the same synthetic linear warm highlight (1.55, 1.10, 0.60) yields 255/255/203 on the native clamp path and 238/230/212 with the original display transfer at exposure 1. These are calculated swatches, not pixels from either app.

The original-browser transform is an **opt-in HDR presentation choice**. It preserves the previous default, accepts only the non-sRGB BGRA display format to avoid a second conversion, and requires a real settled **camera-local** cloud measurement from the caller. Its exposure also uses altitude-adjusted sky cover, solar elevation, and an actual cockpit view. Neither wing seats nor aircraft-local cloud density can stand in for those inputs. The value is available from the same encoded work for the capture receipt. A capture must bind that value only after successful GPU completion.

Run `node native/scripts/check-display-transfer.mjs` from the source root with Swift and a C++17 compiler. The probe reads the pinned Tailfin exposure expression, compiles the Swift exposure implementation, and runs the production MSL arithmetic under a portable C++ shim. It checks both sides of exposure shoulders, neutral colors, saturated pixels, dim values, and unclipped highlights against an independent evaluation of Three r187, including scalar matrix argument ordering and the 0.41666 sRGB exponent. It does **not** compile Apple shaders or perform a screenshot test.

Before treating the color gate as passed, compare real untouched matched browser and Metal frames with the same assets, normalized camera, render size, settled cloud field and exposure. Prefer separate controls for the linear transfer, the original transfer, and (in the browser) contribution from bloom and aircraft silhouette FXAA. No bloom, terrain shading, cloud scattering, overall lighting fidelity or performance is proven by this change.

`--output-transform original-browser` is a separate frozen Golden Cumulus
capture factor, only with `--cloud-phase original-flyby`. It replays the
actual six clamped wind offsets through the original CPU scene field at
the camera eye, settles density with the source 5.8/s response, and
selects ACES at presentation. It does not replace the previous HDR
presentation or set a general-flight default. Confirm the choice and
exposure in `outputTransfer` in the actual completed receipt. At the
pinned Lofoten fixture, all six original camera probes are zero, sky
cover is 0.02 and the source exposure is 1.0054. This is numerical
evidence, not a GPU or image comparison.
