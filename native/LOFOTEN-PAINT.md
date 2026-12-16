# Lofoten exterior paint comparison

The existing controlled browser/native pair is the **neutral** lane, not the
ordinary stock finish. The stock A350 GLB is opaque and contains no textures
or separate decal primitives. In the pinned browser, a fresh A350 gets the
first livery in `FLEET` (`midnight`, Midnight Gold), plus the `CREATOR` marks.
The artwork is drawn into the original UV maps: the visible body names and
sponsor marks are on **Skin** (material 10, Fuselage node 2, mesh 2, primitive
0), not loose geometry. Comparing the raw native model with an ordinary
browser session would incorrectly count the paint as a renderer difference.

| Lane | Native input | Diagnostic browser selection | What it answers |
| --- | --- | --- | --- |
| `authored-no-repaint` | Pinned raw decoded A350; omit `--airliner-paint`, Hangar and other finishes. | Use the existing controlled overlay and preserve authored GLB materials. `preserveAuthoredPaint` must skip `bindPaint`, not merely hide text. | Geometry and lighting control without generated paint. |
| `factory-midnight-gold` | Same raw decoded A350, plus `--airliner-paint "$PAINT"` in each native input, launch and verify step. | Separate, explicit private diagnostic build that binds the **full-size flight** Canvas maps with the pinned source `bindPaint` and `factoryFinish('a350-1000')`. | Matched authoring inputs for a factory-finish comparison, not equal rasterization. |

Use the same camera, world support mask, geometry/version and atmospheric
settings within each pair. Don't use a Hangar preview (it paints at half
resolution), a personal browser profile, the `TAILFIN` button, or saved
preferences as a reference. Flyby routes don't carry a finish. The neutral
[stills](scripts/compare-lofoten.py) and
[motion anchor](VISUAL-MOTION-V3.md) comparators remain neutral only.
Don't edit their receipts to make paint appear matched.

## Factory input and source provenance

Use only already-authorized local source and private input material. Never
fetch art for this gate or put the original GLB, outlines, fonts, generated
textures, media or private receipts in a source capsule, build for distribution,
or Git. No input purchase, provider connection or Mac operation is implied.

The local `$PAINT` folder has exactly three regular, non-linked files.
`finish.json` is a strict JSON object with these source configuration values:

```json
{
  "livery": "midnight",
  "airline": {"visible": true, "text": "FELIX YANG"},
  "github": {"visible": true, "text": "felixpy"},
  "x": {"visible": true, "text": "gofelixpy"}
}
```

The other files, `github-mark.path` and `x-mark.path`, must be the independently
authorized local originals from the pinned
[`github-mark.ts`](https://github.com/felixpy/tailfin/blob/522c6550e0181cd64bef41434d4a724f6037a105/src/aircraft/github-mark.ts)
and [`markings.ts`](https://github.com/felixpy/tailfin/blob/522c6550e0181cd64bef41434d4a724f6037a105/src/aircraft/markings.ts)
definitions. No external replacements or synthetic artwork qualify. The gate
checks the trimmed source hashes against `SponsorPaint.swift`. The native
receipt must match the same files' **raw** SHA-256, so retain the exact bytes
from preflight through comparison. The stock input uses original raw blob
`69b403a43b6b85f31ba9ef2c3324b042c485aa78` on the browser side and an admitted
decode of that same model on the native side; no pre-baked livery or other
skin/model.

The source pin is `522c6550e0181cd64bef41434d4a724f6037a105`.
`SOURCE_BLOBS` in the checker identifies the exact files:
`fleet.catalog.ts` selects the first livery, `liveries.catalog.ts` holds the
palette and creator fields, `finish.ts` resolves the factory finish,
`a350/paint.ts` names the surfaces and accent roles, and `flight-livery.ts`
installs them. Native preflight must acquire one Skin, nine Wing and two Fin
UV bindings and five finish accent bindings (four are exterior; the fifth is
on the hidden FlightDeck). Run:

```sh
python3 native/scripts/check-lofoten-paint.py factory-inputs "$PAINT"
python3 native/scripts/accept-flight.py inputs "$MODEL" "$WORLD" --airliner-paint "$PAINT"
```

## Diagnostic browser receipt

The current overlay emits `paint: "authored-no-repaint"` only. For the
factory lane, in a **separate local overlay** use an immutable diagnostic
choice checked before scene startup. In `createFleet`, select
`bindPaint(frame.exterior, frame.rig, bag)(factoryFinish(id))` for the loaded
A350 in that choice, leaving normal browser flight unchanged. Keep the lane
independent from localStorage and prevent finish changes or reloading between
the final draw and receipt. Don't apply both paint paths.

Before warming/capturing, and again after the same submitted frame, inspect
the actual visible exterior material bindings. Require exactly the three
canvas roles and dimensions reported under `canvasMapDraws` below, with one
canvas identity per role, no unexpected color maps or texture substitution,
and original Midnight Gold Nacelle and Gold colors on the specified visible
draws. The factory selection comes from the actual finish handed to
`bindPaint`. Gather `sourceGitBlobs` from the verified pinned checkout
(`git rev-parse "$PIN:$FILE"`), not from a user profile. Add a different
`paint` value and observed metadata to the existing private browser receipt:

- `paint: "factory-midnight-gold"`
- `paintFactory.finish`: the applied factory object's four fields above.
- `paintFactory.sourceGitBlobs`: paths and exact Git blob hashes in the checker.
- `paintFactory.canvasMapDraws`: `{"Skin":[4096,1024,1],"Wing":[2048,1024,9],"Fin":[2048,1024,2]}`.
  Each tuple is width, height and number of exterior primitive draws.
- `paintFactory.exteriorAccentDraws`: `{"Nacelle":2,"Gold":2}`.

An authorized operator would check the independently generated receipts:

```sh
python3 native/scripts/check-lofoten-paint.py pair authored-no-repaint "$NATIVE_RECEIPT" "$OG_RECEIPT"
python3 native/scripts/check-lofoten-paint.py pair factory-midnight-gold "$NATIVE_RECEIPT" "$OG_RECEIPT" --paint "$PAINT"
```

This read-only gate checks declared paint inputs and refuses mixed lanes,
unknown originals, extra local files, missing or replaced originals, wrong
map slots, and undisclosed factory evidence. It does not inspect pixels,
authenticate a receipt, grant rights to any original, change the existing
neutral parity gate, or certify GPU completion. An actual factory browser
diagnostic capture and the native Metal texture/lighting comparison are
still pending. A custom or neutral comparison cannot stand in for that
missing matched factory capture.
