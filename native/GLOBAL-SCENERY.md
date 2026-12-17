# Global scenery coverage matrix

Scope: pinned browser upstream `522c6550e0181cd64bef41434d4a724f6037a105` and the native terrain ingestion/planner. This does **not** claim native Apple render, whole-world availability, or Esri pixels in the Lofoten capture pilot.

| Scenario | Browser upstream | Native and remaining gap |
| --- | --- | --- |
| Mapzen elevation: AWS primary miss | Terrarium from AWS path-style S3, then the same bucket's virtual-host endpoint only if 200 ms of the original deadline remain (`tile-streamer.ts`). | Same provider order and remaining-budget rule. Admission decodes and bounds the PNG before returning; tests inject both hosts. Live elevation-only requests stay opt-in, bounded and serial. The optional disk cache stores admitted DEM payloads only, not HTTP responses. The original load scheduler and wider adaptive coverage are not matched on this path. |
| Pan or short route across ±180° | Unwrapped columns for placement, wrapped X for requests, no Y wrap (`geo-math.ts`, `tile-scheduler.ts`). | Tested inverse geographic coordinates, a 36-tile default z10 window at 84.7°N, 180°, and four waypoints crossing the seam. Genuine neighbors blend in both elevation and the strict paired imagery sampler. The opt-in elevation-only path rebases its render and flight coordinates at the original 30 km gate. Provider sampling stays in its starting chart, and the separate three-ring local path is not a live global data provider. |
| Mercator poles and high southern latitude | Procedural Arctic sea ice and Antarctic plateau beyond ±85.05°; edge fills on raster overrun; original satellite z13 cap south of 60°S. | By default Mapzen and paired local paths reject unfillable polar windows rather than wrap Y or fabricate land. The explicit elevation-only Mapzen boundary arm accepts partly covered windows, adds only the pinned original analytic heights outside the real tile edge, and keeps those sites out of the real tile cache. Fully outside windows still refuse before fetching. The separate opt-in procedural poles below implement the original height and scratch-color functions. Automatic Mercator-to-polar transition and continuous positioning across that boundary remain missing. The authorized fixed native surface is not the original full adaptive southern imagery ladder. |
| Primary imagery missing | Original legacy Esri World Imagery; on fetch failure, EOX Sentinel-2 cloudless at z≤14; coarser real parents can fill absent fine imagery (`tile-streamer.ts`, `atlas-compositor.ts`). | Authorized Esri live mode uses the documented authenticated service, not the original legacy public endpoint, and has no EOX runtime rail or automatic fallback to a different data provider. Fine-to-base and optional supplied local alternatives are independently tested; a real coarser pair can replace a missing fine pair where configured. A wholly missing imagery layer is not labeled satellite scenery. See [Scenery sources](SCENERY-SOURCES.md#authorized-daytime-imagery-macos-opt-in) for attribution, authorization and capture/storage exclusions. |
| Offline and incomplete coverage | Retains cached real tiles, with source-specific procedural z≤10 fallback when enabled; procedural and real imagery are tracked separately. | The in-process reader retains a complete Mapzen mesh on loss, never admits a partial mesh and recovers when data returns. A cold offline launch needs a previously cached complete Mapzen window or a complete supplied local package; the Lofoten pilot only covers its named local extent. Original cold-start terrain synthesis and online paired imagery caching are not matched. |

## Original Alpine startup on a sealed local scene

The explicitly selected `--alpine-entry original-browser` opens the
original Swiss Alps / Jungfrau default recipe only against a caller-supplied
cohesive local cascade on the source chart. It admits the three exact source
window centers at 220/64/28 km, verifies the initial eight-waypoint circuit
and named peak are covered, and starts the original SR22T chase at the
7000 m altitude selection in Golden Cumulus (12°/318°, coverage .51).
It sets the original survey target without switching away from chase. A
covered fresh launch takes the original single 1/60 s simulation step at
elapsed zero, using the pre-advance CPU cloud probe and the first eligible
DEM ring for flight safety. Flight motion stays on that physical terrain
selector rather than the feathered visual surface. Reset restores the held
starting recipe and the original six clamped cloud updates, but does not
repeat the opening step. No bundled imagery, data download or stock rendering
is implied.

Supply the local cascade and the authorized original SR22T with the explicit
HDR and cloud options, for example:

```sh
TailfinMetal --terrain-cascades-experimental LOCAL_CASCADE --terrain-clipmap experimental \
  --alpine-entry original-browser --renderer experimental-hdr --cloud-field original \
  --aircraft light --airframe LOCAL_SR22T.glb --airframe-rig enabled --airframe-optics experimental
```

The opt-in requires three complete regular local RGB/DEM rings with matching
immutable manifest revision and the original 46.58°/7.98° chart origin. It
enables cohesive moving windows; missing, mismatched or short scene inputs
refuse rather than inventing coverage. It does not prove original rendered
boot timing, provider bytes, continuous original-resolution LOD, or original
Reset terrain-request cadence. `node native/scripts/check-alpine-entry.mjs`
exercises the actual load, opening gate, and fixed-wing step with an
explicitly synthetic fixture. The three different flat elevations test the
pinned physical-tier sampler against native detail, middle, far, and uncovered
probes, separate from the missing and mismatched input controls.

Add `--output-transform original-browser --source-bloom original-browser` to
compare the original ACES/exposure and pre-transfer bloom on the same local
Alpine flight. Original color without bloom is independently selectable;
bloom without original color is refused. The original flight HDR graph uses
the chart-bound camera cloud sample; it cannot use an aircraft-only sample as
evidence of original exposure. The console check executes the same full-scene
admission and stage planner; this is not an Apple GPU or visible match test.

On the same held Alpine chart, optional `--cloud-camera-response original-browser`
makes the original camera-local cloud sensor available to the live HDR graph.
`--cloud-turrets original-browser` independently enables the source high-coverage
Golden Cumulus top animation; `--cloud-cockpit-wisps original-browser` requires
the camera response. None changes the native default or uses a measured cloud
as evidence that a horizon, rain or cockpit view matched the browser.

Moving Alpine requests now use the post-step aircraft location and effective
altitude together with the original clamped optical look-ahead and survey aim
in the stable source chart. A fixed authored pack still has fixed raster
spans: matching the requested focus and snap does not supply resized,
higher-resolution or wider original terrain. Offline coverage still refuses
an incomplete replacement and keeps the last complete rings.

`TailfinMetal --plan-alpine-source [LOCAL_CASCADE]` lists the highest original
Alpine startup tiles, including the bilinear apron:

| Window | Elevation files | Imagery files |
| --- | ---: | ---: |
| Far, 220 km | 100 at z10 | 100 at z10 |
| Middle, 64 km | 110 at z12 | 420 at z13 |
| Detail, 28 km | 81 at z13 | 289 at z14 |

The named windows need 1,100 decoded files, 216,268,800 raw RGB bytes across the
three folders. With a directory, this command verifies exact chart/zoom/extent
manifests and shared revision, then reports missing, wrongly sized or linked
tiles. It does **not** verify content or imagery rights, fetch any files,
change the ordinary reader budget of 24 tiles per layer, or open a native
render of the original source. The browser can boot from warmer coarse
ancestors; this is the full highest-tier coverage demand, not its first
network batch.

When all those tiles are already on hand under appropriate authorization, add
`--alpine-source-tiles exact-local` to the sealed Alpine launch above. This
separate path validates the complete size/manifest inventory, reads only the
local highest-tier RGB and DEM without fallback, and holds the previous
complete rings on a missing moving window. No providers, alternates, adaptive
tiers, or disk tile cache are allowed on this path. Ordinary startup and
working cache sizes stay unchanged. It still samples the existing native
lattice, not the full source browser atlas; packed textures, similar
appearance and Apple performance need separate evidence. To run the actual
headless reader on a complete synthetic fixture, use
`TAILFIN_CHECK_EXACT_LOCAL=1 node native/scripts/check-alpine-entry.mjs`.
The sparse metadata-only fixture remains the default.

For a legally supplied exact-local pack, `TailfinMetal --prepare-alpine-dense-dem
LOCAL_CASCADE NEW_OUTPUT_DIR` writes a 1024², 1024² and 1536² pre-shelf elevation
set at the pinned initial centers and the matching `source-revision` marker.
Only this dense preparer pins the stock browser chart's affine bits; the
usual native charts and low-resolution readers are unchanged.
The raw little-endian Float32 files use the existing packed terrain consumer's
canonical names; that consumer applies its existing shelf/normal/half-float
packing. The tool creates a new directory atomically and never modifies the
raw input. It does not write a color atlas or replace the normal renderer.
Add `--alpine-dense-relief DENSE_DIRECTORY` to the already sealed exact-local
Alpine launch to bind that matching revision's three elevation lattices to the
HDR terrain vertex pass only. It uses the original lookup and half-float
packing's height channel, a real 1024² / 1024² / 1536² lattice, and separates
this experiment from RGB, material, collision/altitude and cached source inputs.
The current coarse surface is unchanged outside the complete elevation support;
its existing coast policy and photography are not replaced. An incomplete
rolling window keeps the last complete RGB/coarse/dense tuple. Rebase retains
the source-basis data and moves only its placement; Reset restores the complete
initial inputs. This explicit option refuses legacy fallback, not ordinary
launches. A complete packed appearance still needs independent source-bound
RGB atlases and actual Apple evidence.
`TAILFIN_CHECK_ALPINE_DENSE=1 node native/scripts/check-alpine-entry.mjs`
compares the entire prepared elevation set to the pinned original sampler on
synthetic gradients and tests the portable binding inputs and missing-window
refusal. It does not make a Metal draw.

The separate stock Canvas supply operator
(`node native/scripts/prepare-alpine-color.mjs --plan`) measures the complete
parent/neighbor cache for these same initial three rectangles, using the
pinned browser compositor rather than stretching the 257² images. The
complete-cache recipe needs **1,224 distinct predecoded RGB tiles** (240,648,192
bytes) and produces 2048²/4096²/4096² opaque sRGB canvases (144 MiB total).
These are not the previously counted 809 highest-zoom tile locations across
all three layers and are not proof of what any particular live cache held.

From a checkout with the pinned original source blobs and built local
`TailfinMetal`, run `node native/scripts/prepare-alpine-color.mjs --stage NEW.html`.
It writes a new, source-only local browser operator (no overwrite or upload).
Open it in a local Chromium browser with secure-context hashing, select a
caller-authorized directory with a matching one-line `source-revision` and
`imagery/Z/X-Y.rgb` files listed by `--plan`, and save the three raw outputs,
revision marker, and input/output-hash receipt into a new directory. A local
authorized stock cache is required. No private data, real tile, or key is
included or fetched. The operator refuses any missing tile before composition
and pins the raw file sizes, chart and level order. It exports inputs for the
existing packed color format. The operator's provenance strings do not prove
imagery licensing or actual rendered parity.
`--self-test` instruments the real pinned source draw calls and verifies that
removing a fine tile changes the parent/edge path; it does not return pixels.

Add `--alpine-source-color PHOTO_DIRECTORY` to the sealed exact-local Alpine
HDR launch to use the verified three Canvas buffers as a photo-only factor.
The receipt with all three output hashes and consistent common source tile
hashes is required; opaque bytes are data, not a water mask. The textured
footprint uses the original five-tap anisotropic filter, image-size-specific
gradients, distance smoothing, RGB trim and Alpine desaturation. It does not
invent photos beyond the verified area, change native terrain material
lighting, or change physical geometry. Dense relief can be selected separately
or combined with the photo option. Missing moving companions keep the last
complete tuple; paired low-resolution color, unclassified water, and the
default non-opt-in path remain unchanged. The initial receipt supports the
three stock terrain bands at the initial view, not full original worldwide
streaming. `TAILFIN_CHECK_ALPINE_COLOR=1 node native/scripts/check-alpine-entry.mjs`
uses author-owned synthetic byte buffers for receipt, hash, rebase and
missing/stale checks and does not make a Metal draw.

An independent `--alpine-moving-detail original-browser` switch now admits
the source's seven possible detail spans (28, 14, 9.2, 6.65, 3.85, 1.86,
and 0.92 km) from their exact highest-zoom local DEM/RGB pair as altitude
or optical survey width changes. It is limited to the sealed exact-local
Alpine chart. Far/mid keep their current source rules; an incomplete new
pair leaves the admitted tuple unchanged. Only the sealed moving reader permits at most 24 tiles per axis: the 9.2 km
stock footprint needs 529 z16 RGB tiles after exact alignment and bilinear
borders, not a 512-file estimate. Ordinary paired, originally fixed Alpine
and adaptive stream budgets stay unchanged. This route does not introduce a
new imagery source or let any full-size photo receipt carry into a different
view. `--plan-alpine-moving-detail` lists exact local input
tiles for the seven stock-profile check poses before reading any tile.
`TAILFIN_CHECK_ALPINE_MOVING=1 node native/scripts/check-alpine-entry.mjs`
compares all seven plans with the pinned browser, uses synthetic bytes to
exercise each actual paired width, and removes one macro imagery file to
verify previous-scene retention.

