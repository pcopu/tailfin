# Acceptance remaining for the native Tailfin port

Use the original pinned browser code for expected behavior. Run
`bash native/scripts/accept-flight-ui.sh` from a checkout with the pinned
upstream Git objects to reproduce the portable flight UI checks. A portable
planner or a Swift syntax parse does **not** certify the corresponding AppKit, Metal,
audio, or video path. Leave experimental renderer defaults unchanged until
their native passes are checked.

| Area | Verified off Apple hardware | Still to accept |
| --- | --- | --- |
| Flight inputs and Hub | Original key latching and pause/blur clearing, primary-pointer lifetime and cockpit wheel exclusion, page order and local capability fallbacks | Real keyboard focus across app/window switches, hardware gestures and wheel direction, actual modal tab focus and return to the prior pause state |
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


## Executable evidence matrix

Run from a **full checkout** with the original commit
`522c6550e0181cd64bef41434d4a724f6037a105` (including
`examples/`, `src/`, `scripts/`, `docs/`; sparse checkouts need those paths).
Use Python 3.10+, Node 24, Swift 6 and Clang++. The runner writes one JSON
record per gate to stdout and tool logs to stderr. Record the entire run and
check its exit status. A successful lane does not imply any later lane ran.

| Lane | Required evidence | Not established |
| --- | --- | --- |
| `portable` | Build all three CLIs, compare studio string samples and render four programs in memory, synthesize a library, replay the original flight and cloud math, check Clang shader contracts, UI/source probes, controls, optics, Atlas, local streaming, Flyby, album, audio and capture plans | Apple type checking, native pixels, hardware events, all-features parity |
| `inputs` | Exact private A350 decode, 13 controls, 81 exterior and 23 cockpit surfaces; hashes for 22 pairs of real RGB tiles; Golden Cumulus launch and separate 180-pose clear control | A single frame rendered, original provider coverage or aircraft materials |
| `apple` | Matching staged release binaries, actual Metal field and light readback (both ≤2 UNORM codes), injected clear/cloudy/IMC pipeline, synthetic local admission | Live terrain, full model or interactive flight |
| `launch` | Repeat Apple and input gates, open one frozen A350 Lofoten frame, then verify its one new private photo and receipt | Browser parity, sustained performance, cockpit operation or worldwide scenery |
| `verify` | Recheck an existing photo with the original local inputs and a compatible debug CLI | Fresh GPU work or a trusted signature |

### Portable and local inputs

```sh
check=native/scripts/accept-flight.py
SWIFT_JOBS=1 python3 "$check" portable
# Supply a private, locally decoded A350 and the paired pilot directory.
python3 "$check" model "$MODEL"
python3 "$check" inputs "$MODEL" "$WORLD"
```

Use the [airframe preparation instructions](README.md) and the
[open Lofoten pilot](LOFOTEN-SURFACE.md). The preferred 257 × 257 grid and
the 129 × 129 compatibility grid cover the same 22 km. The checker pins
the RGB payloads, not just the supplied filenames. It also runs the complete
one-shot launch argument list through `--check-framed-capture` and compares
the resulting controls, model, paired detail and camera to the independent
probes. This preflight must leave no album and reports `rendered: false`.

This is Mapzen elevation paired with a **different** image (Sentinel-2A),
not Esri imagery, and
does not certify ocean shading. With the optional water pack, the checker
verifies all 16 coastal masks and reports the land/water split. These are
input checks, not a pixel comparison. Do not change the hash pins
to make an unknown model or rebuilt pilot pass. Review changes first.

By default these lanes use the decoded A350 **without** a supplied finish.
To check a local finish, append `--airliner-paint "$PAINT"` to each
`inputs`, `launch` and `verify` command. Use the same folder each time:
`finish.json` plus `github-mark.path` or `x-mark.path` only for the
respective visible marks. The checker matches exact file bytes and requires
one skin, nine wing, two fin and five accent bindings. These are local
inputs, not bundled artwork or evidence of visual fidelity.

