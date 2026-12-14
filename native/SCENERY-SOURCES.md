# Tailfin scenery providers

Reference implementation: Felix Yang’s Tailfin at `522c6550e0181cd64bef41434d4a724f6037a105`. The code license and third-party map-data/service terms are separate. Original models and scenery tiles are not bundled.

| Layer used by the reference | Provider and terms | Native path |
|---|---|---|
| Terrain elevations | [Mapzen Terrain Tiles on the AWS Open Data Registry](https://registry.opendata.aws/terrain-tiles/), Terrarium PNG, with [underlying data-source credits](https://github.com/tilezen/joerd/blob/master/docs/attribution.md) | Opt-in live elevation from the same S3 bucket and alternate hostname; numeric terrain, not photos. Visible credit button opens attribution. |
| Daytime satellite/aerial imagery | [Esri World Imagery](https://developers.arcgis.com/documentation/mapping-and-location-services/mapping/basemaps/arcgis-styles/) | Explicit licensed-session option only. It is off by default and requires authorized application access and full provider attribution. A public HTTP response from a legacy tile address does not establish permission. |
| Daytime alternate imagery | [EOX Sentinel-2 cloudless 2021](https://eox.at/2022/05/sentinel-2-cloudless-2021/), [EOxCloudless terms](https://cloudless.eox.at/documentation/license) | Not enabled by default. Noncommercial attribution/share-alike conditions or a separate commercial license apply. |
| Buildings and mapped surface features | [OpenFreeMap](https://openfreemap.org/quick_start/) vector tiles, OpenMapTiles / [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), [current public service terms](https://openfreemap.org/tos/) | Not bundled and not a satellite source. Public service use must comply with its interactive and user-initiated download limits. |
| Night-light mask | [NASA GIBS / VIIRS Night Lights](https://nasa-gibs.github.io/gibs-api-docs/) | Opt-in near-dusk terrain lighting, using the original 2016 mask. Never used as a daytime texture. |

## Use the original live elevation

```sh
swift run --package-path native TailfinMetal --terrain-mapzen 46.58,7.98
```

This begins in the Swiss Alps using public elevation tiles at zoom 10. Moving within the flight asks for needed tiles serially; no tile bundles or downloads to permanent disk. Requests omit credentials, cookies, and redirects. If replacement coverage is incomplete, the prior complete window remains and the native flight pauses rather than inventing ground. Layer texture/color is the existing terrain shade, not Esri or EOX imagery. Offline switches, including `--terrain-stream` and `--world-surface`, are unchanged.

Portable verification of the same regional input and actual public endpoint:

```sh
swift run --package-path native TailfinMetal --check-mapzen-terrain 46.58,7.98
```

Credit: Mapzen Terrain Tiles via the AWS Open Data Registry; see underlying dataset credits above, including NOAA and USGS for worldwide inputs, Copernicus EU-DEM for Europe, and other regional sources. Refer to the credited project for region-specific terms before republishing derived material.

## Use the original nighttime light mask

Add `--night-lights nasa-viirs` to a georeferenced local terrain or Mapzen flight. The client fetches only the local original 3×3 NASA VIIRS Night Lights window near dusk and replaces the mask only when its valid tiles are complete; no disk downloads. This opt-in applies the original VIIRS/dusk/slope/land-lamp inputs, but has no road/bridge data or water-light reflection. It is not available with the experimental ocean/harbor renderer. Credits open the official NASA GIBS documentation.

```sh
swift run --package-path native TailfinMetal --check-nasa-night-tile 46.58,7.98
```

### Offline vector surface inspection

A raw, lawfully obtained, decompressed OpenMapTiles MVT file can be inspected without contacting the tile service:

```sh
swift run --package-path native TailfinMetal --preview-vector-surface tile.pbf 2560 surface.ppm
```

Pass the tile width in ground metres (2560 is an example); the output path must not exist. The bounded decoder recognizes the upstream water and transportation layers, drawing water in red, roads in green and bridge decks in blue. It preserves water holes, excludes intermittent water, tunneled water/roads and indoor roads, and uses original class widths and one-way deck narrowing. This is a CPU preview, not browser Canvas pixel parity or a live scenery layer: antialiasing, lamp dashes, shore distances, special landmark masks, buildings and world integration are not yet supplied. This command never downloads tiles or writes a provider cache. Credit applies to any actual data you display.

### Authorized daytime imagery (macOS, opt-in)

For a separately authorized ArcGIS application and territory, supply these settings only in the launch environment:

- `TAILFIN_ESRI_AUTHORIZED=1`: confirms your Esri agreement covers online 3D display in this application and any service usage or charges. An access token by itself does not establish those rights.
- `TAILFIN_ESRI_TOKEN`: your own appropriately scoped, authorized access token. Never commit it, put it in a command line, or share it.
- `TAILFIN_ESRI_ATTRIBUTION`: complete applicable Esri and imagery-provider credits for the territory. Do not use the mode if you cannot keep attribution accurate while flying the intended region.

```sh
swift run --package-path native TailfinMetal --terrain-esri-authorized 46.58,7.98
```

This uses the [documented authenticated World Imagery service](https://developers.arcgis.com/rest/basemap-styles/service-data/) and the original Mapzen elevation source as a paired surface. The provider token is sent only in the [Esri authorization header](https://developers.arcgis.com/documentation/security-and-authentication/reference/http-authorization-headers/); no cookies, redirects, token in URL, public legacy URL fallback, on-disk tile cache or in-app photo album in this mode. It requests active windows serially and admits only complete paired surface data. No EOX rail is enabled. No provider account or gated endpoint has been tested; Apple ImageIO and Metal runtime checks are pending. The shared adapter/wiring is verified on the Dot with a synthetic transport via `--check-authorized-daylight-fixture`.

### Use local vectors in the terrain renderer

For `--world-surface DIRECTORY`, set `"vectorSurfaceZoom": 13` in `surface.json` (or another zoom matching your local tiles). Place your decompressed, permitted PBF files at `vectors/{z}/{x}-{y}.pbf`. This applies the worker’s water, road-class and bridge-deck masks as optional ground color in the existing rolling Metal terrain surface. All tiles for a window must admit; otherwise the unmarked DEM/imagery remains. The offline fixture exercises real surface selection, georeferencing, texture bytes, and missing, malformed and symlink fallback. No HTTP requests occur. This is a sampled ground-color approximation, not elevated bridge geometry or Canvas shore/road light parity, and fine roads can disappear at a coarse ground grid.

### Local building geometry

The same complete offline shelf admits the OpenMapTiles `building` layer. Native buildings use mapped footprint coordinates, original 18–1000 m height and small-footprint rules, `hide_3d`, `render_min_height`, and one sampled ground datum per footprint. The renderer receives depth-tested roof and wall triangles from the same admitted terrain window, in the regular scene and experimental HDR scene. It omits them during terrain blending and experimental curved-ocean mode to avoid mismatched heights. Supported footprints are simple concave or convex MVT exteriors and fully enclosed courtyards inside one tile and the current terrain mesh. Separate nonoverlapping polygons are supported. Roof triangulation differs from Earcut; invalid intersections, touching holes and nested exteriors fail closed. Landmark exclusions, shoreline reflection, facade parity and tile-edge stitching are not implemented; lighting and fog are approximations. No supplied data is bundled. The Dot fixture checks final vertex count, ground-aligned heights, normals, and skipped hidden/short/invalid buildings. Apple shader and GPU validation remain open.

### Shore distance

The offline surface now uses the original worker’s two-pass shore-distance encoding on its admitted tile mask. Land carries 16, water encodes distance to the nearest in-tile bank, and all-water tiles saturate rather than assuming a bank beyond their edge. The result modulates the optional ground-color bank tint only. It does not drive waves, reflections or coastline geometry, and the native mask is still a lower-resolution CPU approximation of the original Canvas coverage.

The native city mesh also adds the original seeded rooftop equipment outlines on sufficiently wide eligible single roofs (minimum 46 m building height, no raised base or holes). It uses the original shape fit and unit dimensions, but not the original equipment material shading; the model emits no equipment when the footprint or data is ambiguous. The Dot fixture compares positions and normals against the pinned original geometry maker.

### Elevated Brooklyn Bridge landmark

With the optional local vector shelf, a complete terrain window around Brooklyn Bridge now stages its pinned procedural decks, masonry towers, stays, suspension cables and beacons. It uses the original coordinates, angle and sea-level datum, with no model download. Ground-vector markings beneath the elevated deck are suppressed without removing water underneath or roads beyond the deck. Geometry, normals, paint tags and datum matched the original executed geometry maker at all 50,544 expanded vertices. Native paint and beacon shading are still an approximation, and Apple draw validation remains open.

### Facade and window materials

Mapped building footprints now keep the original `colour` tag encoding, or the original stable feature seed for unknown and absent tags. The native city shader uses the source facade coordinate, window width/height cadence, glazing, antialiasing visibility, patina, dusk and lamp terms, plus the original separate rooftop equipment tints. It still approximates aerial lighting and does not sample photo-projected roofs, street reflections, cloud/city shadow textures, or lightning. Dot fixtures execute the original tag oracle for 21 values and verify the mapped color, per-vertex building height/datum/site, and both equipment material tags in the actual local terrain packet. There is no Apple GPU or image-parity result.

Tower Bridge and Sydney Harbour Bridge use the same complete-window gate with their original placements, sea-level datum, deck masks, structural geometry and beacon/paint tags. The Dot oracle executes each pinned source geometry maker independently and checks native positions, normals, tags and admitted placement against it. No bridge data or scenery tile is downloaded.

Golden Gate Bridge uses the same gate with sufficient room for both bent approaches. Its original section profile, roadway, truss, towers, tie-downs, suspension cables, viaducts, Fort Point arch and lights are retained. The ground mask follows the original bent deck stroke rather than a straight strip, so the terrain beneath the elevated roadway retains its water. In total all four local landmark meshes match the upstream Float32 positions and normals and exact paint and sea-level/beacon tags across 152,472 expanded vertices. These are offline geometry and terrain-admission checks; native Apple materials, near/far behavior and image parity are not established.

### Eiffel Tower

The complete local terrain path stages the original Eiffel structure with its mapped ground sample offset, tower framing, platforms and spire. It removes mapped duplicate footprints inside the original exclusion radius only when the native landmark is admitted. The Dot executed all 14,820 original expanded vertices with exact Float32 geometry, normals, ground-site metadata and paint tags. Unverified Apple GPU display and approximate building lighting remain.

### Giza pyramid group

The complete local terrain path now stages the nine original Giza pyramid meshes, including the stepped stone courses and Khafre's cap. Each retains its original position, terrain reference and duplicate-footprint exclusion radius. Nine independently invoked pinned source oracles match all 8,748 expanded vertices and material/ground tags. Apple GPU display remains unverified.

### Space Needle

The complete local terrain path stages the original Space Needle, including its curved legs, observation-disk profile, bracing and light tags. The Dot oracle exactly matches all 9,636 expanded Float32 vertices, normals, mapped ground reference and paint/datum metadata. Native GPU and material parity remain unverified.

### CN Tower and Tokyo Skytree

The complete local terrain path includes the original shaft and decks of CN Tower and the tripod lattice, observation structures and spire of Tokyo Skytree. Executed source comparisons matched positions and tags for all 40,332 expanded vertices. CN Tower normals matched exactly; Skytree has 144 near-zero normal-component rounding differences (maximum 1.62e-17). Apple GPU rendering is unverified.

### Taipei 101 and Two IFC

Locally admitted terrain now stages the original Taipei 101 tiers and Two IFC profile and fins. The executed upstream oracle matched all 15,012 expanded Float32 positions, normals and tags. Synthetic terrain verified exact representable +100 m ground placement and missing-coverage refusal for both landmarks and Tokyo Skytree. Apple GPU rendering remains unverified.

### Shanghai World Financial Center and Jin Mao Tower

The original tapered profile and crown opening of Shanghai World Financial Center and stepped Jin Mao Tower appear in the complete local terrain path. Independent pinned oracles matched all 14,784 expanded Float32 vertex positions and normals, material tags and datum fields. Swift and macOS-target syntax checks passed on the Dot; not Apple GPU verified.

### Petronas Towers

The original terraced profiles, spires, lights, twin towers and skybridge are staged in complete local terrain. The pinned source matched all 69,936 expanded vertex positions and normals, mapped datum metadata and material tags exactly. Authored landmarks are capped separately so large verified meshes no longer exhaust the surrounding mapped-building allowance. Apple GPU rendering remains unverified.

### Authored skyline recipes

Willis Tower, Empire State Building and Singapore Flyer replay bounded primitive recipes of the pinned MIT upstream landmarks through Swift geometry and the existing native scene. No JavaScript runtime, external asset or data service is used by the app. A reproducible Dot oracle executes the original geometry and checks 28,212 expanded Float32 vertices and metadata exactly. Apple GPU rendering remains unverified.

The same native recipe engine now stages Taj Mahal, Marina Bay Sands, Burj Khalifa and One World Trade Center. All 102,936 expanded positions and datum/paint fields match upstream exactly; three models also have exact normals, and Marina Bay Sands' near-zero normal differences peak at 2.34e-14. No Apple runtime assertion.

Shanghai Tower, Oriental Pearl Tower and Sydney Opera House are wired to local terrain. The Dot matched 34,758 additional positions and source tags exactly, with only tiny near-zero rounding in Oriental Pearl normals. All 32 native IDs and geographic placements match the pinned original. The repository recipe blobs were read back and checked against exact generated bytes before publishing. No Apple GPU test was performed.

### Buffered building seams

When OpenMapTiles has the complete buffered footprint on both sides of a seam, the native terrain window draws it once, using a half-open midpoint owner. The offline fixture verifies the complete geometry and outward normals across the boundary against the original geometry builder, and checks that the non-owning tile does not duplicate it. This is not a stitcher for clipped polygon fragments.

### Experimental mapped city shadows

Use `--city-shadows experimental` with local `--world-surface` and vector tiles. The source-height atlas projects admitted building/landmark triangles along the current sun and applies the pinned four taps, receiver heights and feathering to direct terrain and facade light. It is disabled during surface transitions and not supported with experimental curved ocean/cascades. The Dot executed 216 original projection/attenuation states exactly. The Metal pass and appearance are not hardware-verified; this initial version redraws the atlas, and does not implement reflection, city skirt, native cadence caching, curved-Earth city shadows or cloud/bridge water interactions.

The authorized imagery route preflights the actual 16 km window before network work. The Swiss fixture retains z11 imagery (4 of 24 tiles), Longyearbyen drops from 25 requested z11 tiles to 9 z10, and the 84°N fixture drops from 81 requested z11 to 9 z9. If the admitted paired window fails authentication/decoding, it does not retry finer or coarser requests to conceal the failure. Verified with injected data only, no credentials or endpoint requests.

### Experimental dynamic city waterfront reflections

Use `--city-reflections experimental` with local vector terrain, experimental ocean and experimental HDR (no custom harbor override). The admitted city mesh now supplies the original reflected-camera pass, with matched terrain-offset curvature and invalidation on replacement, rather than needing a separate authored harbor mesh. It reuses the 896 × 504 waterfront target, receiver compositing and 24 Hz planning policy. The Dot ran the pinned 256 receiver replays, 128 camera projections and 500 cadence checks. Native texture capture, water and facade appearance, and Apple GPU timing are unverified; lighting is simplified.

### Experimental rolling terrain cascade

Add `--terrain-cascade-motion experimental` to the local three-ring terrain mode. The original distance thresholds, forward biases and snap spacing choose replacement complete paired DEM and imagery windows from the supplied shelves. The old scene survives missing, stale, or incompatible candidates; Metal uploads far/mid/detail before the visible buffer tuple is replaced. Dot fixtures cross 30 km and verify exact original focus/snap math, three actual paired windows, stale candidate rejection and missing-data retention. Fixed supplied grid resolutions remain in use; this is not yet an origin rebase, continuous fine-tier fade, dynamic provider cascade, or verified Apple GPU result.

### Source-checked local terrain origin preparation

The >30 km Mercator origin preparation can re-express an admitted three-ring terrain window without resampling DEM or imagery. The offline dateline fixture matches the original executed reprojection and checks every color and height array, scale, coordinates and sample heights. This is portable staging only: the native live scene keeps its activation-independent anchor until the aircraft, camera, cloud and other presentation state can be rebased transactionally together.

With `--terrain-cascade-motion experimental`, the native draw path now stages a complete origin shift at the pinned >30 km threshold, after pending local window work drains. The fixed provider coordinate system and admitted actor snapshot are retained; terrain and mapped vertices are converted for view upload before publishing the new aircraft, geographic anchor, survey target, cloud and lightning offsets together at a frame boundary. History is invalidated, flight kinematics remain unchanged, and a failed allocation leaves the previous scene intact. The portable fixture verifies dateline projection, chained provider-basis transforms and unchanged terrain, textures and aircraft velocity; rolling admission also checks cancellation and retry. Native rendering, repeated flight at speed, and visual continuity remain unverified on Apple hardware.

With rolling cascades enabled, `--terrain-cascade-tiers experimental` opts into the original latitude-bounded zoom layout and flight-altitude/survey-lens detail windows, backed only by local decoded tile packs. It stages complete pairs at their actual selected levels, prioritizes unloaded mid coverage before near detail, and applies the original per-ring warm cadence gates conservatively while local detail availability is unknown. Admission keeps the previous complete scene if a candidate is incomplete or incompatible. This does not implement per-texel ancestor compositing, upstream tile-job concurrency, or provider access. The Dot runner matched 63 pinned source layouts and verified a high-latitude local-injected mid/macro/wide progression including coarse fallback and held old scene. Existing rolling/rebase checks and Apple-target syntax parse pass; Metal runtime is unverified.

The experimental local adaptive windows now compose resident imagery per texel from coarse to fine, fading only missing in-window neighbor edges using the original 36-pixel rule. Elevation independently selects its first cached preferred tile, samples adjacent available edges, and clamps missing neighbor taps against its own tile. It never invents missing imagery or elevation; an uncovered replacement cannot displace the admitted window. Guaranteed and peak contributing zooms are tracked separately; no provider defaults change. `node native/scripts/cached-terrain.cjs` executes pinned upstream DEM and Canvas drawing policies with an injected recording context: 81 exact elevation matches, imagery within one code on controlled fixture pixels, opposite fine DEM/imagery coverage in actual Swift actor, and prior snapshot retained on a missing replacement. This is not generic browser Canvas bit identity or Apple visual validation.

The experimental adaptive view now uses detail/mid/far physical DEM precedence, 4%/3%/0% edge margins, and the maximum across all admitted rings for terrain lookahead. The visual feather stays unchanged. `node native/scripts/terrain-flight-dem.cjs` compares 289 independently executed upstream bilinear and disk-scan inputs exactly, including outside and ring-boundary points. At the outermost finite native edge, the existing covered mesh remains a conservative fallback; there is no synthetic geographic terrain or network request. Linux Swift build and Apple source syntax pass; live flight remains unverified.

The Hangar's A350 paint draft now generates the original 2048×1024 wing atlas from Swift draw commands and previews each selected livery immediately with a native Core Graphics raster. It requires neither a baked local model nor a JavaScript runtime for preview. The finished aircraft remains unchanged; fuselage, tail and custom lettering still use prepared variants. The headless integration runner executed the pinned Canvas recipe for all four palettes and matched 11,192 commands exactly. Apple-target syntax parsed; native rendering is unverified.

The A350 Hangar draft also generates the original two-sided fin gradient, stripe and vector emblem texture live for hidden marking, TAILFIN and Felix Yang presets. Unsupported custom tail initials explicitly require a prepared variant instead of substituting a stock mark. Pinned Canvas oracle matched 774 fin commands across the three A350 palettes and supported markings. Both native previews are paint atlases, not applied 3D aircraft. Fuselage and arbitrary lettering still need an original native raster path; Apple UI/pixel validation remains pending.

The A350 draft generates a live 4096×1024 fuselage atlas for finishes with sponsor marks hidden, including both original vector badges or custom airline lettering. The tail also uses the original custom initials rule. Text uses explicit Arial Bold 100 em CoreText glyph bounds, pinned fit/centering math and no font substitution on unavailable Arial. The oracle matched 5,613 original body operations and 32 independent ink-fit cases; wing and fin oracles remain green. Sponsor icon and group rendering, texture-only installation, native glyph/Cocoa raster equivalence and Apple GPU testing remain outstanding. No local aircraft or network inputs are needed to see a supported draft.

The existing in-flight local Hangar can apply a complete generated A350 texture set (Skin, Wing, Fin) for the current flight when a verified local prepared same-scheme model is active. Changing scheme or enabling sponsors is excluded; those cases still need a prepared paint variant. CPU admission requires the exact map bindings, paint UVs, neutral vertex tint and provenance; the renderer stages all Metal textures before swapping only the existing draw textures, with no geometry, rig, lighting, flight, camera or preference mutation. Three expected local map slots passed and nine incompatible cases failed closed with synthetic GLB fixtures. Linux and Apple-target parse passed; actual Apple upload, native app interaction and 3D UV validation remain outstanding.

The A350 Hangar draft now renders the original opposite-side GitHub/X groups using exact ARIAL metrics and the source vector paths supplied separately by the user. Place lawfully supplied raw SVG path text in the local Hangar aircraft folder as github-mark.path and/or x-mark.path. No logo bytes are bundled and no network fallback occurs; the expected pinned path digests and bounded SVG geometry are checked before drawing. An absent or modified file suppresses the affected full fuselage preview rather than swapping in a fake mark. 96 executed original placement/metric cases matched; actual local path acceptance, arc endpoints and rejection controls passed. The current session-only 3D apply remains sponsor-off pending Apple validation.

The native Hangar Cirrus editor now draws the 4096×4096 original fuselage recipe over the user's lawfully supplied `sr22t/cirrus-base.png` inside the local Hangar. The PNG is bounded, must be a regular nonsymlink file, and is decoded only after dimensions are checked; no model/texture/brand artwork is added. Existing original sponsor inputs are read from the same aircraft folder only if selected. 838 original recorded Canvas operations matched exactly across palettes and mark conditions; oversized and symlink base fixtures are rejected. Native CoreGraphics output and 3D UV placement are still unverified; this is a live draft atlas, not an automatic Cirrus install.

The Cirrus draft displays independent transparent GitHub and X wing textures, generated at the original 1536×256 atlas size from the user's local approved badge outlines. Hidden decals remain transparent; the native typed recipe retains the original CanvasTexture vertical flip metadata. Fifteen pinned source wing cases matched exactly, along with the full fuselage paint fixture and guarded A350 3D regression. Native app textures and the physical wings were not GPU-tested; no additional in-flight application or bundled artwork.

The in-flight same-scheme A350 editor now accepts original GitHub/X sponsor markings when the user supplies the exact locally validated outlines. The draft starts from the current paint rather than silently disabling existing marks; missing or changed artwork blocks application unless the relevant marks are intentionally hidden. Existing sampler, geometry, rig, camera, lighting and preferences remain untouched; generated resources are staged and the old draw set is only replaced after all maps succeed. Actual synthetic GLB parsing plus exact, missing and altered local sponsor inputs passed. No artwork is bundled and the native GPU upload still awaits Apple verification.

The session-only Cirrus paint action requires an exact sealed same-scheme local airframe, the user-supplied regular cirrus-base.png, all three original paint roles, dedicated projected BLEND geometry for both wing decals, and the exact local logos for any visible sponsor. It stages the fuselage and both vertically flipped transparent decal maps through the same straight-alpha PNG input path before a single texture-only draw swap. It never overwrites the local model or preferences; any bad file, missing map, invalid role, stale draft or failed upload keeps the previous draw set. Actual synthetic GLB parsing verified all three roles, PNG/flip and mip choices, exact local sponsor admission and ten refusal cases. Linux Swift and Apple-target syntax passed; no GPU rendering or provider use.

This checkpoint ports the originally separate cloud-surface transmittance computation: wind-offset solar entry, near/far cache overlap, weighted R/G/A visibility, true far-volume edge attenuation, and disabled/below-horizon bypass. The pinned source was executed with deterministic sample adapters: 440 equivalent receiver outputs and exact near/far cache sampling counts. The renderer does not yet consume this helper in live terrain/city passes; changing pass order and native cache binding remains separate, and no Metal visual correctness is implied.

`--cloud-surface-shadows experimental` with `--renderer experimental-hdr` opts into original near/far cache illumination for HDR terrain and city direct sunlight. Cloudy daylight frames bake/cache before scene on the same command buffer; absent, disabled, below-horizon and legacy paths do not sample the cache. The port does not darken ambient light, city lamps or water reflections, and reflection selection remains independently gated. Optional shader-library failure returns to unshadowed pipelines and partial HDR encodes are not committed. Portable tests exercised 32 pass combinations, source receiver bindings and the 440 pinned scalar matches. Apple-target syntax parses; MSL compilation and on-screen shadows are not hardware verified.

`--renderer experimental-hdr --terrain-horizon-shadows experimental` with a local cascade set enables the original terrain's eight mid-grid receiver probes, 5 m bias and softened solar horizon. Direct light only is attenuated; out-of-ring and absent mid data bypass without sampling, and the default is unchanged. The existing cloud-shadow flag is `--renderer experimental-hdr --cloud-surface-shadows experimental`. Portable oracle: 240 matched original horizon results over synthetic ridges and margins, with zero mid accesses for zero-weight receivers; earlier 32 pass and 440 cloud receiver cases still pass. Swift builds on Linux and Apple-target syntax parses; native GPU and visual/performance validation are unrun.

Admitted local land imagery can now opt into `--renderer experimental-hdr --terrain-biome experimental`. The land shader uses the original wrapped noise, strata, forest, cliff and snow masks, procedural relief, water-sensitive material response and separate direct/ambient/specular terms. It leaves the default and coastal/harbor modes untouched; image gradients are not plugged into this checkpoint and inland/deck values were verified only as portable material inputs. 240 pinned source cases match across grayscale snow, forest, cliffs and wet/dry/shore material, using executed original noise and material nodes. Apple-target source parses; native material/derivative visuals, regional colors and performance are unverified.

The experimental biome lane now uses original shared-footprint five-tap image contrast and bipolar luma gradients, distinct far/mid/detail fades and weights, then drives the original micro-normal perturbations. Current native local textures have a single shared level 0; this change neither synthesizes provider detail nor claims the original anisotropic mip stack or outer skirt. 218 portable fixtures matched executed original sample positions, gradients, contrast and both clamps. Existing 240 material and 32 cloud scheduling checks pass. Apple-target syntax parsed; native visual and performance remain unverified.

`--renderer experimental-hdr --terrain-biome experimental --thermal-basin experimental` adds the original localized Yellowstone Midway Basin surface and vapor response on paired caller-supplied local terrain/orthophoto (`--world-surface` or local cascades). No scenery or imagery is bundled or fetched. Prismatic Spring is projected from the actual anchor (including after a rolling rebase); imagery guards, the original 280 m radius and 17 m per-fragment footprint boundary leave non-applicable terrain unchanged. Uses the native biome land base and current light/weather; not a claim for the original water mask, atmospheric compositing, or real Yellowstone appearance. `node native/scripts/thermal-basin.cjs` compares 480 synthetic input cases to the executed pinned original and validates the coordinate anchor on Dot; Apple shader compilation and visuals remain unverified.

For a fixed, admitted 220 km local cascade (`--terrain-cascades-experimental DIR`, no rolling mode), opt in with `--renderer experimental-hdr --terrain-biome experimental --terrain-base-atlas /absolute/path/far.rgba`. Supply your own 2048×2048 sRGB RGBA8 image (16,777,216 bytes; tightly packed, increasing local X across and increasing local Z down; georeferenced to the exact loaded far grid corner and full 220 km span). Wrong size and symlinks are rejected. The native source builds all 12 mip levels with a Metal blit before use, applies explicit anisotropic gradients for the original five far taps and samples actual mip 8 for the original regional color/fractal and radial-box edge blend, only on already admitted paired terrain. No expanded geometry, synthesized DEM, automatically sourced data, or changes to mid/detail textures or defaults. `node native/scripts/terrain-base-atlas.cjs` verifies 196 executed original feather cases and strict synthetic file admission; Metal mip generation, sampler behavior and rendering are not yet tested on Apple hardware.

To add the original extended terrain clipmap skirt, add `--terrain-clipmap experimental --terrain-skirt-dem /absolute/path/far.f32` to the fixed HDR far atlas configuration above. This separately supplied 1024×1024 little-endian Float32 height raster must cover the same exact far-grid extent as the 2048×2048 imagery, with both endpoints included, increasing X across and Z down. Only regular, fixed-size, finite bounded grids are admitted. An original 325 km clipmap outer ring, four interior DEM taps, radial-box feather, synthetic inland shelf / coastal bed, mid/detail overlap, and curved horizon are used by the opt-in HDR scene. **The shelf beyond DEM coverage is intentional upstream synthetic relief, not geographic elevation, and does not change collision or flight altimetry.** Without the flag or on legacy renderer fallback, the existing terrain extent and vertex behavior stay unchanged. `node native/scripts/terrain-outer-skirt.cjs` verifies 968 executable upstream shelf/overlap cases, and `node native/scripts/terrain-clipmap.mjs` compares exact topology and 720 positions. Apple runtime, real data and optical match still unverified.

For the fixed HDR far atlas mode above, add both `--terrain-mid-atlas /absolute/path/mid.rgba` and `--terrain-detail-atlas /absolute/path/detail.rgba` to use the original mid/detail 4096×4096 orthophoto canvases. Each is a caller-supplied tightly packed sRGB RGBA8 file (67,108,864 bytes), increasing local X across and Z down, aligned to the corresponding complete admitted terrain ring. Requires an original 64 km mid window and 9.2, 14 or 28 km detail window. Both inputs and both complete Metal 13-level mip uploads are required before use; invalid/incomplete or moving settings are refused rather than substituting the old rasters for part of the pair. Their shader uses the original clamp, explicit five-tap derivatives, trilinear mip selection and 16× anisotropic sampling. Existing local modes are unchanged when flags are absent. `node native/scripts/terrain-fine-atlases.cjs` uses synthetic bounded file fixtures and pins 30 upstream window cases. Native Apple mip bytes, hardware visuals and dynamic updates are not yet validated.

Use `--terrain-rolling-atlases DIR` with `--terrain-cascades-experimental CASCADES --terrain-cascade-motion experimental --renderer experimental-hdr --terrain-biome experimental`. This is a fixed-tier, offline workflow; don't combine it with individual fixed atlas paths, adaptive tiers, or the static skirt DEM. Provide immutable tiled-generation exports as full tightly packed sRGB RGBA8 windows (far 2048²; mid/detail 4096², X increasing across and Z down). The exact provider-coordinate filename is `TIER-X-Z-SPAN-DEMZOOM-COLORZOOM.rgba`: X, Z and SPAN are lowercase unpadded unsigned hex IEEE 754 Double bit patterns, with both forms of zero normalized to `0`; zooms are decimal. `TailfinMetal --plan-rolling-atlases CASCADES [LAT,LON]` prints the initial names and real placement. Exact existing ring widths are required. The prepared tuple is bound to the native candidate generations, not the rebased display positions. It stays private to the staging task until all three image mip uploads and terrain buffers succeed and the latest candidate is admitted; missing, stale and canceled moves retain the last complete terrain+imagery tuple. Dot `terrain-rolling-atlases.cjs` executes the upstream commit/stale behavior and real synthetic local packs. Apple GPU/pacing is unverified; same-window source refresh and adaptive high-resolution pushes are not part of this mode.