To combine the moving-detail route with the independent vertex-only relief,
run `TailfinMetal --prepare-alpine-moving-dense-dem LOCAL_CASCADE NEW_DIRECTORY`
on the same sealed revision, then pass the result to `--alpine-dense-relief`.
The cold export needs 128 MiB free at the destination. It writes the initial
far and middle DEMs plus seven exact 1536² detail windows, with a hash seal for
all nine planes and no imagery. The first three retain the fixed-format names.
A normal startup-only dense archive cannot masquerade as a moving archive.
Admit only the prepared stock view keys; a different window or corrupted
payload leaves the previous coarse/dense tuple intact.
`TAILFIN_CHECK_ALPINE_MOVING_DENSE=1 node native/scripts/check-alpine-entry.mjs`
compares every moving Float32 word to the original sampler, exercises the
actual staged height-only words and a deliberately corrupted next plane,
and refuses replacement of completed exports. These portable checks do
not establish rendered motion or Apple output.

For full-size moving photography on those same finite windows, generate each
detail operator independently: `node native/scripts/prepare-alpine-color.mjs
--stage-detail SPAN NEW.html`, with `SPAN` set to `14000`, `9200`, `6650`,
`3850`, `1860` or `920`. Use `--plan-detail SPAN` to list its complete cache
requirements and `--self-test-detail SPAN` to check the pinned draw-call logic.
The six 4096² exports and receipts supplement the initial three atlases in
one directory on one unchanged source revision. Each input location shared
across receipts must agree byte-for-byte by hash. Add `--alpine-source-color`
to the moving route only with this merged preparation, not with the initial
receipt alone. The upload only moves required changing buffers; the prior
common tuple is retained if the next photograph is absent. Dense elevation
can be enabled or omitted independently. Nine prepared opaque color buffers
total 528 MiB; the browser composes one supplemental buffer at a time rather
than requiring all moving canvases in memory. This is finite local input
support, not worldwide imagery provenance or a GPU proof.
`TAILFIN_CHECK_ALPINE_MOVING_PHOTO=1 node native/scripts/check-alpine-entry.mjs`
drives the actual synthetic nine-buffer admission, rebase and missing/stale
refusals through the linked portable code.

A further independent `--alpine-land-material original-browser` arm
requires the sealed Alpine startup, the admitted dense and full-size photo
archives, HDR original clouds and `--cloud-surface-shadows experimental`.
It binds the same dense height bits with signed packed X/Z macro slopes,
keeps curvature in the vertex pose rather than the material height, and
uses source photo gradients and pre-tint photographic color in the existing
stock material equations. Eye-altitude sky, physical sun scale, cloud
transmission, mid terrain sunlight, roughness and snow/wetness follow the
source ground receiver. The coarse exterior, geometry, physics and original
photo-only output stay unchanged when this arm is off. This does not add
mapped water, buildings, or stock world coverage.
`TAILFIN_CHECK_ALPINE_LAND=1 node native/scripts/check-alpine-entry.mjs`
pins direct source coefficients and tests red-channel identity with the
height-only input plus signed-slope and option admission. It makes no
Apple draw or visual parity claim.

For source atmospheric distance color on that **same complete** Alpine clipmap,
add `--terrain-aerial original-browser` to the source land material arm. It
requires the sealed Alpine entry and admitted dense elevation and original-size
photo textures. It checks both current three-tier sets against the same
committed view basis before binding the current camera. The shader applies the
original haze after the land/water mix and shoreline light, so an overlaid map
or light shelf does not get its own second atmosphere pass. Non-Alpine generic
clipmaps, incomplete or stale tiers, the legacy branch, old defaults and
procedural horizons do not acquire this admission.
`TAILFIN_CHECK_ALPINE_AERIAL=1 node native/scripts/check-alpine-entry.mjs`
checks the linked sealed chart, rebase and missing/stale input safeguards with
synthetic data, not real rendered haze.

## Reproduce without network

From the repo root, build the debug native Swift package, then run:

```sh
node native/scripts/global-scenery.mjs
node native/scripts/terrain-source-cascade.mjs
```

The first command exercises the same `TerrainStreamInput.mapzen` constructor as the app. It compiles a temporary external runner against the built `TailfinCore` objects and injects synthetic Terrarium PNGs. The persistent cache portion uses a temporary loopback HTTP fixture, then runs the native CLI to reconstruct its coverage without network. It does not contact Earth-data providers or use tokens, paid calls, or real terrain assets. Pass the Swift debug build directory as its optional argument to reuse an existing equivalent build. The second executes 240 comparisons against the pinned browser source and also checks the local alternate provider and its explicit opt-in. Both require Node 22.2+; the second needs the original pin present locally and built native replay executables.

At 84.7°N a valid 16 km default-zoom footprint straddles six rows and six columns, including both sides of the longitude seam. The earlier budget of 32 rejected this location before reaching the provider. The budget of 36 does not extend the raster, alter the resolution, add a new provider or permit a new imagery use.


## Local scenery credits

With a caller-supplied paired `--world-surface`, a regular UTF-8
`CREDITS.txt` (up to 8 KiB) at the world-folder root is shown in Flight Menu
→ Scenery credits. Text remains selectable, inert and tied to
the installed input; the app does not open links, identify the providers,
or write the text into a render, receipt or share link. Unknown, missing
or unsafe credit files never acquire a guessed provider label. Credit
text is not permission to use or republish provider data.

## Source city-footprint priority (local opt-in)

In a local `surface.json` at latitude ±74° or inside that already supplies
z14 vectors (`"vectorSurfaceZoom":14`), `"vectorCityPriority":"original-browser"`
visits building footprints in the stable height/physical-radius priority
of the original browser. This uses the launch chart's tile size rather than
replacing it with the latitude of each individual tile row.
When native geometry, ownership and work limits are reached, the highest
source-ranked footprints get first access instead of raw PBF order. This
does not fetch a tile or add a provider. Tile seam ownership, topology
checks, bridge/landmark protection, ground/water/road masks and current
native memory limits are unchanged. The default still uses file order.

The offline synthetic `city-footprint-priority.mjs --local-scene` probe
actually drives the native paired terrain and vector CLI: under the same
60,000-vertex ceiling it retains all 260 tall synthetic structures rather
than none in PBF order, with identical sampled elevation and image hashes.
To also stop a tile at the original logical shell budget, add
`"vectorCityBudget":"original-browser"` beside the priority. It counts five
indexed roof/wall vertices per accepted footprint point and stops the tile
at the first overflowing polygon, before adding separate rooftop details.
The native expanded-vertex safety limit, geometry validation and tile
queries do not change. These are bounded source-selection contracts, not
proof of the original city renderer, stock skyline or city motion.

## Source overlap protection for local city geometry

In the same opt-in z14 local setup, add
`"vectorCityExclusions":"original-browser"` alongside original city priority.
Ordinary building footprints use the original tile-local midpoint and
authored site radius rather than distance in the live flight mesh.
This includes actually installed bridges and landmarks; Golden Gate's
radius remains zero. If the local mesh does not admit the authored
model, its nearby ordinary footprint is kept rather than opening a hole.
It never changes terrain/imagery, water/road masks, defaults or requests.
`node native/scripts/check-live-city-exclusions.mjs` uses real linked local
inputs to prove Tower Bridge overlap, untouched Golden Gate, and the
control where Tower Bridge is outside the admitted local pad. This is
portable geometry evidence, not proof of live stock map coverage or GPU
appearance.

## Original local city altitude threshold