The optional `--ocean-surface experimental` flag is also shared by
`inputs`, `launch` and `verify`. For the Lofoten acceptance run, enable it
only with the classified coastal pack. Dark water otherwise looks like land
to the imagery heuristic. The frozen launch preflight checks the requested
settings, whereas the capture receipt must confirm the masked ocean pass
was actually encoded. Neither constitutes a pixel comparison.

### Frozen live-renderer evidence (authorized Mac only)

From the same checkout, after the exact Apple build below, set `BUILD` to
the new build directory (the one containing `receipt`). `NEW_ALBUM` must
be a nonexistent path outside the checkout, under an existing private folder.

```sh
python3 "$check" apple "$BUILD"
python3 "$check" launch "$BUILD" "$MODEL" "$WORLD" "$NEW_ALBUM"
# Optional: set PHOTO_UUID to the one new album folder name.
# Build a debug CLI from the same sources before reinspection:
python3 "$check" verify "$MODEL" "$WORLD" "$NEW_ALBUM/$PHOTO_UUID"
```

`launch` uses the pinned sharing example, not the clear showcase camera.
It requests `--capture-framed-once enabled`, rig, experimental optics,
original clouds and experimental HDR. No manual shutter timing is needed.
A passing photo must match its UUID, dimensions, PNG digest, decoded model
digest, completed nonfallback GPU pass, all 81 exterior draws, unblended
detail elevation and color hashes, shot 7, 32° lens, 6,000 m, heading 180°,
fixed target, cloud 0.51 and sun 14°/238°. The checker also projects the
A350 center and curvature-adjusted landmark from the captured eye, basis
and FOV. Both must lie within a pixel of their browser formation framing
and aircraft depth must match within 50 cm. This checks geometry, not image
similarity. The separate clear control is three seconds at 60 Hz with sun
24°/254°; its frame 90 is **not** a match.

A receipt ties inputs and command completion to a file. It does not prove
the model is visible, that the shader looks right, or that the browser
matches. Inspect the actual PNG and compare to the same flight, time,
viewport, camera and sky in the original before judging appearance. Keep the
receipts and media private. A separately authorized live Esri session is
display-only: never combine it with this album/export workflow.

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

### Live Flight Menu acceptance on Apple hardware

This is separate from the frozen scenery operators: the portable oracles prove
the input effects, not AppKit focus, a visible update while held, or output from
an audio device. On a separately authorized Mac use an exact release build, a
disposable flight-handling file in an owned writable test folder and an already
admitted local world. Pick the appropriate offline fixture rather than a
production album, settings file, or cache. For example:

```sh
"$BIN/TailfinMetal" --world-surface "$FIXTURE/world" \
  --renderer experimental-hdr --cloud-field original \
  --flight-handling "$FIXTURE/test-handling.json" --flight-audio enabled
```

Do not pass `--internet-radio` for this check. Optional local studio clips must
already be authorized; absent clips are a deliberate refusal/recovery case,
not reason to retrieve a stream.

1. Before opening the menu, note the current location, active aircraft,
   altitude, camera, weather and pause state. In **Conditions**, change weather,
   coverage, sun and Atlas-on-arrival. The held aircraft must not move; the
   viewport and readouts should respond before closing. Escape, reopen and
   verify the edits survive without another weather settle. Clear skies must
   disable coverage; M must keep the entered coverage when moving to the next
   preset, and T must use the currently entered sun, not a stale preset.
2. In **Graphics** switch the cloud and terrain layers independently, and
   switch High → Auto → Balanced. Observe the actual scene rather than just
   control labels, and verify choices are not applied again on dismissal. A
   scene without admitted separate water must not invent an ocean option.
   If the held local world has an admitted `CREDITS.txt`, open it once and
   verify the text is selectable, inert and absent from captures or share
   output; an absent file should not produce attribution labels.
3. In **Flight**, change flaps, target altitude, rate, turn response, auto-level,
   autopilot, camera and HUD without closing the menu. Repeat an already
   selected view after orbiting and verify the camera pose is unchanged.
   If a local Atlas catalog is supplied with `--atlas`, check Reset after an
   admitted destination or pending move: the starting native recipe and label
   must return, and a stale completion cannot relabel the scene. In all cases
   confirm 1× rate and a held menu. Close the menu and verify the original
   held/running state returns.
