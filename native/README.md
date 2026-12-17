# Tailfin Native

An in-progress Swift/Metal port of Felix Yang's Tailfin, pinned to upstream
`522c6550e0181cd64bef41434d4a724f6037a105`. Keep the repository's MIT notice
with the translated code. This native package bundles no third-party scenery,
aircraft, imagery, fonts, or audio.

## Development flight

On macOS with Xcode and a Metal device, run from the repository root:

```sh
swift run --package-path native TailfinMetal
```

A/D or left/right arrows bank; W/S, up/down arrows, or Shift/Ctrl change throttle. Q/E rudder, L level, G flaps, P autopilot, M weather, T daylight, and [/] selected altitude. 1 chase, 2 development cockpit, 3 wing, 4 air-to-air, 5 valley, 6 survey, and 7 formation. Drag to look and scroll to zoom. Space pauses, R restarts, H toggles the HUD, C or Esc opens the Flight Hub and its keyboard guide, and F toggles fullscreen. The Flight Hub offers Atlas, Hangar, Flight, Conditions, Audio, Graphics, and Album where their local inputs are configured. Optional radio is described below.

Run `swift run --package-path native TailfinMetal --list-destinations` to list the Swiss Alps, Norway Fjords and SF Bay local terrain presets. Swiss starts at Brienz; the HUD gives the active leg, distance and bearing. Toggle autopilot back on to rejoin the route using the original distance-and-heading selection. Reset returns to the original spawn and terrain window. The portable replay matches all 32,768 manual key combinations and the original Swiss tour through all eight waypoints over a 24,000-step synthetic-terrain flight (including manual flight and re-engagement; max trajectory difference 3.64e-12 m). AppKit input and rendering still need an Apple-native run.
The developing Metal view uses an original procedural landscape and adjustable
haze and a developmental 16-step volumetric cloud pass. It is not Tailfin's streamed Earth or its full browser cloud pipeline. The default is the upstream light-cruise tuning. Launch with `--aircraft heavy`
for the original heavy-cruise dynamics, exterior camera scaling, cabin window
and cockpit framing. `--aircraft light` explicitly selects the default.
These flags select the flight profile and a simple original preview silhouette.
The app does not bundle the original aircraft models. For the actual offline aircraft, paired scenery and HDR setup see [acceptance](ACCEPTANCE.md).
Apple SDK and GPU verification is revision-specific; a prior smoke run is not evidence for this revision.

To try the original density graph on Apple Metal, using the same simplified
lighting and integrator, build the opt-in preview in release mode:

```sh
swift run -c release --package-path native TailfinMetal --cloud-field original
```

Default launch retains the existing development clouds. The current revision needs the Apple checks described below.