Optional `"vectorCityAltitude":"original-browser"` also requires the local
z14 original priority mode. The browser checks **aircraft** altitude,
not camera height: ordinary city blocks stop above 9,500 m, while
admitted authored landmarks and bridges remain. The same selected range
feeds the visible geometry, city-shadow caster and dynamic harbor. The
buffer stays bound at zero; [Metal starts its vertex IDs at the selected first vertex](https://developer.apple.com/documentation/metal/mtlrendercommandencoder/drawprimitives(type:vertexstart:vertexcount:)).
Returning below the threshold restores ordinary blocks without reloading
the paired RGB/DEM. The dynamic harbor cache also invalidates when that
range changes. Static custom harbors, covered director takes and the
default live path are unchanged. The linked local fixture checks the
exact threshold, crossing it in both directions and an empty authored
suffix; this does not change provider caching or prove Apple pixels.

## Original optical focus for live city shadows

A z14 local source-priority setup can also select
`"vectorCityShadowFocus":"original-browser"` for the existing experimental
city-shadow renderer. The atlas follows the original optical target in
survey/formation, or the original aircraft-centered look-ahead in the
other views. It samples the completed local DEM at that target, clamps
negative elevation to sea level, then uses the source six-metre atlas
snap. Unknown points fall back to no city shadow, never terrain height
under the aircraft. This option does not move city tiles, alter their
materials or change the live default. The linked geometry proof checks
360 source target calculations including shallow/vertical looks, lens,
coverage failures and the source sun threshold. Apple shadow pixels and
camera-driven stock tile fetching remain unverified.

## Original live city-shadow cadence

Optional `"vectorCityShadowCadence":"original-browser"` requires the
original local city-shadow focus. It retains the actual completed atlas
and its mapping across draws until the original 0.42-second or solar
change threshold. A replacement vertex buffer, different altitude draw
range, geographic reset, hidden terrain or unknown focus invalidates that lease. The last
success is never attributed to a superseded or failed command. The
portable `node native/scripts/check-live-city-shadow-cadence.mjs` replay
produces 14 caster requests and 346 reuses in 360 stable simulated
frames at 60 Hz. This is a scheduler count, not measured GPU frame time,
and the default, covered and static harbor paths are unchanged.

## Original developed-area filter for the local city shelf

With source z14 city priority, `"vectorCityDeveloped":"original-browser"`
admits ordinary shells only under a supplied lower-resolution surface
tile whose raw transportation layer has **more than 68** features.
The source-selected zoom and 3×3 local pair neighborhood select those
additional PBFs in the same `vectors/ZOOM/X-Y.pbf` shelf. A missing,
malformed or unrelated neighbor cannot supply the bit. These are
additional local data inputs, never network requests. Authored landmark and
bridge geometry, fine road/water masks, DEM/RGB and the default remain
unchanged. The linked fixture distinguishes 68 from 69 and refuses
unknowns. Camera-driven stock city tile scheduling and Apple appearance
remain unverified.

## Compose local buildings with independent classified water

If a paired local scene already supplies both vector PBFs and the
R8 water mask, `"vectorWaterComposition":"separate-classification"` admits
them together. The PBFs supply only geometry, not the diagnostic RGB tint.
The input photograph remains untouched, and only the R8 classifier owns
its alpha; elevation remains unchanged. Both geometrically required
shelves must be complete and decodable in one local transaction. The old
single-input modes and the default rejection of unrequested combinations
are unchanged. This is an input-admission option, not a claim of stock
map data, art, redistribution rights, whole-water imagery or native
rendered parity. The linked test compares its bytes and geometry with
the two independent input controls.

## Fly the procedural poles

The browser creates its own ice and sea-ice colors beyond 85.05° rather than
requesting satellite tiles. For local Metal flight you can select either
source explicitly, without credentials or map files:

```sh
swift run -c release --package-path native TailfinMetal --polar-surface arctic --renderer experimental-hdr
swift run -c release --package-path native TailfinMetal --polar-surface antarctic --renderer experimental-hdr
```

The renderer uses the original ice elevation and 256×256 scratch atlas
functions at a fixed local 128 m sample spacing. The grid moves by 8,192 m
on a common lattice to preserve overlapping cells. When a new patch is not
ready, the aircraft cannot fly off the last complete mesh. Local aircraft,
rig, optics, weather and sound flags are compatible. Without additional
options a polar flight uses local coordinates only. An explicit
`--polar-origin LAT,LON` opts into the original geographic polar chart for
that hemisphere (strictly beyond 85.05° and at most 90°). For example,
`TailfinMetal --polar-surface arctic --polar-origin 88.5,180` enables the
original coordinate and frame-copy controls. Longitude uses the original
latitude-dependent scale and wraps across the date line; latitude clamps
at the pole as in the reference. This changes neither the procedural
source nor the image/height samples. The surface stays labeled
procedural: no provider, no online imagery and no album write. A separate
`--polar-rebase original-browser` additionally uses the pinned 30 km
origin change **inside the same polar cap**: shift the active mesh, RGB
and flight together without reupload or kinematic change, then admit the
new procedural patch only once the active location remains covered and
above ground. The old patch is retained if generation or admission fails.
With original-cloud HDR and the existing `--cloud-history original-browser`
opt-in, carry the last available cloud resolve camera and wind only through
that byte-identical same-cap translation. Missing/in-flight history or a
pending invalidation still resets; installing genuinely resynthesized
chart-native terrain invalidates history again rather than carrying old
screen depth. The new source atmospheric offset is not reset. This does
not change the default history or the separate guarded Mapzen transitions
below. Multi-tier polar rendering, stock mixed-band transition timing,
and Apple GPU/clipboard behavior remain open.

With a debug build, run `node native/scripts/polar-surface.mjs` from the
repository root for eight full patches compared with the pinned browser
elevation and actual scratch painter, including shifts in both directions.
The comparison ends at the RGBA input to upscaling, not the browser's
Canvas resampling or Metal filtering. To inspect the geographic transform
against the same source-only draw input, use for example
`TailfinMetal --check-polar-surface arctic 1000 -4000 --polar-origin 88.5,180`.
The probe compares raw native positions to the pinned original
`worldToGeo`/reprojection at both poles and antimeridians and verifies that
chart admission cannot change the sampled image or elevations.

## Opt-in wider procedural polar coverage

For a standalone analytic cap, add `--polar-coverage original-browser` to
`--polar-surface arctic|antarctic --renderer experimental-hdr`. A complete
220 km far and 64 km mid terrain pair permits covered flight beyond the
previous 32.64 km square. The established near 256-square source is bit
identical wherever the same near center is selected. Reuse the existing
indexed clipmap to avoid reducing nearby relief to the coarse far lattice,
with fragments clipped to the admitted far rectangle. New far/mid heights
are original analytic values evaluated at the native grid endpoints; their
256-square color bytes match the pinned painter's pixel centers. Far/mid
focus uses the original optical normalization, camera bias, snap and
strict distance thresholds. A cached region may move only by swapping a
complete admitted three-band set that covers the active aircraft above
ground. An incomplete or late update retains the previous buffers and
the reset returns to the initial set.

No map provider, satellite tile or water classification is used. This
separate candidate does not claim the original 1024/1536-height textures,
Canvas upsampling, full directional detail policy, or Apple/visual parity.
The existing optional `--polar-rebase original-browser` (with an in-cap
`--polar-origin`) can recenter this complete three-ring field without
rewriting the active height or texture bytes. Keep all translated bands
until new chart-native bands cover the actual aircraft safely; new
geometry invalidates history, rather than misregistering old depth.
Pending launches, wrong hemisphere and out-of-coverage or below-DEM
admissions retain the old field. The guarded Mapzen route below may
also select this mode; the default polar drawing is unchanged.
`node native/scripts/check-polar-coverage-rebase.mjs` verifies exact
geography, byte-preserving relocation and distinct new source generations.
`node native/scripts/check-polar-coverage.mjs` compares the actual linked
native coverage to the pinned source and confirms the prior far field
still provides terrain 98 km away.

## Original diffuse polar slopes on admitted bands

Set `--polar-macro-normals original-browser` with the standalone
original-cloud HDR `--polar-coverage original-browser`. Each of the
three actually bound analytic bands produces the pinned packed X/Z
normal field, including its known shelf and texel rules. The terrain
shader blends slopes and rebuilds the original unit normal for dry
diffuse lighting instead of treating the curvature of the display
mesh as local terrain slope. Draw geometry, stored heights, photo RGB,
physics, water classification and existing defaults are unchanged.
Carry all three verified textures only through the exact translated
same-cap holdover; resynthesized bands stage all new slope resources
with the new height/color tuple before commit. An incomplete or
mismatched set cannot stand in for the old complete scene.

For low solar angles, optionally add `--polar-terrain-sun original-browser`
to that same complete packed-normal polar mode. Dry terrain samples the
original eight-horizon probe distances on the red channel of the
current admitted 64 km mid band, with endpoint-centered UVs and the
source mid feather/softening. Its direct diffuse term changes; ambient,
wet optical inputs, classification, geometry and physics do not.
The default analytic band is 256². Also opting into `--polar-packed-mid
original-browser` uses the original 1024² resolution for both the
receiver and every occluder, from the same admitted texture as the middle
slope and vertex height. This dry experiment still requires macro normals;
it does not change wet optics or claim Metal pixel parity. No new asset or
provider request is involved.

`node native/scripts/check-polar-terrain-sun.mjs` compares actual
linked 256² and 1024² polar packed planes in both hemispheres, original
pinned TSL, and emitted MSL arithmetic on a portable CPU shim. It rejects missing
wide/high/normal prerequisites and overlapping generic terrain shadow,
and confirms outside-mid and high-sun controls.

A further independent `--polar-land-material original-browser` factor
selects only the complete standalone Antarctic dry scene with packed
normals and low-sun sampling. Its matched current terrain draws reuse
the existing original land material (snow and glacier tint, procedural
relief, sky and bounce light, and specular). Photographic contrast and
small-scale slopes use the current native three-band analytic source.
The material is feathered back to the previous control as the finite
far-band support fades; this does not invent the browser's outer mip,
full-resolution inputs, actual imagery, or transition pixels. Arctic
water, dynamic mapped classes, DEM/physics and defaults do not change.

`node native/scripts/check-polar-land-material.mjs` compares the three-band
color/gradient composition against the pinned source under the full
finite interior with real original polar scratch colors and boundary
scalar controls. Preview still requires an Apple GPU and matched original
conditions. The deliberately shared land shader is not rewritten here.

The independent `--polar-water-clouds original-browser` option requires
the admitted Arctic HDR wet receiver. It applies the existing original
three-band cloud reflection to only the wet result, after dry terrain
and the local ice/lead partition have been resolved. It uses the same
physical field/light cache and solar key available to that HDR draw,
never an older or alternate scene. In clear/hidden clouds the cache is
not baked for this receiver and the clear reflection remains identical.
Dry light, float geometry, wet classification, direct sunlight, waves,
Antarctica, ordinary linked water, and defaults remain separate. The
source lunar volume-key mode, actual rendered color, and live GPU
performance require independent proof.

`node native/scripts/check-polar-water-clouds.mjs` executes the pinned
cloud field on the identical procedural texture bytes; quantizes and
samples matching sparse near/far cache texels on admitted deep-water
sites in the actual Arctic bands. It reports the Fresnel-weighted cloud
replacement, not output color or rendered pixel similarity. Three
clear poses preserve exactly zero cloud contribution.

An independent `--polar-detail-profile original-browser` option gives
the complete standalone polar scene the pinned original camera/altitude
near layouts. It selects 28, 14 or 9.2 km at the original inclusive
altitude thresholds, or 920, 1,860, 3,850 and 6,650 m for the original
lens ranges. The actual optical direction and lens focus choose the
rect, with the original snap/tie and strict recenter rules. Both height
and color are generated for the exact same complete analytic rect;
the 220 km far and 64 km mid rules are unchanged, and source resolution
and streamed cadence are still not implied. Chart translations retain
the committed near profile along with its exact held height/color
bytes. Replaced geometry invalidates depth history; a stale camera,
unsafe altitude or loss of old coverage retains the previous full
tuple. The default 32.64 km near pilot and Mapzen transition are
unchanged.

Standalone polar flight can select `--cloud-history original-browser`
with `--renderer experimental-hdr --cloud-field original`. The pinned
browser's ordinary detail tile pump does not globally reset the
atmosphere. This opt-in therefore keeps the active cloud history on an
ordinary admitted detail refresh in the same chart. Explicit weather,
aircraft, camera/region/visibility and solar transitions, the normal
camera thresholds, and a canonical chart rebuild still invalidate it
as appropriate. The default native action on detail replacement is
unchanged. The moving detail test verifies the policy, not Apple cloud
pixels or ghosting.

The separate `--polar-cloud-phase original-browser` opt-in requires an
explicit matching `--polar-origin LAT,LON` and original-cloud HDR.
It seeds only clouds and the hero anchor with the original geographic
reset on launch/Reset, without Flyby's six automatic weather steps.
The original shader's weather clamp is separate from the true cap
position; translated charts retain the sampled cloud-space points.
It neither enables a raster source nor moves the elevation, ocean or
camera and is off by default. The linked source comparison for
`check-mapzen-cloud-phase.mjs` covers both caps and zeros/advects
without rendering them.

With that named phase active, standalone polar flight can also select
`--output-transform original-browser` and optionally `--source-bloom original-browser`. These use the same source camera-density smoothing,
exposure, ACES/sRGB and linear bloom as the existing HDR receiver,
not an aircraft measurement or a constant exposure. The default remains
native linear. Launch refuses missing original-cloud/HDR/moisture
inputs, and the linked admission proof is not a GPU color comparison.

`node native/scripts/check-polar-detail-layout.mjs` executes the pinned
profile and recenter source, compares the resulting source-generated
height and RGB hashes to the built native path under both caps, and
exercises the stale/out-of-coverage refusals. No external provider or
Apple performance/image result is involved.

The portable `check-polar-normal-bands.mjs` compares all packed words
with the exact original CPU functions at native resolution. Source
resolution/filter limits and Apple lighting/visual verification remain
open. This flag does not enable the mode for Mapzen's pre-handoff
raster or introduce imagery.

## Original Arctic open-lead shading on the analytic cap

For the admitted wide Arctic cap, add `--polar-arctic-water original-browser`.
The renderer uses the source packed-DEM land sign, optical image support,
coast spectrum and non-tropical unsurveyed water partition on the actual
three height bands. Wet parts enter the existing native temperate ocean
receiver using the same scene's analytic colors and sky; dry parts keep
the old terrain lighting. There is no invented survey, tropical reef,
new provider, external imagery, or apron. Separately retained source
buffers are rebound after a legitimate geographic shift. No effect on
the default terrain, standalone narrow cap or Antarctic ice plateau.

The candidate is a bounded native input/filter adaptation: it does not
assert identical source high-resolution photo filters or reflected cloud
pixels. `node native/scripts/check-polar-arctic-water.mjs` checks the
literal Metal partition against the pinned source at exact generated
Arctic probes, both sides of the coast, weight transitions and the live
scope guards. Real Apple visual comparison is separate.

## Original polar sky and finite-terrain aerial transfer

Use `--sky-radiance original-browser` for the original altitude, sunward,
limb and celestial sky in explicit original-cloud polar HDR. This is
independent of terrain. On the separately admitted complete
`--polar-coverage original-browser` clipmap, select
`--terrain-aerial original-browser` to integrate atmospheric distance
using the actual curved receiver and camera. The same final transfer
applies to the optional Arctic lead composition, only within supported
terrain. It does not create pixels beyond the finite rectangle, change
weather or source depths, or affect default or nonpolar admission.
The normal portable sky/aerial probes and the polar option/scope
sequence exercise source arithmetic and failure cases, not Apple
rendering.

## Original camera-local curvature on elevation-only Mapzen

Add `--mapzen-curvature original-browser` to a covered elevation-only
Mapzen launch for the original ground position `max(DEM,0) - r²/(2R)`,
using the actual current eye and Earth radius 6,371,000 m. This opt-in
changes only drawn vertices/depth; signed elevations, terrain collision,
navigation, spectral inputs and the finite admitted footprint are
unchanged. No imagery/apron or provider permission is implied. A
disallowed/absent local terrain stream cannot opt into this branch, and
ordinary Mapzen and non-Mapzen configurations are unchanged. With this
curved geometry admitted, the separate existing `--terrain-aerial original-browser`
can integrate distance from the original-cloud HDR camera on that exact
finite DEM buffer, whether it still uses measured elevation only or has
committed an analytic continuation pair. No free-standing imagery,
invented receiver or absence of coverage is treated as air or land.
The portable source differential checks translated eyes and signed/above-sea
elevations. It is not a GPU or global coverage result.

## Opt-in Mapzen raster edge at the poles

Use `--terrain-mapzen LAT,LON --mapzen-polar-edge original-browser` for
a bounded elevation-only launch on the last Mercator tiles. This does not
start a new provider, change the default, or select satellite imagery.
The streamer clamps the sampling apron to the real outermost row just
inside Mercator, as the original does. A mesh point beyond the tile edge
uses the pinned original Arctic or Antarctic elevation function. The
title/status distinguishes a mixed mesh; only genuine tile responses
enter the existing provider cache. Missing real data retains the last
complete mesh, never becoming procedural inside the tile domain.

The opt-in starts on the original non-polar side of the 85.05° launch
gate and needs at least some real tile domain in each admitted window.
It is not a global transition into the separate procedural polar chart,
a polar geolocation feature, a cross-origin rebase, or a claim that a
procedural site is measured elevation. It cannot be combined with the
map, capture, authored imagery or rebasing paths.

`node native/scripts/check-mapzen-polar-edge.mjs` compares the actual
loader with injected Terrarium data to the original source's bilinear
and polar sampling at both hemispheres, crossing the longitude seam.
Six windows match 99,846 pinned original Float32 results exactly, including
58,308 analytic sites and 774 real half-texel apron sites. The cache-only
CLI reopens the genuine tile-shaped fixture with no transport; fully outside
windows and missing real cells are refused without changing the last mesh.
No provider is contacted. Actual Apple rendering of the mixed surface
remains open.

Separately choose `--mapzen-polar-edge original-browser-continuation` to
permit elevation-only flight into windows completely beyond the outer
raster row. Start in the same non-polar chart, optionally specifying a
geographic `--start-at LAT,LON`; for example:

```sh
TailfinMetal --terrain-mapzen 85.04,180 --mapzen-polar-edge original-browser-continuation --start-at 86,-179.9
TailfinMetal --check-mapzen-terrain 85.04,180 --from-cache /path/to/existing/tailfin-cache --mapzen-polar-edge original-browser-continuation --start-at 86,-179.9
```

This explicit mode uses the original linear latitude extension within the
initial Mercator chart, without wrapping rows or fetching, storing, or
claiming tiles for entirely analytic windows. In-domain points still need
all real tile reads before a mixed window can replace its predecessor. An
all-analytic window is labeled separately in the app and checker; it is
not measured elevation. The portable probe now also checks eight truly
tile-free windows, empty-cache headless launch, cancellation, and exact
geographic continuation on both antimeridian sides. It still refuses to
advance an unrecentered chart through the physical pole. The explicit companion `--mapzen-polar-chart original-browser` upgrades
an entirely analytic continuation to the original dedicated polar chart
after the source 30 km threshold. The complete local analytic cap and its
GPU buffers are staged before shifting the aircraft and chart together.
No measured window is replaced by the forward arm. A returning aircraft
can take the guarded inverse transition after the original rebase
threshold only when every bilinear tap of a new 16 km measured window
lies inside Mercator. An asynchronous request uses the same already
admitted Mapzen provider and cache, then atomically admits the complete
DEM and the aircraft's current geodetic position, retaining its motion.
Missing/coarse substitute, mixed, too-low, or reset-superseded scenes
leave the previous complete cap; Reset restores the launch. The
`--check-mapzen-polar-return` plan uses no provider and its optional
`--from-cache` run is cache-only. Linked
`check-mapzen-polar-return.mjs` verifies both hemispheres and both
date-line sides, partial-cache recovery and terrain-height refusal.
Stock mixed-band transition timing remains open. The forward cache-only
checker reports a concrete handoff only when it can prove both inputs. Linked `check-mapzen-polar-handoff.mjs`
compares the original shifts and both procedural texture hashes across
both hemispheres and both date-line sides. This is portable evidence;
Apple rendering, stock imagery and global map parity remain open.

For the original-cloud HDR curved Mapzen route, the existing polar
chart opt-in can additionally select `--mapzen-polar-wide original-browser`.
The measured side still owns only one complete local DEM with clipped
draw coverage and no photographic input. The optional ring slots are
inert until the fully analytic handoff can stage all three bands
(220 km far, 64 km mid and the unchanged near lattice) in the same
committed terrain/flight transaction. Both ordinary same-cap recentering
and safe complete measured re-entry keep their existing checks; returning
and Reset drop every analytic band together. No synthetic terrain can
replace a partial measured footprint, and there are no added providers,
imagery, samples beyond the active boundary, or required new cache tiles
in the offline proof. Native linked cache-only checks compare the exact
whole wide tuple independently at both poles and across the date line.
The default narrow path, measured raster, stock mixed bands and Apple
hardware remain separate.

For standalone dry wide polar flight, `--polar-packed-mid original-browser`
optionally uses the stock 1024² packed analytic middle elevation in
the clipmap's vertex heights. A changed middle tile is generated and
packed for the exact admitted rectangle before the entire replacement
commits; an unchanged middle keeps its texture. The physical flight
grid and source photos still use the existing 256-sample rasters, and
the 256² far and near inputs are not substituted. The option requires
original-cloud HDR. Chart rebase and land material independently require
the complete packed tuple; water additionally requires the separate
packed Arctic receiver opt-in below. The separately opted-in
dry terrain-sun path may also use its red channel. The
separate macro-normal opt-in can use the same admitted middle texture's
green/blue slopes while far and near slopes stay at 256 square. With
normals off, the higher middle height does not enable the normal
shader. Linked source packing, height and slope comparisons are not
Metal or full polar parity.

The separate `--polar-packed-detail original-browser` option requires
both the explicit stock moving detail profile and the 1024² packed middle
option. It supplies the clipmap's detail **vertex** heights from the
original 1536² packed analytic lattice, with the source's .0008 UV clamp,
endpoint texel centers, and existing ring feather. When the separate
macro-normal option is also set, the same checked detail texture provides
G/B for dry land slopes, with the same non-power-of-two endpoint mapping.
Without macro normals, this option changes vertex height only. The far
ring, 256² flight collision/height check, detail photo and water paths
remain unchanged. Altitude and lens-driven profile changes pack
only a changed detail band; the prior texture may be reused only for an
identical covered profile, chart, source generation and payload. Both
packed textures stage before publishing the single new scene, while
stale, canceled and incomplete requests leave the old scene intact.
Reset restores the exact initial resources. This is still a dry,
original-cloud HDR experiment, not a measured coverage or Apple visual
result. `node native/scripts/check-polar-packed-detail.mjs` compares both
poles at the standard 14 km and lens-focused 920 m extents to the complete
pinned browser payload and exercises the mismatch and option guards.

For the same dry route, `--polar-packed-far original-browser` additionally
requires the explicit near detail option. It supplies the 220 km far
band's original 1024² analytic texture, shared by source height and
optional macro slopes. The original far blend uses the four fixed
interior quadrant heights, source inland test and procedural shelf, then
the original middle and near feather weights. Complete new texture
tuples stage together; exact unchanged far data stay in place. The
existing admitted clipmap extent and water, photo, physical flight and
default paths remain unchanged. This is not a grant of farther map
coverage or a rendered result. The offline packed-band check verifies
both exact far payloads, source branch and option controls.

The separate Antarctic `--polar-land-material original-browser` and
source terrain-sun options may be combined with the **complete** packed
far, middle and moving detail set. This lets the original dry material
sample the same far shelf and red height fields as the vertices, including
the 1536² near texel centers. The existing 256² material and its raw
photo inputs are unchanged; images, material appearance and GPU precision
are still not validated against the browser. Partial high-resolution
material and Arctic land material remain refused.

A named same-cap `--polar-rebase original-browser` can also use the
complete dry packed tuple. At the original 30 km threshold the active
three original-sized textures are re-expressed in the new chart without
rewriting or lowering them. All old layout/RGBA/height identities and
translated bounds are checked first, including the current profile. The
held draw preserves the old shelf noise phase and snapped clipmap basis
until the canonical new field replaces all three together. A
new native chart field then stages all of its own resources before it
can replace the complete held scene; a bad/canceled request leaves the
previously committed set. A partial packed tuple cannot use this mode.
The offline check crosses the date line in both hemispheres, checks the
held physical flight and source digests, and refuses a wrong displacement
or changed held pixels. This is not an observed Apple transition.

The separate `--polar-packed-water original-browser` option is only for
the Arctic scene with the complete packed tuple, original macro normals
and explicit Arctic-water option. The existing lead shader then receives
the original per-fragment packed elevation, slopes and coverage (R/GB/A),
including the original far shelf and both ring feather weights. It does
not change imagery, waves, reflection or cloud shader rules. The prior
256² water branch remains byte-identical; partial bands, Antarctic water
and chart rebase cannot use this option. The separate terrain-sun option
may be combined on this packed route: the original eight middle-grid
horizon probes multiply the wet receiver's direct transmittance, without
changing the storm, reflection or wave inputs. The linked check evaluates
original TSL against the exact stored analytic packs, not measured shore
data or a Metal render.

Ordinary same-chart native cap refreshes now retain unchanged Metal
band resources by exact generation, placement and payload bytes. The
complete new render tuple is installed only after all changed bands are
staged; a chart rebuild still uploads its new source rasters. With
optional normal maps on and only the detail band changed, this avoids
repacking two 256² slope maps and uploading 1.5 MiB of unchanged mid
height/color and far/mid slopes. The portable moving layout witness
checks those reuse decisions against the actual source hashes; this is
not a measured frame-time improvement on Apple hardware.

The separate opt-in `--mapzen-polar-water original-browser` requires
that wide original-cloud HDR transition. It uses the existing Arctic
open-lead optics only after the active, complete Arctic tuple has been
committed and its exact height buffers are bound. The measured chart,
short or uncommitted windows, Antarctica, and return/reset keep the
existing dry material. This does not introduce a raster provider, a
near/far apron, wave-origin changes or cloud reflection. The optional
cache-only headless witness reports material eligibility, not a rendered
image, and verifies identical height and RGB hashes.

## Optional Mapzen elevation cache

Give the application an existing dedicated directory:

```sh
TailfinMetal --terrain-mapzen 46.58,7.98 --world-tile-cache /path/to/tailfin-cache
TailfinMetal --terrain-mapzen 46.58,7.98 --world-tile-cache /path/to/tailfin-cache --mapzen-cache-only enabled
TailfinMetal --check-mapzen-terrain 46.58,7.98 --from-cache /path/to/tailfin-cache
TailfinMetal --tile-cache-usage --mapzen /path/to/tailfin-cache
TailfinMetal --tile-cache-clear --mapzen /path/to/tailfin-cache --confirm
```

The live path first reuses valid cached elevation tiles, then requests only missing tiles. Successful decoded Mapzen tiles are shared across geographic starts within this cache, under a provider-specific namespace. The same original 2,400-entry eviction policy as the local paired cache checks every 64 writes and prunes to 2,040 (about 450 MiB of payload at 2,400 decoded tiles). This is an opt-in durable working cache, not an offline world downloader. No expiry is imposed; clear it if you want fresh provider data. Another process holding the lease disables disk use in the live path, while the offline checker explicitly refuses a busy cache. A complete in-memory mesh can survive loss of connectivity, but an uncovered window pauses flight rather than fabricating terrain. Missing or malformed transfers never enter the persistent cache.

The explicit live `--mapzen-cache-only enabled` arm requires an existing owned
Mapzen cache. Initial and rolling measured terrain, Reset and cap return
share the same no-transport provider closure. A missing/busy cache or
missing tile does not reach any server: initial measured loading refuses
incomplete coverage, and an already rendered window or analytic cap
holds during uncovered movement or return. This switch applies only to
Mapzen elevation, not other independently enabled app features.

The headless `--from-cache` checker never makes a network request; it fails cleanly when the start lacks complete disk coverage. **Map cache** in the flight menu can show or clear the active cache. Clearing does not evict the already rendered mesh or remove unrelated files. Cache paths stay local and can reveal which terrain regions were fetched, so keep the directory private. Cache support here covers only anonymous Mapzen elevation and never enables Esri, EOX, satellite imagery or exported media rights. AppKit and Apple GPU behavior have not yet been exercised.

## Experimental live Mapzen elevation rebase

```sh
TailfinMetal --terrain-mapzen 84.7,179.9 --mapzen-rebase experimental
```

The flag is off by default. It works with the optional Mapzen elevation cache.
Atlas, album, framed capture, night overlay and paired imagery are excluded:
they have separate scene/admission state that this elevation-only path does
not change. The world coordinate origin moves to the aircraft only after
crossing the browser's 30 km threshold. The current mesh is re-expressed in the
new chart without resampling or rewriting its GPU heights; the aircraft pose,
geo HUD and layer origin change together on the rendering thread. Subsequent
tile requests use the persistent provider chart and reproject their meshes
before admitting them at the aircraft's **current** position. An incompatible,
missing, cancelled or pre-reset result cannot replace the visible window.

`node native/scripts/global-scenery.mjs` verifies this coordinator and the same
TerrainStreamInput path with gradient Terrarium PNGs over localhost, including
both longitude wrapping directions and chained rebases. This is not a live
GPU run or a benchmark, and does not adopt the original browser's adaptive
global tile atlas, polar handoff or regional source zoom/layout recomputation.

## Experimental paired local flight rebase

```sh
TailfinMetal --world-surface /path/to/paired-tiles --world-rebase experimental
```

This is opt-in for caller-supplied local paired elevation and imagery only.
The tile and mask readers stay in the launch chart. Once the aircraft is more
than 30 km from the view origin, the render frame re-expresses the whole admitted
pair and keeps the same raster and height-buffer handles. Alpha classification
bytes are retained alongside RGB, and any local building geometry is moved to
the new chart before the surface, aircraft and view origin are committed.
The current scene is retained if relocation or upload fails.

Later rolling requests are mapped back into the fixed provider chart. A complete
candidate must overlap the aircraft's current position before the usual paired
fade is staged; the old raster supplies the overlapping pixels (including
classification) at the beginning of the fade. The render chart does not move
in the middle of an active fade. Failed, stale and cancelled requests retain
the previous admitted scene. The option does not combine with Atlas, album,
framed capture, night imagery, custom harbor or live licensed imagery. The
existing provider-cache opt-in and locally generated water/vector surfaces remain
available independently.

`node native/scripts/paired-world-rebase.mjs` runs the same coordinator and
paired file reader with synthetic gradient DEM, imagery and R8 parcels, over an
out-and-back high-latitude date-line route. It checks paired fade endpoints,
preservation of alpha and height bytes through two rebases, vector reprojection,
and deliberate corrupted-mask retention and recovery. No external data or imagery
rights are granted by this mode. Actual Apple rendering, GPU resource reuse
and visual continuity remain to be checked on hardware.

## Cohesive local far / mid / detail updates

The original browser can publish progressively by tier. That remains Tailfin
Metal's default. For paired local tiles that must advance together, add
`--terrain-cascade-cohesion experimental` to
`--terrain-cascades-experimental DIRECTORY --terrain-cascade-motion experimental`.
Keep `--terrain-clipmap experimental` or adaptive tiers as before if desired.

All three initial rings are required. Their `surface.json` files must declare
the same nonempty `revision` and exact latitude/longitude. The revision names
one immutable authored dataset: common horizontal anchor, elevation datum and
RGB color interpretation. The reader still uses Terrarium elevation and opaque
sRGB imagery and does not infer a datum or convert between datasets. It
checks the exact manifests at preparation and admission; edit the dataset
only between launches. If using `--terrain-rolling-atlases DIR`, put the same
revision plus one newline in a regular `source-revision` file in that atlas
directory. That marker is checked before and after staging the three texture
and optional packed-DEM resources; it does not grant provider rights.

A touched ring whose original adaptive cadence has not elapsed will hold the
whole update. Once ready, every touched ring must supply a complete pair or
nothing publishes; untouched complete rings can be reused. A missing image or
height field, wrong placement, report from an earlier request, cancelled upload,
or altered manifest leaves the previous admitted trio untouched. The existing
pinned distance/feather weights and CPU terrain margins do not change. No
new network or source assets are involved.

`node native/scripts/cohesive-cascade.mjs` exercises actual local reader/CLI
and fixed/adaptive staged admission at a synthetic 78°N date-line route,
including missing assets, strict-vs-progressive control, and upload refusal.
Metal and native visual behavior still require Apple hardware validation.

## View-prioritized local refinement

For an opted-in local adaptive flight, add
`--terrain-cascade-progressive experimental` alongside
`--terrain-cascade-motion experimental`, `--terrain-cascade-tiers experimental`
and `--terrain-cascades-experimental DIRECTORY`. It is off by default and
cannot be combined with cohesive updates or the separately packed rolling
atlas. No credentials, new data source, or persistent cache are involved.

Between recenter/profile changes, the original browser scheduler's
260 ms idle gate gives detail, mid, then far the chance to refine. The
same view-dependent score, ring job caps, parent zoom ordering and X wrapping
select the next 12 local decoded reads at most, interleaving elevation and
imagery per job. Byte counts, LRU and paired admission still apply; loading an
individual tile cannot change the visible terrain. The application stages one
paired upgrade at a time. Fine pages can cover only part of a window, but
real parents must fill everything else without fabricated pixels or elevation.
If no complete upgrade is possible, retain the last committed pair. The
native sampler records the actual elevation zoom and base/top imagery zoom
at each enabled grid sample. An unchanged provider chart and lattice can
publish new fine regions at the same zoom, only if no previously covered
sample loses resolution and the resulting RGB or height bytes change.
An identical revisit never triggers another upload. The optional signature
uses at most two bytes per sample, or 132,098 bytes for a 257² grid; the
existing tile cache does not grow. A stationary target remembers up to
1,024 already warmed successes independently of pixel-cache evictions;
turning the camera reprioritizes unseen pages without cycling the old ones.
The native rendering scheduler and upload must still admit the replacement.
This is not the browser's global network atlas or its 24-request network
queue, and it does not implement satellite fallback or establish Metal
performance parity.

`node native/scripts/progressive-terrain.mjs` compares frame selection against
the pinned original TypeScript. It checks the original compositor's page
placements and runs the same two same-zoom arrivals through the native
reader and rolling coordinator over synthetic localhost transport. It
does not compare rendered GPU pixels.

## Offline Atlas and Flyby coverage

The original browser can direct its detail ring at the filmed subject
instead of the aircraft. A saved survey or formation Flyby can likewise
stage offline from an existing paired tile pack when the launch and subject
fit one native lattice. The usual aircraft-centered grid wins when it
covers both; otherwise try a balanced placement on the same snap lattice.
No extra geometry, lower resolution requirement, imagery provider, export
permission, or remote request is added. A missing DEM or image, cancelled
handoff, or subject too far for one grid leaves the current flight unchanged.

When rolling after an accepted local Flyby, continue to include the target
while the lattice can also cover the aircraft and its two-second lookahead.
Once that is geometrically impossible, prioritize forward flight instead of
locking the aircraft to an old camera target. This is a bounded local
equivalent, not the browser's full multi-tier survey footprint. The existing
`node native/scripts/atlas-handoff.mjs` gate verifies covered wide and
date-line views, the motion/release decision, and failure retention without
an imagery provider or Metal rendering.

### Original geographic cloud phase on elevation-only Mapzen

Add `--mapzen-cloud-phase original-browser` to admitted elevation-only
`--terrain-mapzen LAT,LON --renderer experimental-hdr --cloud-field original`
with an optional existing cache. The admitted aircraft coordinates
(including the separate analytic continuation, if requested) now seed the
same original geographic weather/hero shown by an ordinary geographic
relocation, without the six weather-restore ticks. The default Mapzen
weather arm and existing local paired Flyby phase are unchanged. This
does not invent a photograph, enable a tile provider, or change land,
water, the cloud profile or its rendering budget. Missing original HDR
or a disallowed mixed world refuses this arm rather than selecting another
cloud placement. Reset reuses the proved launch chart; airborne chart
changes move the weather frame without restarting it. The inverse
polar handoff uses the aircraft's actual completed translation, not the
earlier request position, when moving cloud, rain and thunder coordinates.

With that admitted geographic phase active, the existing
`--output-transform original-browser` applies the original camera
density, ACES and sRGB transfer to the completed HDR frame. Optional
`--source-bloom original-browser` still requires the original color
path. Phase alone leaves the default display untouched. An absent
cloud field, missing camera sample, conflicting world or legacy
startup cannot be presented as original color. Local paired
display flags and mapped scenery remain unchanged.

`node native/scripts/check-mapzen-cloud-phase.mjs` replays exact pinned
original geographic reset, chart-shift wind and stable hero through
measured/collar/polar coordinates (no tile requests or Apple proof).

### Original geographic cloud phase in a local flight

On a real paired `--world-surface`, launch the ordinary app with
`--renderer experimental-hdr --cloud-field original --flyby-cloud-phase original-browser`.
This opt-in leaves the terrain, water and imagery chart untouched. It translates
only the original cloud field and clear anchor into the admitted local scene.
Saved Flybys and accepted album revisits restore the destination's geographic
phase and six source weather-settle steps; a live Atlas jump with automatic
weather disabled keeps its selected conditions and does not settle. An unframed
local launch seeds from its selected chart. A manual weather change settles the
new wind without moving the aircraft or playback clock.

The same active cloud point survives local origin translation; a refused or
cancelled landing cannot reseed the current weather. Default and frozen
capture paths are unchanged. `node native/scripts/cloud-launch-phase.mjs`
compares the phase against executable pinned original source; it does not
validate moving GPU clouds, their temporal output, or original visual parity.

### Original display color in an ordinary paired flight

Keep the locally admitted HDR setup and geographic cloud phase above; add
`--output-transform original-browser` to use the original camera-derived
exposure, ACES color transform, and sRGB encoding. Add
`--source-bloom original-browser` separately for the original restrained
five-level bloom. Bloom without original color refuses; no option changes
the terrain/imagery provider, standard launch, or frozen-capture settings.

The live exposure has an independent camera-position cloud sample. Aircraft
visibility, body density, HUD, and frame pixel alpha do not stand in for
the camera. An admitted relocation samples its six clamped weather updates
from the new chart before the next motion frame; a manual weather change
settles the new wind without moving the aircraft. The camera history keeps
running during a temporary renderer fallback; the HUD does not report
original color/bloom as active without a valid HDR submission.

`node native/scripts/check-live-display.mjs` executes the pinned browser
filter and exposure rules over live weather sequences and launch choices.
The existing display and bloom arithmetic checks remain independent; none
is an Apple runtime, moving-original image, or complete atmosphere match.

### Golden Cumulus at high coverage in live local HDR

For an independent original-shape comparison, add
`--cloud-turrets original-browser` to the HDR local world/original cloud
field/geographic weather setup above. The pinned original keeps the 8,400 m
preset height below raw coverage 0.72, smoothly adds up to 3,000 m by 0.95,
and approaches the changed height at 3.4/s with its 0.1-second tick cap.
Weather presets still snap the source style on changes; normal ticks and
the same six settlement ticks update the actual cloud volume and camera
density with a shared top. Height changes use the existing cumulative
105 m cache threshold, not an unconditional rebuild every frame.

The option leaves baseline and frozen takes untouched and does not change
coverage, terrain, or provider data. `node native/scripts/check-cloud-turrets.mjs`
compares the complete native column's changing and unchanged fields with
the original TypeScript routine. No Apple runtime or temporal pixel match
has been verified at this checkpoint.

### Opt-in original moon key for cloud volume

In ordinary original-cloud HDR flight, add `--cloud-volume-key original-browser`.
The camera-facing cloud raymarch and both cached cloud-light volumes switch
from the sun to the pinned original moon direction below −4°, following the
source's −11° through −4° fade and blue radiance. The sky, direct water
lighting/glint, solar shaft color/phase, exposure, and terrain keep their
solar input. Within the shaft sampling, cloud visibility follows the
same volume key as the cached light, not a second sun-directed cache.
Daytime and all old defaults keep the existing native solar fields.

With `--ocean-reflections original-browser` on an already admitted local
classified pair, the original three-band water receiver binds that same
actual cloud cache key and color rather than reusing the geometric sun.
It changes only reflected cloud radiance in admitted wet areas, not the
water classification, direct glint, coastline, land, or fallback sky.
`node native/scripts/check-cloud-water-key.mjs` checks both source keys,
the literal original band composition, and the no-intersection control.

The paired surface transmission can also use the staged volume key when
explicitly selected with `--cloud-surface-shadows experimental` and
`--ocean-cloud-sun original-browser` on that regular classified pair. The
source's directional visibility test uses the same positive-altitude
moon at low sun angles, without replacing the geometric sun/terrain
horizon or direct-light color. Disabled clouds are still neutral.
`node native/scripts/cloud-surface-transmission.cjs original-volume-key`
checks the real native receiver against the original sampling equations.

The opt-in still refuses frozen captures, the generic solar-only scene
receiver, the alternate reflective terrain material, or unavailable
original-cloud HDR. It is not in the locked Golden/Ridge runs. This does not make
moonlit photos, surfaces, cloud history, diurnal motion or the full
original light graph verified. Compare separately on real Apple hardware
before enabling it for anyone by default.

`node native/scripts/check-cloud-volume-key.mjs` runs 6,413 pinned moon
and daylight source cases (38,478 value comparisons), with exact Swift
key/color results and maximum portable Float32 selector error of
1.10e−7. Changing only moon color leaves the light bake reusable;
sun-to-moon and back invalidate both light volumes without renormalizing
the field. The portable Clang layout check independently verifies both
uniform layouts and shader stages. These are not Metal compilation
or physical twilight images.

### Original camera response for clouds and precipitation

Add `--cloud-camera-response original-browser` independently of original
display color, on the existing HDR/local world/original field/geographic
weather setup. The original browser uses the *smoothed camera-local*
moisture for its near cloud fringe, history/changed-light confidence and
visible rain and vapor. This opt-in uses the same tracked camera sample
in the native HDR near/resolve graph and in the existing precipitation
and windshield path. It does not replace the body probe used by flight
physics, audio, or instruments. If the camera sample isn't valid, the
HDR treatment is not admitted instead of silently substituting the body.

`node native/scripts/check-cloud-camera-response.mjs` exercises the actual
procedural field, independent body/camera positions, and the existing
portable near-ray loop. Live Metal output at this checkpoint, including
real flight across a cloud edge, remains unverified.

When an opt-in rolling map actually accepts a geographic origin shift,
exterior rain and vapor keep their separate original floating particle
patterns relative to the camera. Both wrap against their common multiples;
a refused, stale or cancelled terrain replacement does not move them.
An explicit Flyby / Album / flight reset clears their origin as in the
source. No provider or scenery files change and an ordinary nonscrolling
capture still binds zero. `node native/scripts/precipitation.mjs` verifies
the source origin transfer with both particle boxes as well as the existing
wetness and wind clocks. Live GPU weather continuity needs Apple verification.

For an independent original cockpit-cloud optic, add
`--cloud-cockpit-wisps original-browser` only alongside
`--cloud-camera-response original-browser`. In a real cockpit and local
cloud above its source threshold, three short sampled cloud layers are
composed over the already resolved sky/terrain, before lightning and the
windshield. They use the camera ray, measured scene distance and the
original horizontal flight-velocity direction, not camera aim or fuselage
pitch. Outside that view the ordinary composed scene is unchanged. This
does not add an aircraft, change any control, or affect frozen stills.

`node native/scripts/check-cockpit-cloud-wisps.mjs` compares literal Metal
arithmetic to the pinned original with controlled texture taps and depth.
A physical Apple run inside moving clouds is still needed.

## Complete 220 km fixed far supply (local opt-in)

The pinned browser layout at Lofoten chooses z9 elevation and z9 imagery
for its 220 km far footprint. At this launch anchor, the native bilinear
apron requires 81 tiles **per layer**, which the old fixed 24-per-layer
admission cap rejected even if every file was supplied. A curated local
far ring may explicitly set `wideFarCoverage: true` in `far/surface.json`.
The fixed reader then allows up to 128 decoded tiles per layer; its regular
48-entry working cache is unchanged. This is limited to the actual
220 km paired far ring, not the normal local pilot, remote readers,
alternative sources or adaptive progressive selection. The opt-in requires
a local decodable elevation and image file for every needed address; a
missing, malformed or linked input does not create a partial scene.

Before any data acquisition or Apple work, run:

```sh
"$APP" --plan-local-far-supply "$CASCADE"
"$APP" --check-terrain-cascades "$CASCADE"
```

Both accept an optional starting latitude/longitude pair. The first command
needs only the local `far/surface.json`: it reports exact required,
missing and invalid files, counts the decoded bytes, and reads **no** raster
bytes. The second actually samples the files; it separately reports every
loaded ring. This does not authorize providers or establish imagery parity.
For the public Lofoten launch anchor an original-layout starting manifest
has `cascadeGrid: 257`, `spacing: 859.375`, `baseDEM: 9`, `baseColor: 9`
and the explicit opt-in. A complete pair is only the first far tier, not
the z11/z12 mid tier, aircraft-altitude fine atlas, coastline, or coverage
outside that window. The existing six z10 tiles do not supply this fixed
z9 pair. `node native/scripts/local-far-supply.mjs` drives the built
reader and inventory with independent tile address math and disposable
synthetic fixtures, not provider files or hardware results.

## Original aerial perspective on fixed paired tiers

`--terrain-aerial original-browser` can also be applied when separately
loading a complete fixed local `--terrain-cascades-experimental` triplet
with paired far, mid and detail, original clouds and HDR. This uses the
same altitude-integrated fragment/eye path and existing paired far
buffer, without modifying the tier composition, masks, source colors or
camera. No procedural horizon is admitted. To carry the same effect across
rolling local coverage, enable the existing cohesive source seal with
`--terrain-cascade-cohesion experimental`. Each HDR draw still requires the
currently committed far pair and both fully opaque mid/detail tiers; a
stale, incomplete or unsealed window never changes the receiver. The
coordinate rebase keeps the real view/fragment path together. Progressive
unsealed and clipmap cascades remain outside this arm; ordinary single-pair
and frozen paths keep their former checks. This is one source optical factor,
not identical world coverage, provider data, Metal output or performance.

## Original final atmospheric transfer on local buildings

With `--terrain-aerial original-browser` enabled for an original-cloud HDR
local world, add `--city-aerial original-browser` to apply the same atmospheric
transfer once, after facade illumination, to the exact projected building
point. It replaces only the native constant-color distance fog. Ordinary and
photo-facade HDR pipelines use the same current paired flight uniforms;
legacy rendering and launches without the new switch are unchanged.
The option refuses a start without admitted local vector building geometry or
with city drawing disabled. No transfer is reported on a frame without a city
draw. Nothing acquires provider data, expands coverage, changes facade
materials, or modifies frozen capture recipes.

`node native/scripts/check-terrain-aerial.mjs` compares the unchanged terrain
vectors and projected/flat already-lit building RGB, including bright night
emission, against executed original TSL. The proof is for the final source
transform, not Apple pixels or general building/Manhattan parity.

## Atlas language changes with local original catalogs

The regular `--atlas FILE` remains a single-language catalog. For live
language changes in search, saved/recent entries, Atlas/Flyby review and the
active place name, add `--atlas-locales DIR`. Supply all 13 local variants
from the existing pinned source exporter:

```sh
mkdir "$ATLAS_LOCALES"
for lang in en zh-CN zh-TW ja ko fr de es pt-BR it nl pl ru; do
  node native/scripts/export-local-atlas.mjs "$lang" "$ATLAS_LOCALES/$lang.json"
done
```

Only labels, local aliases and filter text can vary. An absent or altered
manifest, symlink, reordered route, changed ID, position, camera, weather or
launch metadata refuses the whole extra directory before play. Bookmarks,
recent IDs, currently loaded terrain/pose and typed-place captions are not
rewritten. No terrain, model, image, or provider data is included by the
exporter. `node native/scripts/atlas-language-catalogs.mjs` checks this
against the portable built executable and all actual source catalogs;
AppKit interactions still require hardware acceptance.

## Original water phase through paired local rebases

The original browser carries ocean coordinates across an origin move.
The regular native coastal shader formerly used only the new render
coordinates, changing its entire wave/foam phase when paired terrain
rebased. For the local HDR pair, opt in using:

```sh
"$APP" --world-surface "$WORLD" --world-rebase experimental \
  --renderer experimental-hdr --ocean-surface experimental \
  --ocean-phase original-browser
```

The material now evaluates water position and its derivative footprint
in the same stable provider basis that supplied the terrain. This
compensates for the native Mercator scale as well as translation, using
the actual admitted paired role, not GPS snapping or an invented strip
of water. All coast classification, elevation, photography, camera/weather
and local reflection positions stay in their existing coordinates. The
experimental horizon apron, frozen comparisons, conflicting providers,
default scenes and native legacy fallback are unchanged.

`node native/scripts/check-live-ocean-phase.mjs` checks the literal
shader receiver and original wave frequencies over 72 composed native
rebases. Across 28,514 portable controls the maximum difference from
provider chart arithmetic is about 7.58 mm (0.00279 rad for the pinned
gravity wave set). No corrected moving Metal pixels, atlas expansion or
new terrain acquisition is implied.

## Original reflected clouds on regular paired water

Select `--ocean-reflections original-browser` only with
`--renderer experimental-hdr --cloud-field original --ocean-surface experimental`
and a caller-supplied local classified `--world-surface`. Unlike the
older separate `--ocean-reflections experimental` terrain PSO, the
original-browser option keeps regular land, normals, aerial perspective,
and water materials. Existing water reflection samples the same three
bands of the current command's successfully prepared cloud field/light
resources and contributes only to independently positive wet receivers.
It does not add color or weather passes for positions outside the held pair.

If the cloud field is disabled or not admitted, the receiver uses its
unchanged existing sky, and it leaves all land, uncertain sites,
bathymetry and coastline classification unchanged. This is distinct
from synthetic apron, custom Harbor, packed-cascade or scheduled original
capture paths. It is opt-in and does not claim a measured improvement
on any particular actual view.

`node native/scripts/check-live-paired-reflection.mjs` checks the live
receiver and launch gates; `node native/scripts/water-reflection.mjs`
checks the original cached optical transport and old Harbor controls.
Real reflected pixels and performance still need hardware validation.

## Original direct cloud sunlight on regular paired water

Use `--ocean-cloud-sun original-browser` in original-cloud HDR, in the
regular local classified `--world-surface` with
`--ocean-surface experimental --cloud-surface-shadows experimental`.
The main paired renderer already receives cloud sunlight for terrain,
but it previously sent no cloud attenuation to the water optics. The
new opt-in samples that same command's original direct sunlight cache
at the uncurved DEM height, clamped to sea level. It multiplies the
existing water sunlight term only on positive wet receivers, with
the same visible-cloud activation and 0.24–1 transmission clamp as the
original terrain entry. Reflected clouds are a separate option. The
geometry, default material, unknown places, old alternative renderers
and frozen still policy remain unchanged. A disabled cache or nonpositive sun
does not change the previous water sunlight.

Run `node native/scripts/check-live-paired-water-sun.mjs` with the pinned
original source available as a Git object. It checks the source call
contract and compares the literal Metal arithmetic on CPU, not images or
the correctness of a physical sampler on Apple hardware.

`--ocean-terrain-sun original-browser` adds the separate finite
terrain-sun term on the same positive wet receivers. Its eight source
probes sample the actual current / previous aligned DEM at the mesh's
same transition fraction. It fails closed on a mismatched mesh and
never asks for data past the held footprint. When both original water
sun options are selected, the cloud transmittance multiplies that
terrain term. Even with land visibility off, the water-only scene now
asks for the original same-frame cloud cache while its source cloud
sunlight is enabled. These changes do not affect ordinary defaults,
frozen stills, or unclassified regions. This is the bounded local-grid
rule, not the original multi-tier provider's missing coverage.

The water-sun executable gate includes water-only cache visibility;
`check-live-paired-land.py` independently compares the reused live
eight-probe arithmetic against explicitly premixed DEMs.

## Original anisotropic land photography footprint

Set `--terrain-photo-filter original-browser` with the existing
`--terrain-land-light original-browser` on the regular classified
local HDR pair. In this exact scope the terrain shader gives its five
photographic taps the original common .84-scale anisotropic gradient
and 1.2–6 texel support. It blends corresponding current/previous
taps before contrast and uses the existing elevated, dry-land
illumination gate. A separate opaque RGB texture has mip levels
materialized once at each admitted upload. Level zero preserves the
original RGB bytes; following levels use Three r187's normalized
linear pixel-center sample from the previous single-level view, with
sRGB decode and encode at each step. Inner RGB photography and the
wet/dry classification still travel separately. The original unfiltered
RGBA, coast and ocean color, geometry, presets, default, and frozen
diagnostics remain unchanged. Moving provider tier coverage is not
part of this one-world-pair option.

`python3 native/scripts/check-live-photo-mips.py "$TFPAIR1"` compares
portable Swift mip bytes against the exact held pilot RGB plus odd
and even synthetic inputs. Texture filtering/appearance, production
timing and moving parities still require Apple and original GPU tests.

## Original anisotropic photography on fixed local tiers

For `--terrain-cascades-experimental` on complete fixed far/mid/detail local
pairs, add `--terrain-biome experimental` and
`--fixed-terrain-photo-filter original-browser` with original-cloud HDR.
All three admitted 129² or 257² color rasters receive their own opaque sRGB
mip chain with the original normalized pixel-center rule. The existing
three-tier biome now samples each with the same original five-tap radius,
.84-scale gradients and anisotropy as its packed atlas path, before the
existing distance weights and color resolution. The old RGBA, coast/masks,
DEM vertices, pair provenance and presence of geographic coverage remain the
same. Ordinary launches, frozen captures, packed photo atlases, rolling and
clipmap modes are not changed by this arm. No provider is contacted.

`node native/scripts/check-fixed-terrain-photo-mips.mjs` checks actual native
shader/binding structure and a portable complete/incomplete tier matrix.
`check-live-photo-mips.py` verifies the shared exact mip math with the
approved finite pilot and independent synthetic inputs. Neither measures
GPU anisotropy, texture appearance, stock resolution, or Apple performance.

## Original macro normals on sealed rolling tiers

Opt in with `--rolling-terrain-normals original-browser` only on an
already admitted complete, locally sealed cohesive moving cascade,
original-cloud HDR and terrain biome. The three original half-float
normal textures are built together on the source lattice and enter
the same accepted terrain tuple as elevations and color. An affine
display-chart relocation carries the incumbent normal texture bytes
with the same raw terrain; a genuine source update stages fresh slope
data before publication. A missing tier, failed allocation, mismatched
placement, superseded candidate or cancellation retains the previous
complete set. No new provider, source imagery, geometry, underwater
classification or shader default. The fixed path, legacy sampling,
progressive or packed/clipmap alternatives and Apple runtime remain
distinct. The portable `cohesive-cascade.mjs` fixture verifies moving
terrain, stale and failed publications, real source-lattice packing
and preserved exact feather weights across a chart relocation.

The separate `--rolling-terrain-photo-filter original-browser`
option takes the same sealed mount contract. All three complete local
linear-light-authored mip chains join their DEM, color, and (when enabled)
normal textures before any whole-source switch. A display-chart change
keeps the original mip bytes and repositions the existing mesh; sampling
derivatives and feather bounds use the current draw's positions. No
mismatched generation, partial chain, progressive or packed/clipmap
fallback is admitted. The alpha/classification from the ordinary
paired raster, terrain relief, and legacy sampling are unchanged.

## Original macro normals on fixed local tiers

The same complete fixed biome triplet separately accepts
`--fixed-terrain-normals original-browser`. Each admitted local DEM is
packed using the source coastal preprocessing and half-float X/Z channels.
The fragment reads those three channel pairs with the original endpoint
alignment and tier feather weights, then reconstructs Y per the source.
Only the material normal changes; the actual DEM/vertices/material height,
water classification, texture/coverage choice and stock Atlas coordinates
are unchanged. This arm is not available on rolling/clipmap, packed-atlas
or frozen paths, and is independent of the fixed photo filter.

`node native/scripts/check-fixed-terrain-normals.cjs` checks the original
packing, shared receiver wiring and the preservation of raw geometry on
synthetic local-size grids. The original stock grids are larger, these
comparisons are not real Apple shading or geography parity.

## Local water's original surface lightning tint

`--ocean-lightning original-browser` extends the regular classified local
HDR ocean only when `--storm-lightning experimental` is also enabled.
The original water material adds a distance-shaped, view-Fresnel blue
surface flash after reflection and foam. The optional native path uses the
current lightning cell and real pulse at admitted wet receivers. It does
not change coast, land, or the separately existing atmospheric discharge.
Reduce Flashes and inactive lightning disable the contribution. Unknown
water, frozen diagnostics, alternate renderers and the default stay
unchanged. `check-live-paired-water-flash.mjs` checks source values on CPU;
actual native and browser storm renders still need to be compared.

## Original lightning on admitted paired land

Add `--land-lightning original-browser` to the independently selected
`--terrain-land-light original-browser` and `--storm-lightning experimental`
for the regular local classified pair. The existing biome land path now
receives the same current electrical cell position/intensity as the storm,
including the source distance, slope, albedo and micro-shade terms. Current
wet/unknown/low shoreline transitions retain the existing publication gate;
no water, geography, cloud flash or frozen controls are changed. An absent
cell, non-electrical weather, or reduced flashes binds zero. The switch is
off by default. `node native/scripts/check-live-paired-land-flash.mjs`
executes original versus native receiver arithmetic and host safety states;
Apple display proof remains separate.

## Geographic saturation on live land

The opt-in live paired land light and the live experimental terrain biome
now use the original aircraft-latitude 24°–36° transition for tropical land
saturation and material response. A manual native `--ocean-tropical` choice
still controls only the ocean in these live paths. Frozen comparisons and
the archived director path retain their existing pinned inputs; masks, real
imagery, coverage and terrain height do not change. The original window and
receiver arithmetic is exercised by `check-live-terrain-tropics.mjs`; actual
GPU color at tropical stock holdouts is unverified.

## Original inland specular response

When an existing mapped biome path supplies an inland-water vote, the
shared land/water material now uses the original greater of wetness and
inland vote for Fresnel and glossy strength. This is distinct from the
earlier wetness (albedo/roughness) term. It does not alter bathymetry,
shore classification, water compositing, geographic coverage, or any
dry receiver, and does not turn on the experimental biome path.
`node native/scripts/check-land-inland-spec.mjs` compares the compiled
Metal equations with pinned original TSL, including partially wet
receivers and bright grazing glints. Actual paired shoreline rendering
and stock mapped input parity remain open.

## Original mapped night material pigment

The experimental covered director now derives its mapped masonry window
light from the original geographically desaturated color, using
luminance and peak-channel-normalized chroma. Previously absolute RGB channel spread went
straight into the window-light discriminator and could admit colorful
receivers the original excludes. This only changes the mapped night
material; emissive tile coverage, bridge and atmospheric rules,
daylight, other render paths and default settings stay unchanged.
`node native/scripts/check-night-pigment.mjs` compares compiled native
math to the pinned original across normalized dark colors and regional
inputs. Actual paired night buildings and scenery on Apple remain
unverified.

## Original flat geometry basis for tier micro-bump

Select `--tier-geometric-bump original-browser` together with exactly one
of `--fixed-terrain-normals original-browser` or
`--rolling-terrain-normals original-browser`. The same admitted tier
textures and sampled macro slope still drive direct and ambient material
light. The optional, separate procedural bump term starts from the
actual rasterized facet, as in the original Three.js terrain. The source
geometry has no normal attribute and its basic material selects the
[Three.js r187 flat view normal](https://github.com/mrdoob/three.js/blob/r187/src/nodes/accessors/Normal.js)
under the [r187 flat-shading rule](https://github.com/mrdoob/three.js/blob/r187/src/nodes/core/NodeBuilder.js).
The finite paired diagnostic already used its triangle basis and stays
unchanged. This option changes neither geometry nor water, coverage,
imagery, the original-normal texture lifecycle, or any default.

`node native/scripts/check-tier-geometric-bump.mjs` compares the compiled
native math to the original view-space derivative law, including the
[Three.js WebGPU derivative convention](https://github.com/mrdoob/three.js/blob/r187/src/renderers/webgpu/nodes/WGSLNodeBuilder.js).
The numerical experiment uses synthetic derivatives, not Apple pixels
or matched real terrain imagery.

### Opt-in bounded original Alpine surface map

`--alpine-surface-map DIRECTORY` adds mapped lakes, rivers and dry bridges to
the sealed source-land arm above. It requires `--alpine-land-material
original-browser` and the same three complete dense/photographic HDR bands;
it cannot be combined with another ocean, harbor or capture surface path.
The existing Alpine land-only, photo-only and legacy render paths do not read
this shelf. With a shelf configured, the Flight Menu exposes the original “Endless ocean”
switch independently of Land. With Land hidden, only an admitted mapped
neighborhood can draw water; unclassified/out-of-scope fragments write neither
color nor depth. The current paired geometry/photo tuple, cloud key and optional
night shoreline data still have to qualify. The switch remains editable outside the
loaded neighborhood, but does not generate substitute water. This does not alter
body motion, data admission, defaults or an elevation-only session.
`node native/scripts/flight-live-layers.mjs --alpine-linked` drives the native
policy and the pinned browser layer reducer and wet-weight convention, not an
actual AppKit or Metal render.

Use `--plan-alpine-surface` to get the exact nine 3×3 source keys for the
initial nominal route focus. The directory must contain `source-revision`
(equal to the sealed terrain revision), `alpine-surface.json` (version 1,
the pinned original commit as `upstream`, the same `revision` and sorted
`inputs` of `{"tile":"Z/X-Y.rgba","sha256":"…"}`), and 9–25 already-held
1024² RGBA8 surface-map tiles. Byte channels are wet coverage, roads, bridges,
and the original 16-offset shore-distance payload, not imagery alpha. Every
tile is independently checked and no service is contacted. Supply Canvas
outputs you are authorized to use and keep them out of the repository.

The original camera lead or lens target chooses each local 3×3 ring with its
0.55-tile recenter guard. A normal shelf with a changed focus and an incomplete
neighborhood still disables that mapped receiver. To keep the original's
known overlap instead, prepare the same nine keys with
`--prepare-alpine-ancillary SEALED_TERRAIN RAW_DIR NEW_DIR surface-overlap`.
The version-one shelf adds `retainKnownOverlap: true`; only matching held
source addresses carry over, and unavailable slices are zero before any
texture sample. Complete initial coverage and immutability are still required.
An entirely unobserved neighborhood retains the recenter hysteresis but draws
no mapped water, and no new imagery or stale slot is substituted.
`TAILFIN_CHECK_ALPINE_OVERLAP=1 node native/scripts/check-alpine-entry.mjs`
compares the exact layer addresses to the pinned original update over a held
synthetic shelf, independent of live providers or a rendered result.

To use more already-held original water/roads/bridges pixels without new data
requests, list the outer keys with `--plan-alpine-surface overlap-wide`, then
use `--prepare-alpine-ancillary SEALED_TERRAIN RAW_DIR NEW_DIR surface-overlap-wide`.
This explicit mode includes any valid supplied outer canonical keys (16
optional) around the mandatory starting nine. A full shelf has 25 tiles
(100 MiB raw), or about 33.62 km of nominal square coverage on this source
chart versus 20.17 km for the nine-tile shelf. That is classification extent,
not terrain imagery, visibility or an original render. Linked, malformed or
incorrect-size files inside the requested footprint cause refusal if present;
files outside the listed keys are never read. The existing `surface` and
`surface-overlap` modes still prepare just the initial nine.
`TAILFIN_CHECK_ALPINE_OVERLAP_WIDE=1 node native/scripts/check-alpine-entry.mjs`
checks the true pinned 25-address inventory, sparse and full preparation, a
dangling optional link, and exact loaded associations after rebase.

The relative map origin is reduced before Float32 conversion and
keeps the same keys across world-coordinate rebases. Trusted wet fragments
feed the source sea/inland partition, mid-photo mip references, bank distance,
sun, lightning and filtered bridge shadow. Outside the admitted map and paired
terrain, the dry land-only arm is retained. A separate `--alpine-water-clouds original-browser` opt-in
uses the completed HDR scene's already-baked near/far cloud field and light
textures in the original three-band reflection function, only on admitted wet
fragments in daylight. Without a map, also select `--alpine-unmapped-water
original-browser` to admit the reflection only over measured paired water
with Land visible. Missing or stale relief/photography, hidden Land on the
inferred path, clear sky, hidden Water, and the base-only opt-in leave that
reflection unbound. The existing solar/lunar defaults are unchanged.
The reflection option alone stays solar-only. Add `--cloud-volume-key original-browser` to that same Alpine
water option to retain the stock cloudy reflections at twilight and use the
stock moon color/direction below −4°. It requires the current HDR command's
near/far field and light textures with the matching source key, including for
the paired terrain's cloud transmission. The geometric sun for ocean glint,
shore shadows, and sky remains separate. No second scene render,
cached prior frame, or change to the photographed shoreline is involved.
Harbor reflections, night lighting and the provider fallback remain separate.

With the same sealed original Alpine material, optional
`--alpine-unmapped-water original-browser` reuses the stock photo/elevation
classifier on complete far and middle photographic support when map weight
is missing or weak, including when no surface-map shelf is installed. The
no-shelf shader needs no map texture, sets trust and bank to zero, and
does not attach a Wet-only draw, surveyed shore lights or bridge shadows.
Cloud reflections require the separate switch and a complete current pair.
The inferred arm never reads a clamped out-of-support sample or paints
the procedural apron. This is inferred from the admitted local inputs, not a
surveyed water label or global data coverage. Land must remain enabled;
water-only display and bridge shadows still require surveyed coverage.
The separate night shoreline mode requires its own explicit options and held alpha. The ordinary default
does not use this inference.
`node native/scripts/mapped-water-optics.cjs --alpine-source-only` compares
the pinned classifier's marine, lake, steep shadow, dry ground and glacier
responses on synthetic source inputs. Use `--alpine-linked` with a linked
portable CLI to also check option, coverage and unknown-input guards. Neither
command verifies actual GPU pixels.

`--check-alpine-surface SEALED_TERRAIN SHELF` verifies local admission and
coverage on CPU; it does not generate a picture, establish data rights, or
certify actual Metal pixels.

#### Prepare an existing local shelf

`TailfinMetal --prepare-alpine-ancillary SEALED_TERRAIN RAW_DIR NEW_DIR MODE`
packages already-held files for the initial windows above. Use `surface` for
the nine exact Canvas `Z/X-Y.rgba` keys from `--plan-alpine-surface`,
`night-alpha` for the nine `Z/X-Y.alpha` planes from `--plan-alpine-night`,
or `night-png` for those same night keys ending in `.png`. PNG mode reads
the alpha of non-interlaced 256² 8-bit RGBA PNGs directly, never RGB, luma,
resizing or a generated mask. The surface channels are copied byte-for-byte.

`RAW_DIR/source-revision` must match the admitted exact-local Alpine terrain
revision. Outputs include the existing version-one manifest, exact file hashes
and revision; the corresponding unmodified reader must admit the full staged
shelf before it is published. `NEW_DIR` must not exist and must be outside
both inputs: partial, corrupt, mismatched or linked files cannot replace a
prior shelf. This is an offline tool, not proof of producer identity or data
rights. Do not put raw files or shelves in Git. The command makes no service
requests and does not change render settings. Run the author's synthetic
integration fixture with
`TAILFIN_CHECK_ALPINE_ANCILLARY=1 node native/scripts/check-alpine-entry.mjs`.

### Opt-in local Alpine ground lights

`--alpine-night-lights DIRECTORY` adds the source street and window emitter
to the admitted Alpine pair. It requires `--alpine-surface-map` and the
separate source land material. It does not enable the existing live
`--nasa-night` route. Daytime, hidden terrain and unavailable map coverage
reuse the unlit control in this configuration.

`--alpine-unmapped-night original-browser` optionally admits the same
hash-pinned local alpha mosaic for the ground pass without a vector shelf,
or beyond the shelf's admitted cells. The source Alpine land material
and complete paired DEM/photography are still required. The fallback uses
only admitted alpha inside its measured rebase-aligned extent; no fabricated
street or bridge signals enter the zero-map branch. Steep slopes and daytime
keep the source emission rules. It does not enable water classification,
night shore reflection on its own, or the live imagery route.

`--plan-alpine-night` lists the finite original 3×3 window and each file's
destination cell. Supply `source-revision`, `alpine-night.json` (version 1,
the pinned `upstream`, exact `revision` and lexically sorted `inputs` with
`file` and `sha256`), and all nine authorized 256² VIIRS alpha planes
at the reported `Z/X-Y.alpha` paths. The app does not download anything or
read substitute imagery. One local 768² alpha mosaic is bound against the
same current terrain/map, with the same geographic placement on a chart rebase.

`--check-alpine-night SEALED_TERRAIN SURFACE_MAP NIGHT_SHELF` verifies the
source window, all light hashes, and the retained placement and dusk gate on
CPU. For map-independent admission, `--check-alpine-unmapped-night
SEALED_TERRAIN NIGHT_SHELF` checks the same mosaic and chart anchoring
without any surface-map data, plus the alpha-only option and support gates.
These are portable facts, not an Apple render or delivery/right assertion.
The ground emitter remains independent of `--alpine-night-water
original-browser`. This separate switch requires the same complete local
alpha mosaic and stock photo bands, and adds the four original view-directed
night shoreline samples only to already-classified wet fragments near dusk.
Without a mapped shelf, both `--alpine-unmapped-water original-browser`
and `--alpine-unmapped-night original-browser` must be enabled, with
Land visible and the same paired photo/DEM and alpha support. Inferred
night shoreline uses the photographic term and real alpha, no invented maps,
bank, streets or Wet-only draws. It uses the original middle-photo mip 0.5, mapped-surface
mip 1.6 and bounded alpha sample. A tap outside the locked alpha or
photo support contributes nothing; missing or daylight inputs do not generate
a reflected lamp. The ground emitter and old source/night-disabled paths
retain their behavior. Local night assemblies use the standard NASA/VIIRS
credit label. No live requests are enabled by these flags. Harbor/skyline
equipment, matched nighttime hardware comparison and actual GPU pixels are separate
acceptance questions.