4. In **Audio**, confirm the source catalog order, visible station status,
   Next, Stop, mute/unmute, and gain changes. Without a matching local file,
   show an unavailable state; retry a local entry or choose First Light from
   a failed live preset without making a network request. If a pre-authorized
   local file is available, check audible state separately; an on-air label
   alone proves neither playback quality nor output routing.
5. Verify keyboard focus in all menu paths. For actual lightning, use a
   separate admitted `--storm-lightning experimental` run with a disposable
   `--album`. Compare reduced/full flashes and disarm a previously armed
   shutter when it becomes ineligible. Restart with the same disposable
   handling file to check explicit graphics, flash and handling settings. Keep all actual preference, camera and GPU
   receipts separately; do not count this as a scenery, provider or audio
   parity result. Retain failures and clean only owned test artifacts.

### Cockpit on Apple hardware

Use a private, authorized fleet with the two original models and real
Lofoten scenery. First check the CPU sample with
`TailfinMetal --check-cirrus-map "$LIB/world" 67.98178,12.90236 180`.
This fingerprints the grid and raster; it does not render a flight.

On the authorized Mac, launch
`TailfinMetal --offline-fleet "$LIB" --atlas-place lofoten-islands`.
Use Flight Menu to choose Cockpit, then exercise the following sequence:

1. In the SR22T, confirm there is one correct flight root rather than a
   duplicate exterior, the panel and instruments are present, and the
   canopy is viewable both ways. In the MFD verify the admitted coastline
   rotates with heading, does not stretch outside the loaded square, and
   remains underneath route and simulated precipitation. Compare a turn
   and camera exit/return to a matched browser state. Allow confirmed
   imagery-provider differences, not wrong position or rotation.
2. Switch to the A350. Open Cockpit and verify the 23-surface FlightDeck
   selection, not the 81-surface exterior, with separate Panes/FCU
   readouts. Check approach and cruise indications, heading/speed/altitude
   response, selected destination label and headset/speaker balance. Check
   the reverse switch for stale textures or visibility.
3. Repeat both aircraft with a changed sun and a wet-weather preset. Check
   panel readability, clouds through the glass, camera transitions, and no
   stale geometry, flight context or imagery. Capture paired observations
   and native frame times; the one-shot exterior HDR photo gate cannot
   certify this interactive cockpit sequence.


For the standalone Hangar inspector, compare both admitted stock models
and available prepared finishes before flight and from the in-flight
Hangar. Check all four presets, focus and cancel, opacity, transparent
depth order, source shape, paint consistency and no writes to preferences.
The simplified studio material is not a claim of pixel parity with the
browser's full shadowed preview. See [the preview audit](FLIGHT-UI-AUDIT.md).


Also open **Edit Paint** on the A350 and check two different draft palettes
and marks with **Preview Draft in 3D**. The preview must show the draft,
not the previously selected finish; returning should preserve the editor's
inputs and no board/persistence action should occur. Test a concealed
sponsor and a visible sponsor with absent local outline. Inspect a stock
A350 afterward to ensure no draft textures leaked across view lifetimes.


Repeat draft inspection on the SR22T with the pinned local original
`fuselage_color.webp`. Check unequal GitHub and X markings on the
correct wings, correct UV flip and clear transparency when hidden,
paint on deflected control surfaces in their original hangar rest
pose, and unchanged wheel-spat shape/color. Verify the exact same
stock and prepared aircraft after closing. Atlas/paint admission or
the CPU projection oracle does not certify these rendered pixels.

For the original Cirrus flight textures, use direct HDR flight with
`--cirrus-flight-atlas` and the seven authorized local source files.
Compare cabin and exterior in actual Metal: color and linear maps should
not be cross-interpreted, propeller WebP must retain alpha at several RPMs,
and cockpit texture must stay in its quilt/stitch UV bands while the
environment cube warms. Compare dry vs wet surfaces and instrument
lighting. Observe the peak native allocation while all seven mip chains
are resident. The portable atlas receipt verifies bytes and bind slots, not
ImageIO decoding or GPU appearance.

