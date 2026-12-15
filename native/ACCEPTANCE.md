# Acceptance remaining for the native Tailfin port

Use the original pinned browser code for expected behavior. Run
`bash native/scripts/accept-flight-ui.sh` from a checkout with the pinned
upstream Git objects to reproduce the portable flight UI checks. A portable
planner or a Swift syntax parse does **not** certify the corresponding AppKit, Metal,
audio, or video path. Leave experimental renderer defaults unchanged until
their native passes are checked.

| Area | Verified off Apple hardware | Still to accept |
| --- | --- | --- |
| Flight inputs and Hub | Original key latching and pause/blur clearing, page order and local capability fallbacks | Real keyboard focus across app/window switches, hardware gestures and wheel direction, actual modal tab focus and return to the prior pause state |
| Atlas, Flyby, album, Hangar | Original query and framing cases, local preview tile plan, paired-terrain gating and compatible model/album revisit staging | Original Lofoten camera shot and full sequence with real admitted imagery/elevation and correct local A350; negative tests also on Apple for wrong model, stale transfer and missing detail |
| Flight renderer | Pinned portable math and local texture/geometry admission for experimental terrain, weather and cockpit branches | Compile and run real Metal pipelines; compare depth/history resets, resize, origin shifts, native defaults, genuine cockpit and optical fixtures against original |
| Capture and audio | Offline showcase schedule/epoch and album metadata, audio/control policy, native source wiring | Inspect actual native output including no hidden fallback, dropped frames, broken timestamps or missing movies; listen to authorized audio and test OS share/capture permissions |

See [scenery sources](SCENERY-SOURCES.md) for what upstream uses and which
native options are admitted. Real coverage only passes when the actual chosen
provider and applicable terms permit that use. Never use synthetic imagery or
public elevation alone as proof of paired terrain, borrow upstream keys, or
bundle local aircraft, scenery, or audio without redistributable rights.

Keep native captures per renderer, device, input-set hash and Git commit.
Separate observed GPU pixels, display cadence, and provider coverage from
portable results. Retain the previous valid scene on refusal; confirm the app
reports unavailable data instead of replacing it with a plausible stand-in.


## Reproduce an exact Apple build

From a checkout containing the complete requested commit, use:

```sh
COMMIT=$(git rev-parse HEAD)
bash native/scripts/prepare-apple-acceptance.sh --plan "$COMMIT"
bash native/scripts/prepare-apple-acceptance.sh --build "$COMMIT" "$HOME/Tailfin-local-build"
```

The destination must be new. `--stage` is a portable source-only alternative
to `--build`. The Apple build uses the selected Xcode toolchain, an isolated
SwiftPM build/cache and no dependency fetching. It records the exact Git
commit, native tree, toolchain, and local executable hashes; it does not run
the app, open a window, sign, notarize, or create a redistributable installer.

On an authorized Apple device, use the receipt's binary directory and run
`TailfinMetal --check-metal-cloud-cache`, then
`TailfinMetal --check-metal-cloud-pipeline`, then the app with no flags.
Keep its SwiftPM executables beside the generated resource bundle. An exact
build alone is not GPU or GUI evidence. Test optional local assets and
experimental renderer profiles separately after these baseline checks.


## First offline flight smoke

This fixture is 384 KiB of generated RGB tiles plus a tiny manifest. It
supplies flat synthetic elevation and solid imagery only. No vendor, assets,
catalog, or credentials are needed. On a separately authorized Apple device,
after building the exact tested commit as above:

```sh
BIN=/path/from/the/build/receipt
FIXTURE="$HOME/Tailfin-smoke-fixture"  # must not already exist
node native/scripts/make-apple-smoke-fixture.mjs "$FIXTURE"
"$BIN/TailfinMetal" --check-metal-cloud-cache
"$BIN/TailfinMetal" --check-metal-cloud-pipeline
"$BIN/TailfinMetal" --check-offline-library "$FIXTURE"
"$BIN/TailfinMetal" --check-world-surface "$FIXTURE/world" '0,0'
"$BIN/TailfinMetal" --offline-library "$FIXTURE"
```

Expected surface admission is base/zoom 0 for both channels, a 129-sample
grid edge, 1024 m, and RGBA 80/150/30/255. Check that the default view opens
without shader errors, inputs respond and release on blur, the Flight Hub
returns to its prior pause state, and K saves a local album photo. Quit before
testing another renderer. The same fixture can then be tried with
`--world-surface "$FIXTURE/world" --renderer experimental-hdr` as a separate
test. Do not use the synthetic preview as scenery, cloud, cockpit or camera
fidelity evidence; an original licensed model and admitted paired imagery
remain necessary for that comparison.

For planning only, the Dot's SwiftPM debug output for the full native package
was approximately 120 MiB allocated (including about 20 MiB of module cache);
Apple SDK cache/release optimizer transients are unmeasured. Reserve at least
512 MiB of isolated staging/build space for the first attempt, independently
of the device's free-space floor. This is not a measured Mac peak.