For the upstream procedural ice and snow modes, see [Polar flight](GLOBAL-SCENERY.md#fly-the-procedural-poles).

## Offline flight library

If you use local scenery, Atlas, aircraft and the album together, group them
under one explicitly selected directory instead of passing each path:

```text
My Flights/
  world/surface.json and its authorized local DEM/imagery
  atlas.json       optional exported Atlas catalog
  hangar/          optional compatible, locally supplied aircraft
  album/           optional existing album folder
  state/           optional preferences folder
```

```sh
swift run --package-path native TailfinMetal --check-offline-library "/absolute/path/My Flights"
swift run --package-path native TailfinMetal --offline-library "/absolute/path/My Flights"
```

The first command only checks the directory layout and reports present
features, not scenery coverage, aircraft validity, or live readiness.
The second uses the existing paired-world, Atlas, and Hangar checks before
flight. With a Hangar it enables the existing local rig controls. With
`state/`, it uses `atlas.json`, `hangar.json`, and `handling.json` inside
that folder as applicable. Omitting it avoids persisting those settings.

For the same already-held paired library using only original-cloud Metal HDR:

```sh
swift run --package-path native TailfinMetal --check-offline-library "/absolute/path/My Flights" --offline-renderer strict-hdr
swift run --package-path native TailfinMetal --offline-library "/absolute/path/My Flights" --offline-renderer strict-hdr
```
The first command reports a layout and requested policy only. The second
requires the local paired scene and available HDR with the original cloud
field. It withholds an incompatible frame and stops rather than substituting
the legacy renderer. Clear weather or a hidden cloud layer is still valid.
This does not download scenery, modify preference selection, or certify
global coverage or rendered parity.

For a committed local paired chart, strict HDR also uses the original
geographic cloud seed, hero origin and clamped advection for the cloud draw.
Restored views, Reset and weather changes use the original six weather-only
steps; these never advance flight time or alter the aircraft cloud sample,
icing, rain sensors or instruments. If the installed chart or render origin
does not match the committed phase, the renderer holds the last drawable
and does not consume cloud history while the simulation continues.
Ordinary launch and controlled capture retain their existing behavior.
Portable checks verify chart admission and timing, not Metal pixels.

Strict HDR also uses the original Golden Cumulus column rise and decay
in the atmospheric draw, using the same committed chart, wind and clamped
clock. The original weather-only settle applies each of its six steps;
same-preset geographic reset retains the known column before those steps,
and a different preset resets the style. A held chart consumes neither
wind nor column time. Invalid coverage or wind does not guess a previous
top. This never changes aircraft cloud/icing, rain, instruments, display,
or ordinary/captured paths. The exposure observer declines a modified
column rather than using a base-preset density for a different encoded
height. No GPU output is verified by the portable comparison.

For an admitted strict-only cloudy night below −4° solar elevation, the
existing original lunar direction and color key the cloud volume and its
own light caches. It never substitutes the geometric sun or uses a cloud
cache shared with a shadow, water or harbor receiver. Unbound, held,
incompatible, clear/daylight, or preview/capture paths do not opt in.
Sky, shafts, terrain, sensors, and display policy are unchanged. The
portable differential covers the light key and cache transitions, not a
rendered nighttime view.

Admitted dry daylight can additionally receive the original cloud-light
transmittance on direct diffuse/specular only. Both near and far caches
must have the exact field and light inputs in the current HDR graph, with
matching completed or same-command evidence, rendered wind, cloud top,
camera and solar direction. Uncertified, stale, differently shaped, held,
non-dry pixels, night, and competing cache receivers keep the previous
draw. An unavailable dry-cloud or dry-cloud-aerial variant uses the
verified original dry or dry-aerial material. No ambient, water, masks,
geometry, display, weather controls, aircraft, or other launch changes.
Portable source/cache tests do not show new Metal pixels.

Strict offline HDR also checks the original consecutive solar update
threshold before using cloud history: an elevation change of at least 1°
or a raw azimuth change greater than 2° invalidates cloud history.
Multiple smaller edits before a draw do not sum into a larger jump, and
an azimuth wrap uses the original direct comparison. The next admitted
cloud frame uses the reset without reinitializing its sample sequence or
changing the weather clock, flight, sensors, cache, or display. A missing,
held, clear, failed, or superseded frame cannot consume the pending reset.
Other launch modes keep their prior behavior. Portable controls, not
rendered Apple evidence.

The separate source comparison for camera-local exposure stages only a
witness, without changing the display transform, bloom, default launch,
simulator weather/sensors or the capture graph. A weather settle uses the
six ordered source steps at the last admitted camera before the next
physical tick, not at the next drawable eye. A geographic restore does
not by itself prove a previous camera in the newly committed chart;
spatially varying restores therefore decline without that evidence.
Clear and IMC permit their original position-independent cases.
High-coverage Golden requires an exact bound turret timeline.
The witness is a portable checker, not a live exposure reader or GPU
receipt and has not been used to alter an image. The independent renderer
proof attachment can bind one already encoded HDR command and drawable to
the exact graph inputs, original immutable texture identities, ordered
conditions and admitted camera/phase; it does not itself submit or retry a
draw. Only the explicit strict offline launch retains an in-memory
observer. Unavailable, skipped, failed or late work updates that observer
only; it never changes display, gameplay, or the existing renderer policy.
Ordinary and controlled paths do not enable it. It logs, writes and exports
nothing. Maximum retained source payload is 4,849,664 bytes (one base,
weather and detail copy from the HDR uploads), plus one previous proof and
one in-flight attempt. No procedural texture is deduplicated by this step.
Portable replay verifies admission/ordering; a completed Metal sample has
not been exercised on Apple here.

With an exact currently admitted camera, phase, base weather style and
immutable texture set, strict HDR can preview that source camera density
and feed only the raw cloud raymarch and temporal resolve. When a preview
is unavailable, or its graph identity no longer agrees, those passes use
their previous input. A preview creates no retained filter or receipt and
cannot advance the existing exposure witness; the existing observer still
accepts only its own completed draw. Camera density does not replace the
aircraft's weather, sensors, rain, glass, or display settings. Golden
Cumulus now uses its actual rising or settling column when the previous
completed camera and strict wind/chart state prove each source-clock
sample and the exact bound optical style. Weather settles use six
clamped steps at the previous completed eye, before the current-eye
tick. Prepared geographic restores with unobserved prior camera density,
unknown or mismatched column inputs and other overrides keep the
existing raw/resolve input. This is a portable admission and arithmetic
check, not rendered evidence.

Strict offline HDR can show the original cloud glow after a manual
Thunderstorm or IMC Storm change from a completed non-electrical frame
on the same installed local chart. The cue uses the exact event elapsed
and body motion for the source discharge center and the existing seeded
axis. Only cloud raymarch and temporal-clip inputs receive it; reduced
flashes use the source dim pulse, not a bright one. There is no bolt
draw, shutter, terrain/water light, audio, or display change. Unobserved
or prepared storm starts, changed charts, layer/reduction changes and
photo work retain the prior renderer behavior. Only a completed current
command can advance the cue. No rendered Apple evidence.

The separate strict exterior-rain clock is only a portable source proof.
It checks the original wrapped scroll, hidden weather updates and six-step
settles without binding a rain renderer. Held, unmatched, failed or late
work cannot replace its last completed synthetic clock. Original wing
strobe lighting and continuously valid rain admission are not established
for this path. No rain, vapor, glass, cloud column, display, aircraft,
or ordinary launch behavior is changed.

For a wholly upward view above the held 10 km Earth terrain envelope and
the accepted local elevation maximum, strict HDR can use the existing
original source backdrop (horizon/solar scattering and celestial/cirrus
radiance). All four camera corners must point up with a positive margin.
It borrows the same camera, solar palette and immutable noise textures as
the admitted HDR frame. Any uncertified view, transition, or missing
background input keeps the existing HDR background; it never substitutes
legacy rendering. Below-limb gaps are not sky classification or restored
terrain. A separate conservative path also admits an upward view below
the global terrain ceiling if the eye is above the entire local elevation
maximum and the full Float32 frustum reaches the global ceiling inside the
same visible, complete, unmixed paired terrain. All four corners and their
roundoff bounds must stay more than one cell inside the grid; that convex
bound proves the interior too. The below-ceiling arm keeps the prior
backdrop for hidden, incomplete, mixed, bordering or near-tangent geometry.
Cloud history, cloud
composition, and proof/capture modes are unchanged. This is a background
selection, not rendered cloud evidence.

On a strict original-cloud draw with matching stored reverse-depth, the raw
marcher reconstructs positive foreground distance at the jittered cloud pixel
using the same sampled depth and the actual native camera inverse. Previously
the raw pass reused distance at the nearest full-scene texel centre. This
changes only local ray clipping and its raw depth metadata. The depth pass,
resolve/composite inputs, temporal scheduling, ordinary/capture variants and
the 115 km clear/capped case keep their original behavior. An unavailable or
unmatched depth input or shader uses the old strict raw path. The source
differential is not Apple GPU, cloud appearance or terrain coverage evidence.

That same admitted raw shader also uses the original 40 metre floor for
its cloud-layer hit estimate before storing it in kilometres. The old
path floors it at 40 km. The estimate helps position thin clouds across
frames and bounds the air-shaft march; trusted dense hits and no-cloud
shaft endpoints are unchanged. The non-specialized shader, ordinary
flight and controlled captures retain their previous output. The portable
comparison verifies units and reachable geometry, not rendered pixels.

Without a valid saved Graphics choice, the strict offline interactive
flight starts in the original Auto mode at High. A saved choice still
wins. This does not change render budgets, automatic adjustments, failure
handling, capture presets, or the defaults of other command-line modes.

Positive physical drawable resizes also invalidate strict cloud history
even when the quality cap retains the same two cloud target sizes. A
duplicate or zero-size notification does not trigger a reset. A pending
resize is acknowledged only by a successfully completed HDR frame of the
right size in the same chart generation; held, stale or failed work
cannot acknowledge it. This does not replay flight or weather time,
change the cloud sample sequence, or affect controlled/ordinary paths.
Same-pixel logical-only resizing is not covered by this native hook.

With no prepared opening frame or separately selected sun, strict
offline startup and an explicit reset use the original 12° elevation
and 318° azimuth instead of the native midday preset. A prepared Atlas
or Flyby frame keeps its sun, and a manual in-flight edit still takes
effect immediately. This changes no scenery source, coverage, timing,
preference, ordinary launch, or controlled capture setting.

When its shared terrain, aircraft and local vector HDR pipelines are all
available, strict interactive Survey uses the original 55 metre near
clip. Its scene-distance and cloud projection use the same clip value.
The whole Survey depth family keeps the previous 0.08 metre near clip
when the specialization is unavailable. Other cameras, controlled
captures and ordinary launches keep the previous clip. This does not
change the native far projection or add terrain coverage. Portable
ordering and edge checks are not rendered Apple evidence.

To check the opening paired data before starting the strict renderer:

```sh
swift run --package-path native TailfinMetal --preflight-offline-library "/absolute/path/My Flights" --offline-renderer strict-hdr
```

Unlike the layout check, this resolves the library's default local color and
elevation pair using the live launch decoder. Without Atlas, this is also
the opening pair. With an Atlas catalog present, the report explicitly marks
the choice pending and does not resolve or validate the selected destination.
It reports only the admitted level, grid dimensions and decoded formats,
without paths, coordinates or source fingerprints. It does not read catalog
or preference contents, download data, verify aircraft, or test the GPU.

A strict library may already contain positive observed land classes for its
opening pair. When present as `world/dry-land.json` and `world/dry-land.rg8`,
the renderer can use the original dry-land material, microrelief and local
DEM horizon only on positively classified interior land above the existing
38 m material floor. A positive dry vote requires all four neighboring
samples to be explicitly observed land. Wet, mixed, unknown, texture-edge
or unaligned samples keep their current appearance. This does not change
geometry, water, weather, launch, or strict fallback behavior. It does
not infer land from the absence of water, acquire imagery or classify it.

The optional descriptor has exactly these keys: `version` (1),
`width` and `height` (1024), `scope` (`positive-known-local-scl-456`),
`columns`, `spacing`, `origin` ([east, south] metres),
`chart` (unwrapped Web Mercator zoom-zero northwest and southeast X/Y,
using the opening grid's exact anchor), `demZoom`, `imageryZoom`,
`heightSHA256` (row-major little-endian Float32), `rgbaSHA256` (unchanged
row-major opening sRGBA8), and `maskSHA256`. The separate 2,097,152-byte
row-major RG8 mask uses area-centred north-to-south rows over those bounds:
R is observed water fraction and G is class validity (255 for observed
4/5/6, 0 for unknown; unknown must be RG=0/0). The producer may write
RG=0/255 only when **every** contributing observation is class 4 or 5.
An observed positive water contribution must remain at least one code
after quantization. Unknown is not a dry zero. The older rounded
shoreline fixture is not a compatible source without a verified
conversion from its underlying observations. The runtime cannot
reconstruct those observations from RG bytes alone.
The descriptor binds existing caller-supplied observations; it does not
authenticate their provider or grant rights to them. Keep observations
local, and do not add them to the repository or expose their hashes
through preflight output. An absent, unsupported or mismatched supplement,
or a different or transitioning pair, never selects the material.

If every observation in that exact closed mask domain is positively dry,
strict HDR can also apply the original shared five-tap derivative/mip
footprint to the same held RGB. The mip texture is separate from ordinary
color and comes only from those sealed RGB bytes with clamp-to-edge
sampling and the original linear-light odd-size resampling. This does not
reconstruct raw observations or change imagery sources: the existing
producer attestation still has to cover the entire footprint. One wet,
mixed, unknown, missing or mismatched input, unavailable texture, or missing
matching pipeline leaves the original single-level material intact. The
old positive-interior draw gate still applies, including at the border,
and filtering does not change terrain or lighting order. This bounded arm
does not help mixed coast packs and has no rendered Apple evidence.

A fresh default strict opening may also use one 320² area-centred RGB
raster from the **same already-decoded opening tiles** rather than
enlarging the node texture. The exact whole dry assertion must also
cover the complete source texel boxes at all four edges. The path does
not ask for another tile, change any window budget, paint through a
water/vector overlay, or reuse an alternate, Atlas, reprojected,
updated, or reset scene. It stages at most a 546,120-byte opaque mip
payload and an isolated Metal texture (accepted allocation at most
1 MiB). The exact old node-mip or non-mip path remains the fallback
for any refusal or missing shader variant. This is input and shader
staging for local dry texel detail, not more scenery coverage, stock
imagery equality, or an Apple render result.

On these same admitted dry pixels only, a matched HDR frame can apply
the original altitude-integrated aerial transport once, after the dry
material and before cloud composition. Missing or incompatible aerial
inputs retain the strict dry material alone. The broad terrain haze is
never layered over this path; wet, mixed, unknown, outer pixels and
independent capture/ordinary paths are untouched. The separate [held
Ridge and Golden comparisons](SCENERY-FIRST-PROOF.md#m2-held-view-control-observations)
do not prove this new combination on Apple hardware or justify changing
water: the earlier broad Golden water treatment worsened its error tail.
Cloud shadow on that same confirmed dry land uses only lighting textures
the strict HDR graph can identify. If the original cloud volume deliberately
retains both completed textures during a cloud-top-only change of at most
105 m, the receiver can now keep the real shadows instead of disabling them
until the next bake. Its lookup uses the current cloud height and wind, not
the retained bake height. Pending, failed, moved, partially updated or
otherwise different cache data keeps the pre-existing fallback. This does
not change caching, clouds, unknown or wet terrain, or any flight sensors.

Use a canonical path with no symlinks. This shorthand cannot be mixed with
other launch options; use the individual switches for experimental paths.
No assets are bundled or fetched and no provider configuration is read.

### Fly both aircraft over one offline region

Keep the same library layout as above. Put the two locally decoded, compatible
models at `hangar/sr22t/stock.glb` and `hangar/a350-1000/stock.glb`. Add the
[paired Lofoten surface](LOFOTEN-SURFACE.md) at `world/` and a local
`atlas.json` for the example below. Use the decoded GLBs directly, not the
Draco-compressed source files. Nothing is copied into this repository.

```sh
LIB="/absolute/path/My Flights"
swift run --package-path native TailfinMetal --check-offline-fleet "$LIB" --atlas-place lofoten-islands
swift run --package-path native TailfinMetal --offline-fleet "$LIB" --atlas-place lofoten-islands
```

The first command reads both **stock** aircraft through the strict switch path,
checks formation placement for each against base and detail coverage, and
prints local fingerprints. It does not write preferences, create an album,
contact a provider or render pixels. It does not check every alternative paint.
Without a place ID it checks coverage at the region center, not the whole Atlas.

The second opens the existing Hangar and starts a controllable flight from the
chosen destination. Without the place ID, choose a destination in Atlas (or
start at the region center if there is no catalog). Only locally covered
destinations can launch. Unlike the basic shorthand this opts into experimental
HDR, original clouds, rig and optical materials, cloud shadows, coastal water
and reflections, storm effects, wing lights and synthesized audio. If present,
the optional `audio/` directory supplies authorized local samples and music.
No internet radio or map provider is enabled. The regular HDR fallback policy
still applies. Check a saved photo's receipt for the actual frame path.
The Atlas formation pose is not the separate golden Flyby from
[the capture gate](ACCEPTANCE.md), and a decoded bare model does not contain the
original paint or every external cockpit texture.

Optionally place the same local A350 finish package as `--airliner-paint`
in `hangar/a350-1000/stock-paint/`. The fleet preflight then includes the
finish fingerprint and binding counts. The Hangar labels its stock choice
**Native paint**. Switching to it prepares the textures before installing the
aircraft; switching away clears that finish from subsequent photo receipts.
Omit the folder for raw stock. A malformed package is rejected, not silently
replaced. This does not modify sealed variants or the basic launcher.

## Verified in the cloud

Run `node native/scripts/replay-parity.mjs` from the repository root to
compare the Swift executable with the upstream TypeScript atmosphere,
lateral control, weather, daylight, cloud noise, instruments, terrain lookahead and integrated flights.
This needs Node 22.22+ with type stripping and Swift 5.9+.


`swift run --package-path native TailfinReplay` prints the deterministic
atmosphere replay; add `-- --lateral` for the lateral replay. The Swift package
builds on the cloud host, and the macOS source parses for arm64. Native AppKit
type checking, MSL compilation, and rendering remain separate checks.

- 67 time-step, weather, turbulence and throttle-offset values compared with
  the pinned TypeScript source.
- 124 weather/daylight preset parameters matched exactly. 41,867 stored Worley
  noise samples matched the upstream Float32 voxel bits exactly before GPU
  texture conversion. The CPU port also generates the complete 96³ RGBA base
  volume, 64³ RGBA curl-detail volume and 256² RGBA weather map with all
  4,849,664 bytes matching the
  original. A CPU implementation of the original cloud-field graph matched
  1,152 field values across all six weather presets. The optional Metal path
  uses this graph, original base/weather/detail textures, curved cloud shell,
  fixed blue-noise phase and original multiscale moisture (768 exact CPU checks), but keeps the development 16-step integrator rather than the browser’s temporal render pipeline. `swift build -c release
  --package-path native` followed by `python3 native/scripts/check-cloud-field-msl.py`
  checks the generated Metal expressions via portable Clang. Apple shader
  compilation and GPU filtering are still unverified. The CPU checks cover
  154 exact cloud interval endpoints, 16,384 exact blue-noise bytes, and 16
  exact subpixel offsets. Near/far field and lighting bake kernels are staged
  but not dispatched; 2,184 values independently checked their CPU layouts
  and optical-path math. Temporal jitter/history are not enabled.
- 3,360 lateral readings matched exactly across 480 sequential steps.
- 3,600 propulsion readings matched exactly across 720 sequential steps.
- 532 altitude/atmosphere values and 378 altitude modes matched exactly.
- In direct Swift versus TypeScript replays, 23,040 trajectory and instrument
  values across two 720-step flights matched within 4.55e-13. The fixtures
  exercise both aircraft with heading-hold autopilot, manual override, flap
  deployment, altitude changes, weather, variable time steps and synthetic
  terrain. This does not validate world streaming, route changes or rendering.

Native replay checks 1,632 instrument and terrain-lookahead values against the
browser implementation. Run `swift run --package-path native TailfinReplay --exterior`
for 36 directed exterior camera checks, including terrain clearance and camera damping.
Survey and formation center on the active Swiss waypoint at selection, or use
an untracked forward/downward view off-route. `TailfinReplay --survey-camera`
validates nadir, release and placement of both aircraft and target on screen.

Worldwide Earth streaming, graphical aircraft selection and full models, additional route modes,
full landmark selection and cockpit model behavior, full weather rendering, and live
native validation remain pending. Provider terms must be reviewed separately; see the upstream
[third-party ledger](../docs/third-party.md).

On Apple Metal, the following bounded offscreen check compiles and dispatches
both cloud cache kernels over four 16×16×8 validation grids, reads the results
back, and compares against the CPU field and optical reference. It has not been
run from this Linux environment and is not enabled for interactive flight.

```sh
swift run -c release --package-path native TailfinMetal --check-metal-cloud-cache
```

## Local elevation (optional)

Supply Terrarium tiles you have the right to use. The app does not download,
publish or retain a cache of these inputs. Convert each 256×256 tile to
packed, top-to-bottom RGB bytes **without color conversion** so its channels
still encode elevations. Reference the tiles with this local directory layout:

```text
terrain.json
tiles/<x>-<y>.rgb
```

Example manifest shape (coordinates shown for a synthetic zoom-1 mosaic):

```json
{"latitude":0,"longitude":0,"zoom":1,"spacing":125,"tiles":[
  {"x":0,"y":0},{"x":1,"y":0},{"x":0,"y":1},{"x":1,"y":1}
]}
```

Choose an anchor and enough tiles at a single zoom to cover the 129×129
mesh; spacing is in metres. Inputs with incomplete coverage are rejected.
The resulting mesh drives both rendering and terrain clearance. Outside
that finite mesh, there is no map coverage and the HUD says so.

```sh
swift run --package-path native TailfinMetal --check-terrain /path/to/tiles
swift run --package-path native TailfinMetal --terrain /path/to/tiles
```

The first command runs without Metal and validated synthetic mosaics and
incomplete-coverage rejection on the cloud host. The second needs macOS.

To enable the original Swiss scenic autopilot, use `region: "swiss-alps"`,
`latitude: 46.58`, `longitude: 7.98`, and at least enough mesh extent to cover
its eight waypoints. At `zoom: 11` and `spacing: 450`, provide tile columns
1067–1071 and rows 722–727, inclusive. This exact coverage and rejection of
missing tiles were checked with synthetic elevations, not downloaded Swiss data.
The loader rejects a partial route. The Swiss spawn and geographic offset are from the pinned original.
The route replay matched nearest-waypoint choice, waypoint advance and
heading over 120 samples against the original JS calculations.

For a separate local flight, `region: "norwegian-fjords"` uses anchor latitude
62.12, longitude 7.05; `region: "sf-bay"` uses latitude 37.82, longitude −122.46.
They load only the chosen local grid with the original spawn and heading; their
autopilot holds heading rather than stitching into the Swiss route. All three
presets passed synthetic-mosaic checks; no map imagery is included.

To replace the preview silhouette use an authorized local, uncompressed glTF 2.0
GLB with inline buffers, triangle positions and normals. For Draco-only geometry
matching the original airframes, prepare the mesh **outside this checkout**:

```sh
# In a private directory containing your input. Install the offline converter dependency once.
npm install --ignore-scripts --no-audit --no-fund draco3d@1.5.7
node /path/to/tailfin/native/scripts/prepare-airframe.mjs input.glb decoded.glb
# From the repository root; use light for the Cirrus, heavy for the Airbus.
swift run --package-path native TailfinMetal --inspect-airframe-rig /path/to/decoded.glb heavy --experimental
swift run --package-path native TailfinMetal --aircraft heavy --airframe /path/to/decoded.glb --airframe-rig enabled --airframe-optics experimental
```

The converter does not download anything, overwrite files, or synthesize missing
textures. It retains node hierarchy, materials, UVs and normalized vertex colors.
It accepts only embedded, all-Draco indexed triangle geometry (16-bit indices;
no image payloads, animation tracks, morphs or skinning). The Cirrus canopy and
prop use transparent materials; inspect them in experimental mode just as in
the flight renderer. Preserve source attribution and keep assets local.
Rig admission is not a GPU or visual parity result.

## Rolling terrain assembly

`TailfinCore.TerrainStream` accepts an asynchronous local or caller-authorized
tile provider. It plans bilinear sample coverage across the longitude seam,
keeps a bounded decoded-tile cache, and publishes only complete current meshes.
Missing or superseded requests preserve the last complete window. Run
`swift run --package-path native TailfinReplay --terrain-stream` for the
synthetic coverage, cache, and stale-response checks. The optional interactive `--terrain-stream /path/to/scene` uses the same
provider and promotes a new render mesh only when its shared elevation agrees
with the active mesh. Flight pauses at the edge if local tiles are missing.
The existing fixed `--terrain` and procedural options are unchanged. The Mac
view has not been run, and this mode does not contact a map service.

The file-backed provider reads `stream.json` and `tiles/<zoom>/<x>-<y>.rgb`.
Use your own Terrarium bytes; there is no automatic download. A manifest such as
`{"latitude":0,"longitude":179.999,"zoom":1,"spacing":125}` uses the generic
spawn, while `region` can select one of the documented fixed anchors.
`swift run --package-path native TailfinMetal --check-terrain-stream /path/to/scene`
checks two overlapping complete windows without a GPU. Synthetic files passed;
symlinked, truncated, and missing tile files were rejected.

## Temporal clouds in development

The portable resolve replays nine-tap depth-aware denoising, cubic history,
variance clipping and temporal blending against the pinned original graph.
All 640 RGBA components matched within 6.08e-15 in the analytic-texture and
controlled-projection fixtures. `TailfinReplay --cloud-history` also checks
camera cuts, wind, rebasing, reset and phase wrap. The Metal resolve kernel is
staged, but is not dispatched in the interactive app and still needs an Apple
compile plus a full raw-cloud and scene-distance render pipeline.

The normal adaptive ray loop and raw color/metadata contract are also staged.
Under controlled optical callbacks, 1,584 Swift values and step counters matched
upstream within 7.11e-15, and 1,440 phase/light/radiance values matched within
2.23e-16. The prepared Metal raw kernel pairs with the temporal resolve but
is not enabled; post-composite lightning, windscreen rain, and terrain integration of the
staged full atmospheric renderer remain separate work. The cloud pass stages
its original horizon and air attenuation, and the portable sky and surface
aerial perspective cover 1,152 values matching pinned TSL within 2.14e-13. Near-field IMC/fringe and local wing-light color are
staged; 864 numeric fixtures matched the pinned graph within 2.85e-14. Air shafts, rain-column attenuation and
the premultiplied composite now have staged Metal implementations; the scalar
replay matched 1,152 upstream components within 2.23e-16.

The bounded `swift run -c release --package-path native TailfinMetal --check-metal-cloud-pipeline`
command is an Apple-only source/texture smoke for staged raw, resolve and
composite kernels. It verifies an 8×8 clear fixture stays unchanged and that synthetic normal and IMC clouds change the same texture chain. It does not open a window or
load user scenery. This check is prepared, not run on the Linux development host.

`python3 native/scripts/lint-metal-graph.py` checks vector types for all seven
staged graphics modules with a portable Clang resource shim and verifies the
Swift/Metal raw and resolve uniform layouts. This is not an Apple shader compile.

The portable quality controller exactly matches 1,536 size fields and 83
upstream automatic/manual budget publications. The staged frame scheduler
allows only one graph in flight, promotes only completed output to history,
and clears once after disabling or resizing. Run `TailfinReplay --cloud-frame-schedule`
for failure, stale-completion, resize and reset checks.

`CloudRenderGraph` now binds all three stages to the scheduler and reallocates
raw/resolve targets independently of drawable size. The caller must supply
linear scene distance and both finished cloud caches. `SceneDistanceEncoder`
converts a stored one-sample reverse-Z depth texture to ray metres and a 115 km
sky sentinel. The portable `TailfinReplay --scene-distance` checked 1,536
projected rays and the zero-depth sky case. The interactive view
continues to use the development renderer while Apple compilation and
end-to-end graph presentation remain unverified.

The staged `CloudNativeCaches` owner puts near/far field and lighting bakes
on the same command buffer before raymarch. The portable cache scheduler
checks near-only movement, light-only sun updates, and full invalidation after
failure (`TailfinReplay --cloud-cache-schedule`). Full native cache allocation
remains off until Apple verification.

`CloudScenePipeline` now connects the staged HDR scene, linear depth, both
baked caches, temporal passes and display in a bounded Metal command buffer.
Its scene producer is passed explicitly; the interactive view does not call
it yet. Run `TailfinReplay --cloud-camera-matrix` for the 576 camera basis and
reverse-Z round trips. The palette and atmosphere input replay adds 4,992
linear-sRGB values and 2,856 control values compared with upstream. Both
offscreen Apple gates remain required before the native graph is enabled.

### Named local destinations

Use one root directory with a subfolder named `swiss-alps`, `norwegian-fjords`, or `sf-bay`. Each subfolder needs its matching `region` in either `terrain.json` (fixed) or `stream.json` (rolling), not both, plus the corresponding local `tiles` layout described above. No map or search provider is contacted.

```sh
swift run --package-path native TailfinMetal --check-destination /path/to/destinations swiss-alps
swift run --package-path native TailfinMetal --destination-root /path/to/destinations --destination swiss-alps
```

The headless check runs on Linux and macOS and verifies the same loader the window uses. It rejects mismatched destinations instead of launching another region. `node native/scripts/destinations-local.mjs` exercises all three destinations in both modes using synthetic terrain. The interactive window still requires macOS and Metal. This is a local preset selector, not the global Atlas, geocoding, or shared Flyby links.

The staged HDR path fits its offscreen scene and depth to the existing quality budget before either clear or cloudy rendering, then presents at the drawable’s original size. On a 2× 1000×650 point window, the portable fitting check selects 1412×917 (Performance), 1894×1231 (Balanced), or the full 2000×1300 (High/Ultra). The live default path is unchanged; the Apple GPU presentation and cloud shaders remain unverified.

### Launch at a local geographic coordinate

Pass `--terrain-stream DIRECTORY --start-at 'LAT,LON'` to start at a WGS84 coordinate rather than the local terrain manifest's default spawn. This is a new heading-hold departure, not the Swiss tour. It requires local tiles, wraps longitude from the anchor, and rejects points outside Web Mercator. Nothing is downloaded. Check coverage using `swift run --package-path native TailfinMetal --check-terrain-start DIRECTORY 'LAT,LON'`.

With the same manifest and a local `tiles/` directory (which can be empty), use `--plan-terrain-start DIRECTORY 'LAT,LON'` to list the exact tile paths required for the initial rolling window, including bilinear neighbors across the date line. It does not read tile contents or alter the stream cache. Continuing a flight may require additional tiles.

For a coordinate-only Tailfin `tf:version=1;lat=…;lon=…` code or a link carrying that code, use `--terrain-stream DIRECTORY --flight-place 'CODE_OR_LINK'`, or check the local pack with `--check-flight-place DIRECTORY 'CODE_OR_LINK'`. The app never opens the URL. This imports the coordinate as a departure, not upstream’s cinematic Flyby approach; landmark IDs, framed camera shots and shares with incomplete framing are rejected rather than silently downgraded. Photo capture, the album and social sharing remain separate.

Press **J** when flying with real-world local terrain to copy the current coordinates as a Tailfin place code. Headless export is `swift run --package-path native TailfinMetal --make-flight-place 'LAT,LON'`. Copying does not open a URL, send a message, or capture a photo. Coordinate encoding and antimeridian re-import were exercised on the Dot; clipboard interaction still needs native macOS testing.

### Local photo album and live render receipts

Opt into `--album DIRECTORY`, then press **K** to capture the rendered scene (without HUD), **O** to open the local album folder, or **V** to revisit the newest photo’s location. Each version-1 entry has two PNG files (original and a preview no larger than 560 pixels) plus `photo.json`, made visible together. Revisit restores heading, altitude subject to local ground clearance, weather, daylight preset, camera mode and saved yaw/pitch/zoom. Photos can include exact sun angles, cloud coverage and a geographic framing target. With a local Hangar and a covered local window, the Album can board the other admitted aircraft without changing Hangar preferences. Newly captured local aircraft can record digests of the model and prepared finish; those require the exact admitted local appearance, not a look-alike or replacement asset. A live draft left behind and not saved locally cannot be reopened. Paired regional staging is available with ordinary local terrain, not with a rebased or multi-tier scene. A canceled or refused revisit keeps the selected photo, aircraft and flight location unchanged. It does not reconstruct the elapsed weather time or final pixels. With no album option, rendering retains the existing framebuffer-only path.

Use `--album-list DIRECTORY` to list newest-first metadata, and `--album-delete DIRECTORY UUID` to remove a known entry. This native library is not an IndexedDB importer and does not publish or send pictures. Run `swift run --package-path native TailfinReplay --photo-album` for the portable persistence check. New **K** captures also write a local `receipt.json` in the same atomic save.
The receipt is produced only after the GPU finishes the command buffer containing
the selected scene and readback. It records the actual renderer and fallback,
cloud execution (not merely the selected weather), flight frame and camera basis,
encoded aircraft draws, GLB digest, rig/optics, and the bound terrain grid.
It ties those to the photo UUID, dimensions and SHA-256 of `original.png`.
Old photos without a receipt stay readable. The receipt contains the same
location as the photo metadata; keep it private. It is diagnostic, not signed
or proof of pixel parity, scenery licensing, or that an object was in view.

For a local launch point, compare the nested `surface` entry against
`--check-world-base DIRECTORY LAT,LON` or `--check-world-detail DIRECTORY LAT,LON`.
They return a SHA-256 for the Float32 little-endian height grid and another
for its RGBA8 image. Compare samples, not process-local generation IDs.
The detail query can fall back to base. A mixed or transitioning grid is not
a single-source reference capture. Live HDR receipts require an Apple run.

To open a specific photo rather than the latest, use `--album DIRECTORY --revisit-photo UUID` with the photo’s local terrain pack. The saved aircraft is used if omitted. A mismatched aircraft or an uncovered photo aborts rather than launching a different flight.

### Framed Flyby codes (local terrain)

Use `--terrain-stream DIRECTORY --framed-flyby 'CODE_OR_LINK'` to restore aircraft, initial position/heading and altitude (subject to ground clearance), weather, coverage, sun angles, shot, orbit and optional survey target. The local terrain pack must cover the launch point and provide ground at the subject unless the code specifies its elevation. This uses the original density field; it does not open the link or download terrain. `--check-framed-flyby DIRECTORY 'CODE_OR_LINK'` returns the prepared pose, subject and canonical re-export without a window. The Dot test uses the exact upstream Lofoten example in [sharing.md](../docs/sharing.md) with synthetic local elevations. The original three-second live visual acceptance has not been run on Apple hardware.

**Fly the Lofoten pilot (macOS, offline).** Build the debug executable with
`swift build --package-path native --product TailfinMetal`. Set `WORLD` to your
[paired pilot](LOFOTEN-SURFACE.md), `MODEL` to the authorized decoded A350, and
`ALBUM` to a separate private photo directory. To start in the original
formation view and then take over the controls, run from the repo root:

```sh
code=$(grep '^tf:version=1;lat=67[.]98178;' docs/sharing.md)
native/.build/debug/TailfinMetal --framed-flyby "$code" \
  --world-surface "$WORLD" --airframe "$MODEL" --airframe-rig enabled \
  --airframe-optics experimental --renderer experimental-hdr \
  --ocean-surface experimental --album "$ALBUM"
```

**Optional native paint for a raw A350.** Add `--airliner-paint "$DIR"`
to this interactive launch or the frozen launch below. The directory must
contain a valid `finish.json`; this example deliberately disables sponsor
art and does not reproduce the factory markings:

```json
{"livery":"midnight","airline":{"visible":true,"text":"TAILFIN"},"github":{"visible":false,"text":"pilot"},"x":{"visible":false,"text":"pilot"}}
```

All four keys are required. For visible sponsor marks add the corresponding
authorized `github-mark.path` or `x-mark.path` in the same directory. The
native path rejects missing or altered requested art, incomplete paint UVs,
pre-baked models, or conflicting finish/Hangar flags. It uses the supplied
model's existing UVs and geometry, with one native map for each of Skin,
Wing and Fin plus separate Nacelle and Gold colors. No source GLB is
modified. Exterior photo receipts identify the finish and any requested
sponsor files by SHA-256, separately from the geometry file. The preflight
checks bindings, not the Apple texture upload or visible result.

**One reproducible live-renderer still (macOS, offline).** Use a local
paired world with complete base and detail, a matching authorized rigged GLB
and a new or empty private album. For the [Lofoten pilot](LOFOTEN-SURFACE.md)
use the A350, not the Cirrus. From the repository root:

```sh
code=$(grep '^tf:version=1;lat=67[.]98178;' docs/sharing.md)
native/.build/debug/TailfinMetal --capture-framed-once enabled \
  --framed-flyby "$code" --world-surface "$WORLD" --airframe "$MODEL" \
  --airframe-rig enabled --airframe-optics experimental \
  --renderer experimental-hdr --album "$NEW_ALBUM"
```

Add `--ocean-surface experimental` for local water. Prefix the arguments with
`--check-framed-capture` to resolve and hash the exact inputs without rendering
or writing to the album on either host. It will report `rendered: false`.
The actual still uses the flight renderer with input and movement frozen, the
base-resolved subject and a sealed detail pair. Eight successful HDR warmup
frames precede one shutter frame. Missing draws, fallback, GPU or storage
failure, or a timeout are failures, not successful photos. A saved UUID and
its receipt identify that frame only, not sustained flight or visual parity.

On local real-world terrain, **Shift+J** copies a framed Flyby of the current flight. It includes the current conditions and the subject’s resolved elevation when available. No host is visited and the app does not send the code anywhere. The headless Lofoten fixture compares the pinned code, exact canonical re-export, and actual flight-state re-export (which adds its known subject elevation).

### Optional flight sound

Launch with `--flight-audio enabled`, then press **U** to start or pause the Mac audio engine. The procedural fallback uses wind, fan harmonics and a piston surrogate. Supply an optional `--audio-directory DIRECTORY` containing local `piston.mp3` and/or `cabin.mp3` you are entitled to use; either can be omitted. These clips use the upstream overlap loop. No recordings are fetched or bundled. Ordinary launches stay silent. With audio explicitly enabled,
`--audio-unlock original-browser` optionally starts the local effects engine
on admitted in-flight pointer/key interaction. No restart after deliberate
mute; no action from text input or headless frames. Explicit U and the
ordinary audio defaults are unchanged. The existing internet-radio setting
is independent; no station is selected by this switch.

`node native/scripts/audio-controls.mjs` compares the actual upstream listener/airframe parameter calls and looped PCM on the Dot. For cockpit isolation, piston, wind, IMC, warning, stereo glazing, thunder and the remaining differences from Web Audio, see [flight soundscape](FLIGHT-SOUNDSCAPE.md). The portable probes do not verify native AV playback.

With audio enabled, **B** cycles the original radio preset IDs and **−/=** adjusts station volume. To start one explicitly, pass `--radio first-light` with `--audio-directory DIRECTORY` and supply your own `first-light.mp3`; other presets use their matching IDs. By default all stations are local, with no network fallback. Only with the separate `--internet-radio enabled` option do the five selected live presets open their original third-party streams (e.g. `--radio swiss-jazz`); the four studio presets can use [locally prepared Swift performances](FLIGHT-SOUNDSCAPE.md#offline-studio-programs) instead of MP3s. See [live stations and privacy](FLIGHT-SOUNDSCAPE.md#live-stations-off-by-default). Playing radio ducks aircraft effects. The Dot oracle checks the pinned catalog and transport state, not AV device output.

A rights-cleared local `flaps.mp3` in the same directory adds a transient on A350 flap selection changes; it is silent on SR22T and when the file is absent. Headroom and mixer topology still differ from browser playback. See the [parity matrix](PARITY.md) for what remains.

### Experimental HDR renderer

Use `--renderer experimental-hdr` on macOS to try the separate HDR scene/depth/cloud-cache/raw/temporal/composite/display path. It uses the original density field and a Balanced allocation budget, with no inline cloud double draw. Clear scenes bypass cloud bakes. It allows one HDR frame in flight; init, encode or command failure returns to the existing renderer, discarding incomplete encodes. `--renderer legacy` is the default, with no HDR work or budget change. The display uses a basic linear-to-sRGB transfer rather than claiming Three’s ACES curve or pixel identity. The Dot ran `TailfinReplay --live-hdr-plan` and Apple-target Swift syntax; actual Apple shaders, output and performance are still unverified.

Local aircraft supplied with `--airframe FILE.glb` can include opaque baked liveries as glTF `COLOR_0` (normalized uint8/uint16 or Float32), multiplied by the material’s base-color factor. Embedded affine node matrices, nonuniform normals, and mirrored transforms are supported. The loader also supports embedded PNG/JPEG base-color textures with TEXCOORD_0, glTF sampling and optional alpha masks. Image dimensions/bytes are checked before native decode. Other PBR maps, alpha blending, skinned/morph geometry, external buffers and Draco are not supported. Apple image decode and GPU rendering are unverified. `node native/scripts/embedded-materials.mjs` checks the portable material path. `node native/scripts/livery-glb.mjs` checks synthetic authored liveries and invalid imports without requiring aircraft assets.

Use `--list-airframe-clips FILE.glb` to list supported embedded clips, and `--airframe FILE.glb --airframe-clip 'Name'` to loop a selected clip on the simulation clock (pauses with the flight). Supported tracks: rigid translation/rotation/scale with LINEAR or STEP interpolation; rotation uses shortest-path normalized quaternion interpolation. No clip is played by default. Unsupported tracks are not listed, and requesting such a clip fails rather than playing a different animation. Skin/morph curves, cubic splines, original control-driven rig bindings and native display validation remain outstanding. `node native/scripts/rigid-clips.mjs` checks authored clips and invalid inputs.

A unique `Pilot_Eye_Anchor` in a local GLB supplies the cockpit eye point in the model’s rest pose, including parent transforms, as in the original rig. Missing/ambiguous/unbounded anchors fall back to the existing development view. No skinning is implied.

Use `--inspect-airframe-rig FILE.glb light|heavy` to see the source control nodes recognized in a local static/skinless model. To drive them in flight, use `--airframe FILE.glb --aircraft light|heavy --airframe-rig enabled` (exclusive with `--airframe-clip`). Cirrus uses original neutral Euler offsets for prop, ailerons, elevator, rudder, flaps, yokes and throttle lever. Airbus uses rotor Z and each local `extras.hinge` axis for its panels. Missing parts are reported; absent assets are not bundled or downloaded. Wheels remain static because neither upstream rig animates them. The portable oracle checks prop blur opacity and lighting amounts, but native blending/emission remain separate. No Apple window or original production asset was tested.

### Local flight deck

`--flight-hub DIRECTORY` opens the native local destination/aircraft picker before launching a flight. It uses the same named terrain folders and bounded manifest admission as the command-line launcher. `--flight-hub-inventory DIRECTORY` lists the known destinations and which have matching local manifest headers, without reading tiles or opening a window. Terrain coverage is checked on launch; the full original Flight Hub, worldwide Atlas and aircraft preview pages are not ported by this picker. AppKit display is unverified on the Dot.

### Searchable offline Atlas

Generate a local language pack from the pinned upstream source (no network access or bundled maps):

```sh
node native/scripts/export-local-atlas.mjs fr /path/to/new-atlas.json
swift run --package-path native TailfinMetal --atlas /path/to/new-atlas.json --terrain-stream /path/to/local-terrain
```

The picker preserves upstream names, search ranking, aliases, featured order and continent/ocean/category filters across 13 locales. The selected place uses the original formation-overflight setup and must pass local terrain validation. A catalog entry is not a claim that tiles are available. Use `--atlas-place ID` with the same flags to skip the picker; `--atlas-search CATALOG TERM FILTER` (empty filter for all) and `--atlas-check CATALOG TERRAIN ID light|heavy` work headlessly. The catalog exporter only reads the pinned Git object. Data and provider terms remain separate; no catalog copy, tile imagery, credentials or downloaded artifacts are shipped. The app never accesses a geocoder or preview imagery. AppKit native display still needs Apple validation.

Add `--atlas-state /path/to/preferences.json` to enable saved places and the 24 newest unique recent choices across launches. State stores only catalog IDs and is opt-in, local, and separate from browser storage. As upstream does, Recent records a selection when Fly is chosen, not a proof of available terrain or a completed visit. `--atlas-preferences FILE show` lists the local state and `--atlas-preferences FILE clear-recent` clears only recent choices. Neither reads the browser’s private data.

The Atlas picker offers **Fly here / Chase**, **Survey**, and **Formation**, using the pinned source’s separate direct and formation approaches. Use `--atlas-place ID --atlas-mode chase|survey|formation` to choose without the picker, or add the mode to `--atlas-check` to verify the same approach headlessly. Existing local packs still launch in Formation; regenerate a pack to use Chase and Survey.

### Paired local world imagery and elevation

Use `--world-surface DIRECTORY [--start-at LAT,LON]` to fly a user-supplied paired surface. No provider or imagery URL is contacted. The directory contains `surface.json` with `latitude`, `longitude`, `spacing` (metres), `baseDEM`, `baseColor` and optionally both `detailDEM` and `detailColor` zooms. Place decoded 256×256 RGB files at `elevation/Z/X-Y.rgb` (Terrarium) and `imagery/Z/X-Y.rgb` (sRGB). No generated terrain or sea-level substitute is used on this path.

The native source starts on complete base coverage, tries configured detail while low, and cross-fades a complete replacement pair over overlapping grid samples. Missing detail retains real base; missing replacement data retains the last useful footprint and the flight stops advancing at an uncovered edge. `--check-world-surface DIRECTORY LAT,LON` reports which real levels and pixel were loaded, or fails without coverage. The portable tests cover injected cancellation, LRU reuse, seam coverage, real coarse/detail replacement and 60 exact upstream detail profile thresholds. Actual Apple textured output and the upstream broad cascaded profile/provider behavior remain unverified or separate; this is an opt-in fixed-footprint local pair.

`--plan-world-surface DIRECTORY LAT,LON` lists the exact base/detail RGB file footprints without opening tiles. Missing detail in the report means no detail level was configured or its requested footprint exceeded the bound. The Atlas and framed Flyby can use `--world-surface DIRECTORY` instead of `--terrain-stream`; `--atlas-world-check CATALOG DIRECTORY ID AIRCRAFT [MODE]` validates the same paired local base and precomputes the pose. The app never substitutes records from a provider when imagery is absent.

### Showcase frame plan

Use `swift build --package-path native` and `native/.build/debug/TailfinMetal --showcase-plan examples/lofoten.json 60` to inspect the frame schedule without rendering, encoding, accessing a provider or opening a window. The portable oracle `node native/scripts/showcase-plan.mjs` checks the original Lofoten, Yellowstone and Manhattan plans against the original browser director (1,971 frames). This command does not produce a video.

Use `native/.build/debug/TailfinMetal --showcase-preflight PLAN.json ATLAS.json SURFACE_DIR 60` for a single authored overflight with local Atlas and paired detail elevation/imagery. Both layers must cover the requested span, the landmark, and the flight path; base imagery or retained terrain does not qualify. The command emits deterministic native flight/camera poses, not video or upstream pixel parity. `node native/scripts/showcase-preflight.mjs` exercises Lofoten, Yellowstone and Manhattan with generated local test tiles; no terrain imagery or generated catalog is bundled. Multi-cut plans remain inspectable via `--showcase-plan` but are not supported for pose preflight. The preflight itself does not draw or encode; the separate experimental recorder is described below.

### Timed courses

Add `--timed-course FILE.json` to a native launch that loads real local geographic terrain. The file uses the original shape, `{"limitSeconds":90,"gates":[{"lat":46.5,"lon":8.0,"radiusM":250}]}`. The HUD reports phase, crossed gates and recorded simulation time; resetting the flight restarts the course. Pausing or waiting for unloaded terrain does not advance flight/course time. No network or scoreboard is involved. The portable `--course-replay FILE.json` additionally accepts an object with `course`, `start` and `samples` (`dt` plus `position`) and emits initial and per-step status. `node native/scripts/timed-course.mjs` compares 3,274 transitions against upstream, including antimeridian sweeps and deadline clamping. Apple window/HUD execution and visual gate markers have not been verified or added, respectively.

### Experimental native showcase export (not Apple-runtime verified)

On macOS, the opt-in source entry point is `TailfinMetal --record-showcase-experimental PLAN.json ATLAS.json SURFACE_DIR AIRFRAME.glb NEW_OUTPUT.mp4 60 1280 720`. Provide the applicable locally supplied aircraft GLB, local Atlas, and complete paired detail sources. It uses the verified single-overflight pose sequence, fixed output dimensions, and the native Metal draw callback; the writer reads the actual finished drawable into one bounded staging buffer and streams H.264 into a private sibling directory. It checks the completed stream’s dimensions, duration, frame count and timestamps before linking at an unused destination. No web app, network, fabricated views, audio, watermark, or upstream parity claim. This path has been syntax-parsed for Apple and its scheduling/cardinality tests ran on Linux; the Metal and AVFoundation code has not been Apple SDK typechecked, compiled, or executed. Mac-only export must still pass an actual three-second take and reopen check before use. `TailfinReplay --showcase-export-policy` exercises 180 valid frames and 728 rejection cases.

For a separately covered HDR archive, `--video-raster original-ultra` admits
full-size export up to the original 3840 × 2160 pixel budget (with native
texture-axis and safety bounds); it also supports the matching portrait
shape. Supply the archive as the optional positional argument after height,
then the flag. The renderer requires the actual Ultra scene color and depth
and the drawable to match those dimensions on every recorded frame. A
smaller render upscaled into 4K or a legacy fallback does not qualify. The
portable `node native/scripts/showcase-video-raster.mjs` checks dimensions,
readback and failure paths against the pinned source. GPU memory, AVFoundation
output and stock x264/quality equivalence are not established by these checks.

For a covered HDR export, `--ffmpeg /absolute/path/to/ffmpeg` optionally uses
an existing local FFmpeg with libx264, not AVFoundation's encoder. It sends
one lossless PNG per completed Metal drawable using the pinned source's
x264 push, silent Rec.709 profile, rate cap, GOP, and fast-start settings.
The temporary file is linked at an unused destination only after verifying
its actual video dimensions, duration and every frame timestamp. The option
never installs anything, contacts a provider, uses custom shell arguments,
or changes the default writer. On that same covered path, add `--fast`
to opt into the original JPEG draft pipe. The native file uses ImageIO
at nominal 0.98 quality to encode one completed drawable as JPEG, and
uses the original MJPEG pipe with the same x264 output options. It
refuses wrong-dimension, invalid and concatenated input frames and
cannot silently fall back to PNG or AVFoundation. This does not claim
byte-identical Chromium JPEG compression, matching speed, an Apple
capture, or watermark support. Without `--fast` the source pipe is still
lossless PNG. `node native/scripts/showcase-draft-jpeg.mjs` runs the
original and native local JPEG-pipe plans on the same synthetic inputs.

The covered multicut path separately supports
`--director-cloud-phase original-browser` for plans with explicit
Atlas overflights, original region destinations or covered
`teleportToLocation` coordinates and Alpine resets, with exactly one
geographic reset per relocation frame. A single tuple of effective
weather, cloud coverage and solar settings feeds native flight, lighting,
and cloud sampling. The optional original `setAtlasWeather(true|false)`
cue changes only whether the next Atlas overflight selects its catalog
conditions. Manually setting weather, light or coverage disables
automatic arrivals until it is opted back in or the recorder resets.
The native phase uses the source's geographic reset and preserves all
six original settle steps on an eligible Atlas arrival or each explicit
weather edit, then follows the original clamped warmup and picture clock.
The same covered path now measures cloud density at the aircraft before
each warmup/export flight step, using independent pre-step wind, hero
and animated cloud-height inputs and the original CPU texture probe.
That value drives turbulence and is reported as `originalBodyCloud`
in covered preflight controls; it is neither the rendered cloud alpha
nor the camera's smoothed exposure probe. A clear scene has zero
body density; full IMC uses the source 0.96 before flight. This does
not claim the GPU's moving cloud history as validated.
The covered HDR draw uses the distinct **post-step** column height for
each warmup and picture, including the original high-coverage Golden
Cumulus rise. The same encoded field must report the planned height
and wind before output is admitted; the live and legacy renderers
still use their previous column inputs. The cross-source test verifies
the planned CPU values, not a rendered Apple readback.
The covered path also preserves original texture-history invalidation
for repeated shot cues and light changes of at least 1° elevation or
more than 2° azimuth. It evaluates each ordered cue, not just the net
change, and resets only history before the cut's first draw without
restarting the cloud sample clock or a repeated shot's camera pose.
The phase report also exposes ordered camera cues before every draw:
geographic resets are distinct from the six original weather-settle
inputs, with each step's own wind, hero, cloud height and conditions.
A settle before the first admitted geographic origin has no claimed
field sample. With the additional `--director-camera-cloud original-browser`
option on a covered HDR director take, six pre-cut settles sample the
previous completed camera, then each native draw samples the actual
new eye. The source CPU filter drives cloud resolve and rain response
without substituting the aircraft/body density. Startup refuses when
in-cloud settling needs a previous eye that has not been admitted;
the default recorder still uses its previous path. Reported linked
portable results establish cue/filter/admission behavior, not rendered
Apple pixels or source pre-roll equivalence. The separate
`--director-display original-browser` switch requires that camera path
and `--video-raster original-ultra`. For example:

```sh
TailfinMetal --record-showcase-director-experimental PLAN.json ATLAS.json SURFACE_DIR AIRFRAME.glb NEW_OUTPUT.mp4 60 2000 1300 ARCHIVES \
  --video-raster original-ultra --director-cloud-phase original-browser \
  --director-camera-cloud original-browser --director-display original-browser
```

This feeds the same staged camera sample into the original Three.js r187
ACES/sRGB drawable transform on every covered draw. A missing sample or
legacy fallback aborts the take. The default, codecs and audio behavior
are unchanged. The display switch does not enable original bloom by
itself. Add `--director-bloom original-browser` to that command to
use the original five-mip bloom before ACES. Both drawable axes must
be at least 32 pixels, and every encoded chain must match the planned
sizes exactly. This does not enable the browser's airframe-only FXAA
or verify Apple pixel values and decoded movie color. Separately,
`--director-sky original-browser` requires original cloud phase and
the full Ultra raster. It enables the original daytime sky, cirrus and
celestial backdrop in covered views using that frame's eye, light and
weather. It neither depends on the display/bloom switches nor labels
missing terrain as sky. The independent `--director-terrain-aerial original-browser`
uses original height-dependent aerial perspective on the covered packed
terrain, with that frame's eye and weather. It too needs original phase
and the full Ultra raster. Missing packed tiers or an unbound HDR terrain
pass abort the take. `--director-terrain-sun original-browser` separately
uses the source mountain-horizon shadows from the same admitted 1024²
packed middle DEM, including when the optional mapped scene pack is
absent. It needs phase and Ultra, not the sky/aerial/display switches.
It uses no coarse shadow grid and preserves the old mapped-scene path.
`--director-land-climate original-browser` likewise uses phase and Ultra.
It derives the original latitude-dependent land tint from the current
packed cut's actual aircraft position, even without mapped water. It
refuses a missing geographic chart and leaves water's own control intact.
`--director-ground-light original-browser` selects the separate original
surface sun input: the weather scale and dusk ramp without applying
camera sun-visibility a second time. This feeds captured packed terrain
and mapped water, not sky or aircraft lighting, and does not change the
independent mountain-shadow option.
`--director-cloud-shadow original-daylight` enables the original
sunlit cloud receiver on the admitted packed ground even without a
mapped scene pack. It uses the current near/far cloud caches and actual
packed height on the same draw, with a neutral receiver when clouds
are disabled or the solar direction is not above the horizon. Original
phase and Ultra are required; the daylight-only option refuses any
cue below −4°. Use `--director-cloud-shadow original-browser` to
share the original daylight/lunar key across the volume cache, resolve
and packed ground. If every packed cut includes the required mapped
receivers, its cloud reflection can use those same field/light
textures and key on the same draw. Mixed or stale mapped inputs are
refused. Harbor geometry, ordinary sun/glint and film encoding are
unchanged.
`--director-geometric-bump original-browser` starts procedural land
micro-relief from the original flat rasterized triangle normal, not
from the packed DEM macro normal. It needs phase, Ultra and three exact
packed elevation tiers on each cut/draw. The packed normal still drives
classification and the macro light; resolution, terrain geometry,
coverage and water optics do not change.
`--director-thermal-basin original-browser` restores the source Midway
Basin tint and steam *after* mapped land/water/night composition and
before aerial perspective. It requires original terrain sun, ground
light and cloud shadow, with the entire 280 m receiver covered by the
current detail DEM/imagery window. Unrelated cuts remain unchanged;
a take with no fully covered basin refuses. This uses the caller's same
authorized source photography, no inserted stock color map.
`--director-night-lights original-browser` plans the exact local night
mosaic once for each mapped cut that needs it. It can cross dusk/dawn
within one cut: the planned source y < 0.064 load guard does not change
the terrain shader's existing y < 0.025 display guard. It rejects missing,
wrong or stale indexed tiles rather than filling them. A daylight-only cut
does not read extra night tiles. Original phase and Ultra are required.
`--director-exterior-precipitation original-browser` applies the available rain
and vapor meshes using the original covered camera response and independent
wrapped motions. Geographic resets and clamped weather settles advance
the source particle boxes even when not visible. Current exterior draws
use the current admitted flight velocity and camera cloud density; the
next state is kept only after the same HDR command completes. Original
camera response and Ultra are required. This does not opt in cockpit glass,
lightning, or any new weather asset.
`--director-spectral-water original-browser` admits the original
spectral water receiver when packed photographs and elevation are
fully supported even beyond the contributing vector sheet or middle
tier. It uses the same measured source color and DEM, not a new ocean
apron. Incomplete or faded base data never qualifies. Original phase,
Ultra and the complete mapped archive on every cut are required.
`--director-city-aerial original-browser` shares the actual covered
scene's terrain aerial state with its HDR building pass after material
lighting. It requires original terrain aerial perspective and complete
mapped archives with nonempty admitted city geometry in at least one
cut. It changes neither building geometry nor harbor/shadow placement.
`--director-city-curvature original-browser` independently applies
the pinned source eye-relative Earth dip to covered indexed building
vertices and their solar-height caster. It uses the same current eye
already used by the covered harbor mirror. It does not change
terrain anchoring, geometry catalog, shadows' refresh policy or
facade lighting. It requires a mapped take with real admitted
building geometry, original phase and Ultra.
`--director-city-shadow-focus original-browser` separately places the
solar-height atlas at the cut's locked `cityFocus` from its index, not
at the aircraft. The ground elevation is the original CPU bilinear
sample from the first fully admitted detail, middle or far Float32
DEM, after the same coastal shelf adjustment; its value is clamped
to sea level before the existing six-metre map snap. No outside-grid
provider fallback or missing render binding is allowed. Original phase,
Ultra and a complete mapped take with buildings are required.
`--director-city-shadow-cadence original-browser` further requires the
two preceding shadow shape/focus factors and an original geographic
reset on every later cut. It refreshes the actual atlas at the source
0.42-second or solar-vector threshold and holds its exact completed
projection between refreshes. The visible geometry still uses this
picture's eye. A failed or partial GPU command cannot seed the cache.
The option refuses a same-origin secondary cut with no original
cache-invalidation evidence.
`--director-city-priority original-browser` selects the original
height/footprint order and first overflow at 22,000 logical vertices
per covered tile, rather than relying on PBF record order. Same-weight
ties keep their file order. This applies only to admitted covered
footprints: the current native seam-owner check, validated local DEM,
overall geometry safety cap and shared city geometry consumers stay in
place. It does not replace provider data.
`--director-city-roof-plant original-browser` additionally ports the
regular mapped rooftop equipment on the currently admitted shells.
It requires original city priority, packed grounding and height fade.
As in the source, up to 42 eligible per-tile candidates are reserved
before physical fit. Supplies stay within the original fit circle,
keep tile-local wall normals and authored vertical material height,
and join the same visible, shadow and mirror geometry. It does not add
authored landmarks, expanded native caps or verified Apple pixels.
`--director-city-manhattan original-browser` separately admits the
original Empire State and One World Trade Center tower geometry from the
already-checked recipes on a locked covered city focus. It requires the
mapped priority, grounding and height options. It replaces overlapping
admitted footprint geometry only where the source tile's own exclusion
radius applies and requires real packed terrain at the tower's authored
datum. Both towers use the same visible, caster and harbor mesh.
`--director-city-manhattan-material original-browser` separately binds
the source tagged glass, diffuse materials and floodlit/dusk response
using the authored surface data. It requires the original covered
roof/street/illuminant path and uses the same geometry and photo inputs.
The old landmark tint is retained in a reflection without the selected
original reflected-photo material.
`--director-city-authored-material original-browser` selects that same
source custom surface for other covered original landmark geometry:
monuments, all bridges, or the independent Brooklyn arm. It requires
the complete covered city roof/street/illuminant inputs, retains the
source packed RGB and original datum, and does not style ordinary city
shells. Reflection uses the custom branch only with the selected
original reflected-photo inputs. Scoped portable linked receipts
include the 58,188 Singapore monument and 70,140 Golden Gate vertices;
actual Apple material appearance remains unverified.
`--director-city-brooklyn original-browser` independently admits the
pinned Brooklyn Bridge deck, towers, cables and beacons at source sea
datum, not a local terrain elevation. It requires original mapped city
priority, grounding and height support. The exact whole bridge span
must be covered by the packed elevation tiers. Only the original
bridge-radius footprint duplicate is omitted; the existing bridge
mask and custom bridge shading remain unchanged.
`--director-city-bridges original-browser` extends that same measured
sea-datum geometry admission to all four stock bridges: Brooklyn,
Tower Bridge, Sydney Harbour and Golden Gate. It uses the locked
source city focus and complete packed span for each admitted bridge,
shares the actual caster/visible/mirror mesh, and does not double-add
Brooklyn if both flags are selected. Golden Gate has zero source
footprint exclusion radius; it never removes a mapped footprint.
The portable `node native/scripts/check-covered-bridge-family.mjs --sealed` probe
compares the exact source recipes and all four complete local raised-DEM archives.
`--director-city-monuments original-browser` keeps the other original
authored skyline models distinct from ordinary tile priority. Local
footprint exclusion, ground or sea/beacon placement, and authored rest
height all use the pinned source model. A separate bounded 160,000
authored-vertex allowance does not grow the 120,000 ordinary city
allowance. The linked synthetic Singapore archive proves 58,188
authored draw vertices fit alongside 66,000 ordinary draw vertices
across two full priority tiles, which would exceed the prior aggregate
ceiling. This is locked local cut evidence, not rendered live-city
admission, true provider coverage, or tested Apple appearance.
`--director-city-shrink original-browser` independently applies the
original frozen survey distance and building-height fade to admitted
mapped footprint heights. Visible, shadow and harbor passes share that
one changed mesh. The visible and reflected material keep their
authored local height even as geometry contracts, so windows and
floor coordinates are not rewritten by the fade. Original phase and
Ultra are required. This option
does not substitute different footprints, change terrain anchoring,
add landmark or roof geometry, or alter the city tile catalog.
`--director-city-ground original-browser` independently anchors those
footprints to the same half-float elevation, endpoint sampling and
three-tier feather used by terrain, clamped at sea level. It requires
sealed packed base support at each site and does not synthesize an
outer shelf or new buildings. It changes one shared mesh for visible,
shadow and harbor passes; solar atlas focus still uses its separate
original CPU DEM rule. Original phase and Ultra are required.
`--director-city-irradiance original-browser` separately applies the
same frame's admitted original terrain sun, sky, horizon and
lightning to the visible indexed building faces. It requires
`--director-ground-light original-browser` and fully mapped city
geometry. It does not change the reflected city's lighting, roof
photographs, or the older facade material when omitted.
`--director-city-roof-photo original-browser` independently uses the
same committed 4,096² sRGB middle and detail photo maps already bound
by packed terrain. It reads middle mip 0 and detail mip 0.4 and mixes
them by the original detail feather and roof/glazing term. It refuses
incomplete, unsealed or mismatched city/terrain resources. No new
imagery is fetched. `--director-city-street-reflection original-browser`
also samples the same detail atlas at the original raw UV and mip 1.6
for the visible glass street reflection. It requires the covered city
curvature, irradiance and roof-photo options and reuses their geometry,
palette and bound textures. Local paired facades keep their existing
endpoint sampler, and the harbor mirror material is unchanged.
`--director-harbor-wet-gate original-browser` independently gates the
covered harbor pass from the indexed vector surface tiles. Like the
original, a red value above 127 at any sampled 107th pixel is required:
a dry, off-stride or non-red value does not arm the mirror. The result
is bound to the current cut with existing geometry, visibility and
altitude gates. Original phase and Ultra are required, and unknown
masks or an unavailable selected pass are rejected.
`--director-harbor-irradiance original-browser` also supplies the
regular reflected city material with the same current HDR sun, sky,
horizon and lightning palette. It requires original visible-city
irradiance and harbor wet activation with at least one wet cut and
admitted indexed buildings. The old reflected shadow, photographic
layers and aerial transfer are not changed by this factor.
`--director-harbor-photo original-browser` independently binds those
same validated packed middle/detail textures to the reflected city
material, using the position of the actual mirror eye for the street
ray. It requires the covered visible street path and original wet
harbor irradiance. It does not replace imagery or alter reflected
shadowing or aerial transfer.
`--director-harbor-solar original-browser` samples the exact current
city-solar atlas in the reflected facade at its curved world position.
It requires the reflected photo option plus the original complete city
survey focus and solar cadence. After any due caster draw, the mirror
uses the same atlas and parameters as the visible city in the same
command buffer; a valid retained atlas keeps its original parameters.
Below the source solar cutoff the receiver stays unshadowed. This does
not add reflected cloud attenuation or aerial perspective.
`--director-harbor-aerial original-browser` adds the original finished
city radiance transfer to the same covered mirror before the water
draw. It requires the reflected photo and visible city aerial options;
solar and aerial can be selected independently. The haze uses the
actual unmirrored atmospheric eye, while glazing still uses the mirror
eye. The A/B changes neither geometry nor cloud-cache scheduling.
`--director-harbor-cloud-shadow original-browser` is a separate opt-in
requiring reflected solar shading and the original mapped volume key.
As in the browser, the mirror is encoded before the cloud bake and
samples only the last successfully produced light-cache placement, using
the current wind, light direction and vertical weather bounds. The
visible scene continues to use its existing current-bake path. Disabled
clouds remain unshadowed, and a due cloudy mirror without a known prior
cache refuses rather than sampling new or uninitialized data. Actual
Apple cache synchronization and appearance are not yet verified.
These options do not extend terrain coverage or verify Apple pixels.
Geographic wind/hero state is isolated from terrain, water, and
kinematic coordinate origins.
Unknown region cuts or missing local archives fail before export. Leave the option off to
reproduce the prior native weather behavior; the legacy path does not
accept the new Atlas policy cue silently.

`TailfinMetal --showcase-cloud-phase-plan PLAN ATLAS FPS` reports
planned wind/hero states without loading terrain imagery or rendering. It reads the
caller-supplied local destination catalog.
`--showcase-director-preflight PLAN ATLAS FPS ARCHIVES --director-cloud-phase original-browser`
also verifies admission of a complete covered terrain take. Append
`--director-camera-cloud original-browser --video-raster original-ultra --director-display original-browser`
to validate camera startup and report the planned display choice. Add
`--director-bloom original-browser` to include its planned bloom choice.
The independent sky path only needs phase, Ultra and
`--director-sky original-browser`; use `--director-terrain-aerial original-browser`
and/or `--director-terrain-sun original-browser` and
`--director-land-climate original-browser` or
`--director-ground-light original-browser` for the planned ground effects.
Add `--director-cloud-shadow original-daylight` for a daytime
cloud-shadow plan, or `original-browser` for a supported lunar
take with complete mapped cuts or no mapped cuts. Add `--director-geometric-bump original-browser`
to admit the planned geometric bump path. The independent thermal-basin option additionally reports exactly which accepted cuts cover its receiver. These graph options use the same admission as export and may be
reordered. Preflight writes no movie and
does not admit a drawable.
The source oracle is `node native/scripts/check-showcase-cloud-phase.mjs`. The
director's Open Ocean region resolves to the original Bora Bora Atlas
point. Unlike an automatic Atlas overflight, it keeps current conditions
until the plan changes them. It needs a complete local archive at that
point, and does not change the ordinary live region picker. Direct
coordinate cuts take a label and geographic fix, with optional heading
and recommended altitude. Without the recommendation they use the
currently selected altitude; earlier and later altitude cues retain
their source ordering. The spawn inspects the admitted terrain to
choose the source safe altitude. Like the original basic teleport, it
does not trigger automatic Atlas weather. The destination needs a real
complete local archive and unsupported/multiple relocations fail before
any render. This does not add online geography.
An original `reset` cut returns to the Alpine circuit using its fixed
46.58°N / 7.98°E chart, nonzero regional spawn and stock conditions.
It preserves aircraft, clears controls to autopilot/zero flaps, keeps the
recorder's clock, and settles the reset cloud field without advancing
flight. A complete local archive is still required at this chart.
This matches the explicit weather-coordinate schedule, not the whole
browser prehistory/temporal render, recorded imagery, or an Apple run.


On a machine that already has FFmpeg and ffprobe, run
`node native/scripts/showcase-x264-pipe.mjs` (set `TAILFIN_FFMPEG` and
`TAILFIN_FFPROBE` if they are not in `/usr/bin`). The portable fixture
compares actual locally streamed PNGs and MP4 bytes with the original
encoder command. The end-to-end Metal-to-PNG-to-MP4 path and Mac playback
remain to be tested on Apple hardware.

### Import a local aircraft finish

`TailfinMetal --inspect-aircraft-finish heavy FINISH.json [AIRFRAME.glb]` reads the upstream raw finish shape, computes tail initials, and optionally reports which named surfaces were recolored without opening the renderer. Opt in to live accents with `--aircraft heavy --airframe AIRFRAME.glb --aircraft-finish FINISH.json`. The three eligible A350 palettes replace only the local GLB's exact `Nacelle` and `Gold` base-color factors; importer rejects an explicit request that binds neither. If omitted, the original asset remains unchanged. Procedural skin/stripe/mark rendering and Hangar editing were not ported by this change. `node native/scripts/aircraft-finish.mjs` checks 178 original finish normalization cases, all three eligible palette accents, and unrelated materials using an authored synthetic GLB. No actual licensed airframe data is bundled or needed for this check.

### Local procedural livery and custom markings

Use a local Chromium executable with `node native/scripts/bake-local-livery.mjs CHROME sr22t|a350-1000 FINISH.json BASE.png|- NEW_PAINT_DIR`. Cirrus requires a separately supplied local copy of its original fuselage PNG; A350 uses `-`. The baker executes only the pinned upstream paint recipes in a temporary offline Chromium profile. Use `node native/scripts/apply-local-livery.mjs PAINT_DIR AIRFRAME.glb NEW_AIRFRAME.glb` to bind verified maps by their original material names onto an existing UV-mapped, uncompressed local aircraft; then start the native app with `--airframe NEW_AIRFRAME.glb` and the relevant aircraft selection. No web renderer runs in flight. No generated images or source asset are included. A350 binds Skin/Wing/Fin; Cirrus binds the fuselage and reports any unbound decal sheets. Wing sponsor sheets need matching preauthored masked decal geometry: the original Cirrus projection, transparent blend and wheel-spat UV edits are not generated by this step. Text uses the local Canvas font stack. Keep the input GLB and the raw finish separately to regenerate builds. `node native/scripts/livery-paint.mjs CHROME` checks the pinned real recipes for both aircraft, verified GLB texture content, custom/hidden marks, and rejects altered files, symlinks and overwrite attempts. Apple texture decoding/glTF rendering remains unverified.

### Local originals and collage export

Use `TailfinMetal --album-export-original ALBUM_DIR PHOTO_UUID NEW.png` to copy an album original byte-for-byte. Use `TailfinMetal --album-collage-layout ALBUM_DIR 4|8 UUID1 UUID2 UUID3 UUID4` to preflight the 2×2 composition in row order. On macOS, the experimental Apple path `TailfinMetal --album-collage ALBUM_DIR 4|8 NEW.jpg UUID1 UUID2 UUID3 UUID4` uses ImageIO/Core Graphics to compose one original at a time at 3840×2160 or 7680×4320 with the original centered 16:9 crops, then publishes the JPEG only at a new local file. No external sharing, source thumbnail substitution, or album edits. The portable entry points reproduce all 24 source crop/placement rectangles in `node native/scripts/photo-collage.mjs` and verify original bytes and existing-file/symlink rejection. The Apple JPEG path is syntax-parsed but has not been typechecked or rendered on macOS; JPEG encoder bytes and interpolation need not be identical to Canvas.

Append `--project-cirrus` to `apply-local-livery.mjs` to generate wing decal geometry from a caller-supplied, uncompressed original Cirrus hierarchy instead of requiring preauthored geometry. It applies the original projector boxes and ordered clipping, top-facing threshold, UVs and wheel-spat UV correction; unrelated materials remain untouched. Native rendering routes only the two named, textured BLEND materials (opacity 0.94) through a separate source-over, no-depth-write decal pass with reversed-depth offset. This does not add arbitrary glTF BLEND support or all Three.js PBR clearcoat/shadow behavior. `node native/scripts/cirrus-decal.mjs PATH_TO_THREE_R187_DECAL_GEOMETRY.js CHROME` verifies the upstream three.js Git blob before executing the reference clipping, matches 222,888 sampled outputs, and round-trips the original-named geometry, altered wheel UVs and both blend surfaces through Native GLB admission. Synthetic geometry only; Metal blending/display on Apple hardware still unrun.

With `--album DIR`, press **I** in flight to preview local photos or arrange four centered-crop tiles using the upstream swap behavior and choose a 4K/8K JPEG. The app pauses during the panel, and an explicit Save dialog is required. Cancel leaves source records and files unchanged; exports never overwrite an existing filename. The original-photo path uses the original album PNG bytes and upstream timestamp naming. No recipient, network or automatic upload is involved. `node native/scripts/photo-handoff.mjs` verified 16 upstream filenames and 20 picker slot-swap cases; existing rectangle and filesystem guards still pass. Native AppKit preview and ImageIO output are source/syntax-checked only.

### Landmark Flyby and flight handling

Paste a known landmark ID, original `tf:version=1;landmark=…` code, or URL containing exactly one such `flight` parameter with `--landmark-flyby INPUT --atlas CATALOG.json --world-surface DIR` (or use `--terrain-stream DIR` for local elevation only). No URL is visited or geocoder used. The native preview identifies the original formation approach and the supplied coverage, and requires confirmation after checking that both the aircraft start and landmark are on the local mesh. Cancel does not remember the choice. `--landmark-flyby-plan CATALOG INPUT light|heavy` is data-only; `--landmark-flyby-check CATALOG INPUT light|heavy SURFACE_DIR` additionally verifies and prepares paired local data. The upstream oracle checks all 322 formations, plus malformed, duplicate and terrain-missing refusals.

Press **Y** to set gentle/standard/quick turn response and choose whether released controls level the wings. Ordinary no-argument launches save handling, quality, language, and flash choices in the current user’s Tailfin Metal application-support folder on first edit. Argument-driven and controlled capture launches stay session-only unless an explicit `--flight-handling FILE.json` is supplied. The explicit file always takes precedence. Without a saved quality choice, ordinary launches start at the original Auto/High profile; command-line fixture and capture quality choices are unchanged. An unavailable or malformed ordinary store uses defaults without overwriting the file; valid input changes still apply to the active session. Check the policy and reopen/failure cases in a private temporary directory with `node native/scripts/flight-handling-launch.mjs`. `--handling-local FILE.json [gentle|standard|quick true|false]` reads or intentionally writes that file without opening a window. The default remains standard and auto-level on. The portable replay matched 20,160 motion values across all six settings and verified that unrelated or symlinked files are not overwritten. Native AppKit panels remain untested on Apple hardware.

With opted-in local flight audio playing, Thunderstorm and IMC Storm now trigger one scheduled thunder arrival per original timed discharge. The port reproduces the storm center, speed-of-sound delay, distance and direction, ten peal envelopes and both original seamless noise algorithms. Native playback uses a bounded stereo PCM renderer off the draw thread; its bandpass/panning approximation and actual playback have not been verified on Apple audio hardware. This does not add rendered lightning channels or change visual strobe behavior. `node native/scripts/thunder-audio.mjs` verifies 9,444 numeric outputs against pinned upstream, 8,000 identical PCM source values, seven discharge IDs and a finite nonzero stereo mix.

When local flight audio is enabled, **Shift+U** opens independent Flight effects and Radio music sliders. Apply changes to the current session or cancel without changing either level. The effects mix honors the original pause attenuation, radio ducking and gain transitions while preserving the native default output level; the radio defaults to local tracks. `node native/scripts/flight-effects-mix.mjs` matches 394 upstream mix/transition values exactly, and the thunder replay still passes. Apple audio hardware and the native mix panel were not run.

### Experimental storm lightning

`--renderer experimental-hdr --storm-lightning experimental` is a separate opt-in; legacy and the default HDR path remain unchanged. The native source generates the original seeded paths, travel and return strokes, projects source-bounded depth-aware quads, and composites radiance after cloud history so the direct arc is not fed back into temporal accumulation. Existing raw volume illumination receives the flash position, axis and intensity. `--reduce-flashes true` uses the original softened pulse and suppresses direct arcs; without an override, launch follows the Mac's Reduce Motion preference. This is experimental: an Apple SDK, GPU ordering, visual levels and display parity still require actual device validation. `node native/scripts/lightning-channel.mjs` compares 308 original paths and 93,492 projected vertices against pinned upstream and checks the post-history stage ordering.

The **Y** flight-options panel now also supports Following system Reduce Motion, Reduce flashes, and Full lightning effects. The choice is saved on ordinary launch, or alongside the existing handling settings with `--flight-handling FILE`; an old file with no flash setting still uses the OS preference. `--handling-local FILE RESPONSE AUTO_LEVEL [true|false|auto]` configures the same setting offline and preserves it when omitted. An explicit launch override can be changed by the in-flight panel. This controls the separately opted-in experimental storm renderer, not thunder audio. `node native/scripts/lightning-accessibility.mjs` confirms 6,000 exact upstream intensity/arc values and the three safe persistence options; the original handling, lightning, thunder and audio checks still pass. Apple UI and rendered flashes remain unverified.

Press **Y** for the native Flight Hub. It collects the supported original flight, weather/time, audio, graphics/HUD and album controls in their source order; local audio and album entries only appear when configured. Language choice uses the original 13-language menu strings and system fallback. It is saved on ordinary launch, can use `--flight-handling FILE`, or can be set with `--flight-language FILE auto|LOCALE`. This localizes the shown source controls, not the entire native app; Atlas/Hangar are still separate launch workflows. Applying commits the pending local settings, while Cancel leaves them unchanged. `node native/scripts/flight-hub.mjs` checks 147 source locale cases, 728 exact menu strings, tab and weather order, 42 sun choices and preference preservation. The AppKit panel has not been run on Apple hardware.

With a configured local album, active storm weather, and experimental lightning/HDR enabled, **Shift+K** arms or disarms one photo of the next fully enabled lightning frame that crosses the original `0.36` threshold. Reduced flashes or restored legacy rendering cancel the arm, paused flight retains it without capturing, and a busy album never writes a second overlapping photo. Successful native encoding uses the same drawable submitted for presentation, without another scene draw or clock advance. `node native/scripts/lightning-shutter.mjs` validates 96 upstream conditions and eight one-shot exposures with zero redraws. Apple capture/readback is still unrun.

### Local Hangar

Create `HANGAR_DIR/sr22t` and `HANGAR_DIR/a350-1000` and place compatible uncompressed, user-supplied models there as `stock.glb`. Generate paint with the existing baker, then run `node native/scripts/prepare-hangar-variant.mjs PAINT_DIR SOURCE.glb HANGAR_DIR [--project-cirrus]` to register a named variant. The package binds the actual baked finish, applied/unapplied surfaces and original aircraft inside the GLB, and the picker checks the file digest and metadata before boarding. Launch with `--hangar HANGAR_DIR [--hangar-state FILE.json]`; the optional separate file stores each plane’s finish under the exact upstream per-aircraft key. Missing saved paint stays unselected until you explicitly choose a local variant. `--hangar-inventory ROOT [STATE]` and `--hangar-board ROOT light|heavy stock|DIGEST [STATE]` use the same admission path without a window. Both aircraft were exercised through the CLI with locally generated fixtures, including corruption/symlink/wrong metadata and preference separation checks. Use **Inspect in 3D** to show the exact verified local model and selected prepared paint in an independent Metal view. It is not a live paint editor; no aircraft art is bundled, and the native preview still needs Apple hardware verification.

### Local world tile cache

Optionally supply an existing cache parent with `--world-tile-cache DIR` alongside `--world-surface SOURCE`. The local `surface.json` needs a `revision` string (change it when the underlying tile dataset changes). Only admitted decoded tile bytes are cached under that revision; DEM and imagery remain separate, and no provider is contacted. Within a revision previously cached tiles can be reused when a supplied original is temporarily missing. The original 2,400-entry policy checks every 64 writes and prunes to 2,040 oldest-first. In the native Flight Hub’s Graphics tab, **Map cache** shows payload count/bytes and requires a separate clear action. The equivalent headless tools are `--tile-cache-usage SOURCE DIR` and `--tile-cache-clear SOURCE DIR --confirm`. Clear removes only the cache’s owned records, not user-supplied source data, other files or already loaded scene buffers. `node native/scripts/tile-cache.mjs` verified the original eviction sequence and counts, actual local population/reuse/revision misses, and disk-clear isolation; the AppKit sheet remains unrun.


### Edit local Hangar paint

Open **Edit Paint** in the Hangar to select the original aircraft-specific paint, edit/toggle airline, GitHub and X markings, use the TAILFIN or Felix presets, hide all markings, or reset to factory. Visible invalid markings block saving; hidden text follows the original normalization. An exact already-prepared finish can be selected directly and is recorded only after verified boarding. Otherwise export the finish JSON, pass it to the local livery baker, then install its output with `prepare-hangar-variant.mjs` and reopen the Hangar. Export does not overwrite an existing file, repaint the active model, or save an unavailable finish as a flown aircraft. This is a draft/preparation workflow, not the upstream live 3D studio. The Dot validated 170 editor transitions against the pinned original source for both aircraft; the AppKit path has been syntax-parsed, not run on macOS. For an admitted stock A350 use **Preview Draft in 3D** from **Edit Paint** to inspect the exact unsaved paint without baking it. This reuses the local Skin, Wing and Fin recipes and native accents; missing sponsor outlines fail closed. `TailfinMetal --check-hangar-airliner-draft HANGAR_DIR FINISH.json` optionally checks the same private admission without a window, render, or write. An SR22T draft can also use **Preview Draft in 3D** with the exact original local `sr22t/fuselage_color.webp`, verified by digest. It uses no downloaded or bundled model/texture, and projects both original wing decals onto the local stock geometry without a GLB write. Use `TailfinMetal --check-hangar-cirrus-draft HANGAR_DIR FINISH.json` to validate local input, no render. Per-keystroke live paint remains a separate gap.



### Simulation rate

Flight Hub > Flight has the original session-only **Simulation Rate** options (0.25×, 0.5×, 1×, 1.5×, 2×). The native live viewport matches the upstream elapsed-time clamp and pause rule; the flight integrator retains its own bounded timestep. Reset restores 1×; fixed-time showcase export is not rescaled. The Dot checked 110 clock cases against the original live viewport expression and 897 original localized menu strings. The AppKit picker was syntax-checked only.



### Graphics layers

Flight Hub > Graphics exposes the original shared Aircraft, Volumetric Clouds, Real-Earth Terrain and Weather Effects switches. They start enabled and are session-only. Aircraft/land visibility does not remove flight physics or local terrain streaming. Cloud visibility gates legacy raymarch and HDR work and invalidates cloud history; weather effects gates the HDR rain column and electrical effects separately. Clear-cloud thunderstorms can still encode depth and lightning on the opt-in HDR path; IMC electrical effects require active clouds. Thunder is cleared when disabled; the original IMC rain floor still applies independently inside the audio mixer. No separate ocean control is offered because the native terrain draw does not have a separate endless-ocean layer. Existing renderer and asset defaults are unchanged. Dot replay compares 768 pinned upstream combinations and four pass schedules; no Apple SDK or visual validation performed.



### Live HDR quality

When the experimental HDR renderer is explicitly enabled, Flight Hub > Graphics exposes the original Auto, Performance, Balanced, High and Ultra modes. Auto uses the original frame-time controller with native live presentation-loop samples; resize/reconfiguration keeps the native scene caps and resets history on a tier change. An explicit setting is retained with the existing local `--handling` file (or `--flight-render-quality FILE MODE`); `default` clears it. Without a preference, existing fixed Balanced behavior and legacy renderer selection are unchanged. The ordinary showcase remains fixed Balanced; the separate full-size Ultra recorder is opt-in. Replay compared 1,536 upstream cloud-size fields, 83 quality decisions and initial mode states exactly. No Metal timing, Apple GPU, or macOS UI claim.



### Experimental local ocean

Start the simulator with `--world-surface DIRECTORY --ocean-surface experimental` to enable bounded coastal water shading and a separate Ocean switch in Graphics. Requires paired local Terrarium elevation and satellite RGB; use `--inspect-ocean-surface DIRECTORY` to check the pair before launch. The default renderer and assessment of available terrain are unchanged. The opt-in lifts coastal water to sea level with the original curvature form, uses the original spectral/tidal coast terms and land/water discard test, and stages eight gravity-wave frequencies, footprint filtering, sky reflection, Fresnel, sun/moon glitter and whitecaps. It uses the temperate open-water subset only: regional tropical/reef and surveyed lake/bank/bridge data, distant ocean extension, cloud/harbor reflections, and screen parity are not implemented. Unloaded pixels are not represented as supplied map data. On the Dot, 256 formula fixtures matched the pinned upstream coast/wave terms and a real paired local tile pipeline using synthetic coastal RGB+DEM produced 9,933 land/6,708 water samples; missing imagery was rejected. Apple UI and Metal shader compilation/visuals are unverified.



The experimental local ocean now also infers flat inland lakes from paired elevation and dark blue-green imagery, preserves their own altitude, attenuates waves with the original lake factor, and uses the original sediment pigment and dry-deck protection. No surveyed geometries are invented; the portable partition supports the upstream weight and bridge expressions, while the renderer supplies zero survey confidence until real local survey data is available. A second synthetic paired load identified 6,063 elevated inland-water samples, and 384 partition results matched the pinned original expression sequence. Underlying terrain queries are still unchanged.



Add `--ocean-horizon experimental` along with `--ocean-surface experimental` for an eight-ring 325 km offshore apron. It is **synthetic visual water, not world coverage**, and creates no flyable terrain beyond the supplied paired local footprint. Every supplied perimeter DEM sample must be below −1 m; coastal land/inland tiles veto the apron. The upstream −46 m sea bed and Earth-curvature formula are used, and the local adaptation shares the entire inner perimeter. Portable checks verified 24,576 vertices covering eight complete rings, 128 pinned curvature results, synthetic fully submerged admission, and coastal/inland vetoes. Formal Apple shader/visual verification is pending. See [the scoped parity ledger](PARITY.md) for the remaining source, rights/data and Apple-runtime gaps.



The experimental Ocean renderer derives tropical strength from the original latitude band (24°–36°); a user can explicitly set `--ocean-tropical 0…1`, also accepted by `--inspect-ocean-surface`. The reef/lagoon shader uses only the supplied local imagery and two bounded local footprint filters. Source sediment, bathymetry, survey-glare rejection, sand-bar and surf expressions are retained, but the original wider provider imagery cascade and surveyed bank geometry are not included. The original wind, wave-state, and surface-sun scaling expressions were checked alongside the reef equations in 512 portable cases. A synthetic paired 30 m marine shelf classifies as water under tropical rules and not under the temperate override; no reef image or provider data was fetched. Native shader and display acceptance remain unrun.



The independent `--ocean-reflections experimental` option requires experimental HDR plus experimental local ocean. It evaluates the original reflection ray, three curved cloud bands, near/far cache lookup, extinction, and reflection color before the native Fresnel mix. The same-frame field/light bake precedes the reflective scene pass only when enabled and clouds are active. No additional cloud cache or change to default/legacy rendering is implied. The Dot checked 256 pinned cloud and projective-harbor expressions with injected samples; this commit wires clouds only. Harbor scene production and actual Apple Metal compile, depth and water screenshots are separate validations. This also corrects an sRGB terrain shader initializer found in source review.



### Local harbor reflection

With experimental HDR and local ocean enabled, `--harbor-reflections FILE.json` optionally renders a waterfront pass before the water draw. It can layer over the original cloud reflection if that option is on as well. Supply independently prepared, authorized local geometry only: `{"version":1,"latitude":35,"longitude":-83,"triangles":[{"points":[[180,0,-130],[180,24,-130],[210,0,-130]],"linearRGB":[0.15,0.22,0.4]}]}`. Coordinates are relative to the exact paired world's origin, and the viewport uses the original 896×504 target, reflected pose, zoom, visibility gates, cadence, ripple projection, and premultiplied environment blend. The local adapter has no city tile ingestion, building shading, per-pixel surveyed shore-distance map, or provider assets; where shore distance is missing the source ripple clamp resolves to 30 m. `--inspect-harbor FILE.json WORLD_DIRECTORY` validates without opening a window. Dot checks: 128 original mirrored camera projections, 500 source cadence decisions, 256 cloud/harbor shader expression cases, and positive/bad-origin/malformed/degenerate/symlink local fixtures. Actual native Metal pass, compositing, and screenshots remain unverified. Defaults are unchanged.



### Experimental exterior rain

With experimental HDR, `--storm-precipitation experimental` enables the original 1,400-streak rain volume with wrapped motion, apparent wind, fixed shutter length, minimum pixel width, and depth-tested alpha over the scene. The original visibility, velocity, cockpit attenuation, wetness and flow clocks are implemented; camera-local cloud density comes from the staged native field. The immutable particle table matches Three r187's PCG seed/casts without allowing compiler contraction to alter a seed. Dot checks: 5,600 exact seed words, 800 original timing/visibility steps, plus water and layer regressions. This does not render cloud-vapor shreds, cockpit droplet/refraction geometry, or wing-strobe light until those separate native inputs are available. Renderer defaults and showcase exports are unchanged. Native MSL, scene composition and visual acceptance have not run on Apple hardware.



The optional HDR precipitation path now stages the original 112 cloud-vapor wisps, using the pinned MaterialX 3D gradient-noise law, particle seeds, wrapped scroll and visibility/fade thresholds. Rain and vapor use transparent draws that do not write scene depth or cloud history. The cockpit glass has its own final HDR texture after scene and cloud resolve/composite (and discharge when active), before display. The shader implements the original gravity-free nine-cell bead search, splash/trail/mist, detail-volume runoff, displaced scene/cloud sampling and optical blend. The refracted output is never written to temporal history. Original source coordinates, window masks and sampled-color/film/splash blend matched 576 portable cases; noise matched 1,024 probes and all 672 particle seed fields. All eight wet-mode combinations of clear/cloudy, lightning and water reflection passed the portable order guard. Actual GPU droplet and vapor visuals, Metal compilation and wing-strobe coupling are separate checks; no Apple run here and defaults are unchanged.



With experimental HDR, `--wing-light-spill experimental` drives the original Cirrus and Airbus tip locations, navigation light spill, and 1.35-second strobe envelope in cloud shading, rain, vapor, and cockpit glass. Native reduced-flash preference suppresses the pulse, retaining steady navigation light. 5,040 pinned fleet/body transforms and strobe boundary cases passed on the Dot. This does not animate GLB emissive surfaces or claim Apple visual/performance acceptance; normal renderer behavior is unchanged.



### Experimental aircraft optics

Supply your own local aircraft GLB (directly or through the local Hangar), enable its source rig with `--airframe-rig enabled`, and opt in with `--airframe-optics experimental`. Named Cirrus prop blades and blur disk use the original RPM and cockpit opacity rules, alpha blending without a depth write, and the slower opposite-sense blur motion from the rig. The disk needs an embedded authored texture; it is not replaced with a solid disc. Named navigation, tail and landing lamps use the original material groups and gains, with bounded optional GLB emissive factor/strength/texture inputs. Reduced-flash preference suppresses dynamic pulses; other material responses remain. The scope is source optical controls on the existing native material renderer, not a full Three PBR/canopy/cockpit match. `--inspect-airframe-optics FILE.glb --experimental` prints the admitted material roles. Dot checks matched 1,344 opacity/emissive values from the original rig and verified shared materials, opt-in-only named BLEND, embedded image handling and six rejection paths. Apple GPU compilation, blending and actual source-aircraft appearance remain unverified.



### Open Atlas in flight

When launched using a supplied `--atlas` catalog, Flight Hub can reopen that same searchable Atlas while keeping the current aircraft, catalog and local-world source. A Chase, Survey or Formation selection must fit the currently admitted terrain snapshot, including the proposed look target even if a target elevation is supplied. Uncovered destinations fail without changing the active flight or contacting a provider. On success the window adopts the destination's original pose, camera and conditions and sets the checked local snapshot as its reset point. Favorites and recent choices use the existing local preference file, with source-compatible recording of a selected destination. Dot compared all six pinned Lofoten aircraft/approach combinations and rejected uncovered starts, targets, and aircraft mismatch; no Apple AppKit interaction was run.


### Cirrus canopy

The existing `--airframe-optics experimental --airframe-rig enabled` option also binds the original Cirrus canopy names when present in a supplied GLB. Locally authored fixtures match original wetness, tint, and angle-dependent opacity; the native transparent pass is source wired but untested on Apple. No full environment-lit canopy BRDF, cockpit screens, or model assets are bundled.

The portable G1000 input stage now matches the original refresh dispatcher, physical attitude projection, and daylight/rain lighting inputs. The opt-in native material path uses the original backlight gain for matching locally supplied materials. This does not render or replace the PFD/MFD instruments, maps, or weather radar.

The Cirrus PFD opt-in draws a 512×320 portable texture with source attitude geometry and colors, IAS/TAS, altitude/barometer, VSI, and heading using live native flight data. It binds only to named authored GLB surfaces with valid UV0. The small bitmap typeface and abbreviated instruments are not pixel-identical; overlays/navigation, terrain vision, and radar remain distinct. Linux pixel checks use synthetic level, turning, and ocean fixtures; Apple texture upload/actual model not yet validated.

The experimental Cirrus MFD draws the source engine gauge calculations and heading-up 25 nm map. With committed, georeferenced paired scenery it shows `SAT MAP` from the same local RGB grid as the renderer, with the original 16% navy tint and existing weather and route overlays. Water-mask alpha is classification, not transparency; outside the finite image stays uncharted. Without that image the map uses only known local elevation, or `NO MAP`. The synthetic poles do not become satellite imagery. No map requests are made for the instrument. The A350 navigation and flight-plan screens and the Cirrus navigation label receive the committed Atlas location, not a pending destination. For portable checks use `node native/scripts/cirrus-mfd.mjs`, or `TailfinMetal --check-cirrus-map "$WORLD" 67.98178,12.90236 180` for a local pilot texture fingerprint. This is a CPU-raster check, not Apple rendering.

Cirrus radar uses the original 64×64 four-row sweep and color, tilt-height, range and invalidation rules, using the active opted-in upstream cloud field only. It is not real weather data. If the original field or weather effects are unavailable, the radar clears rather than using a stand-in. Portable sweep bytes matched the pinned Canvas oracle; native overlay filtering is not claimed pixel-identical.

With the existing experimental airframe material options and an authored A350 GLB, the `Readout` surface uses the original six-cell FCU layout, mapped controls and emissive cadence. The bitmap typeface and lighting are not identical, and the separate `Panes` atlas/full interior remain unported. Linux checks verify the formulas, original update timing, generated pixels and UV0 admission, not the actual model or Apple renderer.

The optical A350 cockpit option now supplies the separate 2560×768 `Panes` atlas with the original navigation, attitude and engine pane placement and lower flight-plan region. Live geographic and route data is optional and not synthesized when missing. Rasterized glyphs/selected drawing details differ from the browser; the full cockpit interior and Apple texture/shader validation remain separate.

The optional Cirrus PFD now layers the original 224×200 synthetic-vision skyline from the same supplied local heights as the scene, below the instrument marks. Missing coverage stays transparent (not a fictional sea or zero-elevation map). Exact pre-composite raster bytes matched the original Canvas fixture; native fixture/model and texture filtering remain unverified.

The optional Cirrus PFD draws source HSI, target-altitude/flight mode and annunciator overlays. Route bearing/distance requires a real active local route; otherwise it remains heading-only. Terrain alerts require known covered terrain. Shared PFD/MFD softkey strips are display-only as in the browser canvas. No missing COM or provider data is synthesized.

The experimental MFD now draws the original closed track-up route and active waypoint diamonds for a real local route, with clipped legs, distance/bearing, and live position footer only when a covered georeferenced location exists. Heading-only flight has no course pixels, and this does not add remote imagery. Verified against the original map projection and portable rendered fixtures; Apple presentation remains unverified.

The Cirrus PFD now formats COM1 directly from local playback state (standby, connecting, playing, or error) and prints coordinates only where an admitted terrain window and geographic anchor are available. Original station metadata, phase colors, pulse and geographic formatting matched 360 executed-source cases; no network stream was added.

The in-flight Atlas can stage a disjoint region from the already-supplied paired terrain and imagery package. The current flight remains intact during staging, a missing or cancelled request cannot publish, and the local terrain plus camera/weather frame changes together after preparation. The portable fixture covers both aircraft and every original Lofoten approach from a disjoint synthetic window, not a live provider or Apple display.

Add `"offlineAlternates": true` to `surface.json` to admit optional decoded RGB override files at `alternate/elevation/z/x-y.rgb` and `alternate/imagery/z/x-y.rgb`. The default primary directories remain first. Retry a missing DEM only with the original ≥200 ms budget remaining; alternate imagery applies only through zoom 14. Missing, malformed, cancelled or incomplete terrain never becomes a simulated real tile. No URL, provider integration, or imagery/DEM asset is included.

With a locally supplied Hangar, Flight Hub → Hangar can swap a prepared same-aircraft finish in the current scene without repositioning the aircraft or replacing its active control rig. Geometry, ownership, non-paint surfaces and optics must match before any graphics swap. The existing offline bake is still required for unprepared drafts; no model or assets are fetched. Apple texture/interaction validation is pending.

Use `--terrain-cascades-experimental DIRECTORY` with paired `far`, optional `mid`, and optional `detail` local `surface.json` packages at a shared georeference. Packages can set `cascadeGrid` up to 257; e.g. 257 nodes at 859.375 m gives the 220 km far window. Nested complete rings share the original feather weights in vertex height and fragment imagery. Outside the finite supplied far terrain the app does not fabricate data. This is a one-region experiment, not the upstream rolling/rebased world, procedural skirt, or full imagery shading; Apple pipeline validation remains open.

Optional `--terrain-clipmap experimental` requires the local terrain-cascades package. It uses the original indexed eight-ring geometry, trim-strip shifts, snapping, geomorphing, forward bias and curvature, with vertex DEM selection and coverage clipping in the native scene. No unsupported terrain appears beyond the supplied far window. All geometry bytes and selected placements matched the pinned oracle; actual Metal render acceptance remains pending.

Use `--terrain-mapzen 46.58,7.98` for the original anonymous Mapzen Terrain Tiles elevation source. The rolling window is live, with an explicit credit button. By default there is no persistent tile storage; `--world-tile-cache DIR` opts into a scoped elevation-only cache. See [Mapzen cache operation](GLOBAL-SCENERY.md#optional-mapzen-elevation-cache). The Dot’s real `--check-mapzen-terrain` request assembled two AWS tiles and returned 2,204.7893 m; synthetic PNG admission and rejection checks passed. This is elevation only, not the licensed Esri/EOX imagery. See [scenery sources](SCENERY-SOURCES.md) for terms and credits. Existing offline modes are unchanged.

Add `--night-lights nasa-viirs` to anchored terrain for near-dusk source night masks, with visible NASA credits. It requests the original local 3×3 2016 VIIRS tile window only as needed. A sampled public NASA tile yielded 65,536 alpha samples (28,937 nonzero); portable checks match the original tile window and verify incomplete data cannot publish. The optional shader draws the VIIRS-backed land light subset; road/bridge and shoreline reflection require separate source data. This is not daylight satellite imagery.

### Local vector surface preview

Use `--preview-vector-surface TILE.pbf WIDTH_METRES NEW.ppm` to inspect admitted local OpenMapTiles water and road decks. See [scenery sources](SCENERY-SOURCES.md) for supported vector features, original attribution and remaining runtime gaps.

### Authorized daytime imagery

`--terrain-esri-authorized LAT,LON` joins the original Esri World Imagery and Mapzen elevation in a live native surface, off by default. Review the [required authorization and attribution](SCENERY-SOURCES.md#authorized-daytime-imagery-macos-opt-in) before using the mode. Synthetic paired-surface verification passed; actual Esri and Apple runtime are not validated.

### Local mapped surface colors

An opt-in `vectorSurfaceZoom` in the local `--world-surface` configuration projects admitted water, roads and bridge deck masks onto the native terrain surface. Missing or malformed coverage retains the base imagery. See [setup and limitations](SCENERY-SOURCES.md#use-local-vectors-in-the-terrain-renderer).

### Local building geometry

The local vector configuration additionally draws supported mapped building volumes with original height/visibility filters and a shared terrain datum. Apple GPU validation and complex-mesh parity remain pending; see [the admitted subset](SCENERY-SOURCES.md#local-building-geometry).

The optional local water tint uses the upstream shore-distance bytes, cross-checked against 60 cases and 850,200 bytes from its original worker. This does not yet replace the waves or reflections.

The offline city mesh now preserves in-tile concave outlines and open courtyards. A terrain source fixture verifies roof area, walls, face winding, normals and invalid-ring rejection.

Eligible local mapped roofs can draw the original seeded rooftop equipment shapes. The offline fixture compares 120 expanded vertices and their normals to the pinned original geometry routine; material and actual Apple GPU parity remain open.

The local vector scene can now stage the elevated Brooklyn Bridge procedural mesh. All 50,544 expanded vertices match the pinned original geometry maker; live Apple draw is not yet verified.

Local buildings carry original paint tags, footprint seeds, height and site through the native facade shader. The default material retains its existing window and dusk treatment. To try the source-form HDR pane and roof treatment on your own admitted paired raster and vectors:

```sh
TailfinMetal --world-surface /local/world --renderer experimental-hdr \
  --city-facades experimental --city-shadows experimental
```

Facade glints, reflected sky and projected street colors use the original geometry,
glazing, visibility, mip and solar formulas. The HDR path can also use
`--cloud-surface-shadows experimental` with the original cloud field. The city
height atlas and cloud sun attenuation continue to feed the same direct light
and window glint. Pending/failed mip uploads use the existing facade material
and never use a stale raster; no new tiles are fetched.

This path deliberately uses the current single paired local sRGB texture after
any local color overlays, not the browser's two independently streamed regional
and detail imagery atlases. Source aerial perspective, curved-ocean and indexed
showcase variants, Apple compilation, runtime visuals and frame time remain
unverified. The portable gate executes the original facade expressions and the
actual Metal helper with 1,024 matched synthetic inputs; it does not test
Apple mip generation or pixels.

The optional local vector terrain now stages the source-authored Tower Bridge and Sydney Harbour Bridge meshes. Each geometry and its own coverage/placement passes independently against the pinned source and a synthetic terrain window.

All four hand-authored upstream bridge meshes are now staged through admitted local terrain. The Golden Gate route also retains both curved deck approaches and original structural geometry. Independent pinned Dot oracles matched 152,472 expanded vertices across the four bridges; no Apple runtime claim.

### Original local Cirrus flight textures

With an authorized local copy of the original SR22T texture directory, the
explicit native HDR flight can use all seven original WebP files. The
directory must contain `fuselage_color.webp`, `fuselage_normal.webp`,
`fuselage_arm.webp`, `cockpit_color.webp`, `cockpit_normal.webp`,
`cockpit_arm.webp` and `prop_blur.webp` from the pinned Tailfin source.
The loader verifies exact byte fingerprints, does not follow symlinks, and
does not fetch or distribute aircraft assets.

```sh
TailfinMetal --check-cirrus-flight-atlas "$MODEL" "$CIRRUS_TEXTURES"
TailfinMetal --airframe "$MODEL" --aircraft light --airframe-rig enabled \
  --airframe-optics experimental --renderer experimental-hdr \
  --cirrus-flight-atlas "$CIRRUS_TEXTURES" --world-surface "$WORLD"
```

This is an explicit direct-flight option for the existing compatible
original stock GLB, not an automatic fleet or export default. It reuses the
native fuselage normal/ARM and wet clearcoat path, the quilt/stitch cockpit
UV window and propeller alpha. RGB/prop paint is sRGB; normals and packed
roughness/metalness/AO are linear, with shared ARM storage. Textures use
the source clamp, trilinear mip and 8× anisotropy policy with no UV flip.
The seven full-resolution textures use about 261 MiB of GPU storage in
RGBA8 plus mip levels before other assets, driver and staging overhead.
This adds the stock body texture, not the browser's separately generated
paint recipe in live flight. Draft painting remains in the Hangar.

`node native/scripts/cirrus-flight-atlas.mjs "$MODEL" "$CIRRUS_TEXTURES" "$A350"`
runs the source binding oracle against existing private models. Actual
WebP upload, alpha appearance, texture orientation and render performance
still require an Apple run.