### First Lofoten proof without cloning on Apple

A source-only capsule can be prepared on Dot from the same pinned Git checkout.
It contains the exact native source and six pinned public or synthetic proof
files: the single shared Flyby code, the public Atlas catalog, the stock clear
control, and the synthetic smoke terrain. It does **not** contain the original
airframe, real paired tiles, paint, credentials, or any captures.

```sh
# On Dot (Node 24, Git and Python):
COMMIT=$(git rev-parse HEAD)
TREE=$(git rev-parse HEAD:native)
bash native/scripts/prepare-apple-acceptance.sh --stage-proof "$COMMIT" "$CAPSULE"
```

Keep both identifiers from Dot. For a later authorized Apple run, bring the
capsule and independently authorized private inputs. No Git checkout, upstream
objects, package downloads, or Node are needed there. The Apple device still
needs working Xcode command tools (including Git), Python, the GPU, and space
for a release build. The build and verifier independently reconstruct the
source tree and compare it to `TREE`; neither trusts the capsule label alone.

```sh
bash "$CAPSULE/source/native/scripts/prepare-apple-acceptance.sh" \
  --build-staged "$COMMIT" "$TREE" "$CAPSULE"
python3 "$CAPSULE/source/native/scripts/accept-flight.py" launch \
  "$CAPSULE" "$MODEL" "$WORLD" "$NEW_ALBUM" --staged-source "$COMMIT" "$TREE"
```

Use `--ocean-surface experimental` only with the pinned masked pilot.
For the first proof, omit optional paint unless you also want to validate that
finish. The capsule path runs the same Metal/cache gates and verifies the same
new photo. An unchanged source tree and passing proof corpus do not certify
native execution. On Dot, a prebuilt debug executable can re-run `inputs`
against exactly the same corpus with `--proof-dir "$CAPSULE/proof"`.
`bash native/scripts/proof-capsule.sh "$COMMIT"` checks the standalone
source and proof stages, including refusal of changed data.

Do not substitute cohesive clipmap options into this launch. The Lofoten
pilot is one 22 km local grid; it lacks the 220 km far and 64 km mid paired
sets and their matching detail/packed resources. Nor is its classified R8
mask a cascade texture. The frozen proof deliberately uses its complete z11
detail pair and original base-resolved subject. Worldwide visual parity still
requires adequate rights-cleared, geographically complete imagery paired
with elevation; a local revision marker or a successful GPU receipt is not
permission to acquire or reuse provider data.


### Optional photographed coastal continuation

For an authorized comparison shot of the masked Lofoten pilot, append
`--ocean-horizon experimental` as well as `--ocean-surface experimental` to
the existing `inputs`, `launch` and `verify` commands. With neither change
to the paired grid nor a loaded replacement asset, the renderer may extend
the original curved procedural ocean through long stretches of positively
classified near-sea-level edge. It welds to the supplied grid; short marks,
high terrain, weak or missing masks, and unclassified edges do not qualify.
The continuation carries no imagery, elevation or physical surface beyond
the paired source boundary. A new receipt must contain
`proceduralOceanSegments` matching preflight on the same completed drawable.
The baseline command still draws no apron. A matched receipt proves admission
and encoding, not the visual quality of the seam or parity with the browser's
220 km source coverage.

### Optional original Flyby cloud phase

The separate `--cloud-phase original-flyby` flag on `inputs`, `launch`
and `verify` restores the original geographic weather phase and hero center
on a frozen, cloudy Flyby whose paired chart is centered exactly at the
launch point. The six original 0.45 s requested settle updates are each
clamped to 0.1 s by the atmosphere implementation. That is 0.6 s of weather
advection, not 2.7 s of flight or video time. Neither terrain/ocean origin,
camera, aircraft pose nor coverage selection changes. The launch verifier
requires this exact, separately reported phase on the successful HDR cloud
drawable. Unmatched charts, sky-clear launches and unsupported modes are
refused. Old captures and launches without this flag are unchanged. The
option does not claim equal clouds on screen without a matched original
render.
