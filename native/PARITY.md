# Tailfin parity ledger

Reference: Felix Yang’s MIT Tailfin `522c6550e0181cd64bef41434d4a724f6037a105`. This is a work ledger, not a completion claim. Portable parity is scoped to compared inputs/outputs. Swift AppKit syntax checks are not Apple SDK/Metal validation.

| Workflow | Implemented / portable evidence | Remaining source work | Rights/data or Apple proof |
|---|---|---|---|
| Flight and camera | Both fixed-wing profiles; camera, control rig, descent/route/sun/weather state; independent source replay including integrated trajectories. | Check full shortcuts, HUD and viewport preferences; compare cockpit instruments and all camera transitions. | Representative on-Mac keyboard and camera acceptance. |
| Atlas, tours, Flight Hub | Pinned 322-place catalog and locale matching, favorites/recents, local terrain preflight, Flight Hub controls and in-flight Atlas with local regional staging and atomic handoff; local disk cache and time-rate paths. | Network-backed provider changes, unified Hangar navigation, and broader interactive flight flows. | Local licensed terrain/detail for each tour; Apple chooser and window tests. |
| Terrain and ocean | Approved opt-in live Mapzen elevation and NASA VIIRS night mask; paired local elevation and imagery with asynchronous LOD/cache and offline primary/alternate source policy, terrain transitions and an opt-in paired far/mid/detail shader and original clipped eight-ring mesh; opt-in coastal water, inland partition, bounded curved ocean horizon local tropical reef calculus, HDR cloud reflection, and an optional local harbor pass. | Worldwide rolling cascade/geographic skirt, surveyed water/bridge/bank tiles, original imagery cascade/reef filtering, source harbor geometry generation, full biome and city/road shaders. | Approved imagery/DEM/vector tiles needed; verify native depth, clipping, coast/reef transitions and frame-time. |
| Atmosphere | Original cloud field, quality, temporal/sky calculations and optional HDR/lighting passes with pinned probes; scene layer plan shared with audio, opt-in exterior rain/vapor, presentation-only cockpit refraction, and original wing-tip spill inputs. | Exact native blending and shadow integration. | Apple MSL compile and same-pose pixel/performance acceptance. |
| Aircraft / paint | Local GLB, native rig bindings/texture draws, opt-in source propeller alpha and material emissive gains, original Cirrus canopy tint and absorption (optional material optics), original paint bake and profile selection, draft presets/custom marks, live same-airframe prepared-finish swaps, Cirrus projection, experimental G1000 PFD with local-data synthetic vision, HSI, annunciators, local COM/position readouts and display-only softkeys plus MFD engine, admitted local satellite/topo pixels, active-route overlays and simulated volume-backed radar; A350 FCU readout and five-pane atlas. | Per-edit live paint and full studio lighting, unsupported GLB extensions, fuller MFD provider detail/resampling and original Canvas appearance and full A350 interior; canopy environment BRDF and cloud layering. | Bring lawfully acquired models, texture/surface files; verify both aircraft on Apple GPU. |
| Audio | Optional samples; listener, engine, weather, stall and thunder layers; four offline studio loops and five separately opted-in live presets. Offline source comparisons include transitions, PCM and timeouts. | Indefinite studio sequencing, mix fidelity and Apple playback. | Use authorized inputs/stations only; no live service contacted in offline checks. |
| Sharing, photos, videos | Pinned landmark/framed Flyby, local album/export/collage, explicit PNG recovery, showcase frame plan and [archive-backed HDR and rigged export](SHOWCASE-RENDERING.md). | Full online share handoff and live scene acceptance; compare handling/revisit UI. | Apple GPU/AV runner and compliant paired scene data; no cloud share service assumed. |
| Accessibility | Native settings use pinned locale strings and original reduced-flash behavior. | Full untranslated chrome and original navigation focus/shortcuts audit. | On-Mac accessibility and input-method acceptance. |

Before claiming a full port, fill the implementable source gaps, pass representative end-to-end Apple workflows for both aircraft, and validate behavior with authorized outside assets separately from bundled synthetic fixtures. Do not count missing data, unavailable providers, a shader syntax pass, or a portable replay as a visual success.

Cirrus cockpit (experimental material optics, actual caller-supplied model only): the same SR22T root is drawn in both cockpit and exterior views, including opaque cabin surfaces previously filtered out. The original local map-spot and panel-bounce positions, cone, range, colors, weather-fed intensity curves and placements now drive a Metal diffuse contribution; the A350 and preview shell are unaffected. These are original light inputs, not the complete Three/WebGPU physical material model. Remaining gaps include the full canopy/paint environment BRDF, original cockpit roughness/normal/ARM rendering and Apple visibility/brightness checks. Portable checks execute 704 pinned intensity inputs and the existing 1,344 local GLB optics values.

Explicit native HDR SR22T flights also bind all seven byte-pinned original local WebP assets. The already-ported optics paths can then use actual fuselage maps, quilt/stitch material and propeller alpha without altering source geometry, lights, instruments or rig. No files are bundled or fetched, automatic fleet use remains out of scope, and Mac upload/render remain unverified.

Experimental material optics accepts bounded embedded UV0 GLB normal, roughness/metalness and occlusion inputs. The same input can be used in separate sRGB color and linear data roles; role-distinct sampler bindings and local paint replacement keep the original data slots. Normal mapping uses a guarded derivative frame; RGB ARM supplies red occlusion, green roughness and blue metalness. Original Cirrus fuselage scale, AO strength and rain roughness response are preserved for the corresponding supplied role; the local lighting response is not Three/WebGPU BRDF parity. Portable synthetic GLB tests cover shared/separate roles and eight invalid cases; no original model or accessory maps are bundled. Remaining: source procedural cockpit material atlas selections/clearcoat and sky PMREM/BRDF, plus native Apple acceptance.

Aircraft environment: original disc-free/cirrus-on sky and lower ground hemisphere, committed weather/solar/time invalidation and aircraft cloud-ray environment attenuation are now portable. Tailfin pins Three 0.187.0; its WebGPU generator promotes Tailfin’s requested 128 cube to 256, with six output levels, mirror base, two 256-sample GGX importance levels, and three 16² hemisphere integration levels. The executable oracle validates 216 filter/radiance probes, 541 original cadence decisions and 120 original cloud transmittance rays. This supplies the filter recipe and validated inputs but not a native Metal cube, environment material BRDF or Apple pixels.

The native source stages a linear HDR source cube and mip chain, then computes all six roughness levels from it without touching the flight frame. The Apple-only --validate-aircraft-environment-metal smoke uses generated fixtures, checks all 36 face/roughness probes and compares mirror zenith/ground against the portable source, with no assets or window. Linux build, macOS arm64/x86_64 Swift syntax and portable optics checks pass; this smoke has not been executed on Apple and no canopy/aircraft shader consumes the cube yet. Corner filtering, the r187 physical material lookup, and a generation-committed renderer integration remain distinct work.

Aircraft optics optionally consumes a completed matching weather/solar cube for valid locally supplied GLB material slots and the original Cirrus canopy. The attributed MIT Three r187 binary16 DFG table produces the actual roughness/view lookup, roughness^4 reflection bending, roughest-direction irradiance, separate dielectric/metal energy and r187 diffuse/specular occlusion. One environment bake job is allowed in flight; failure, wrong weather/rewind and pending cubes retain the prior shading path. The first drawable path deliberately admits only cloudless scenes, so non-source CPU in-cloud strength is not substituted. Plain diffuse/direct lamps, clearcoat, sheen and the exact cloudy sensor feed are distinct work. Portable shader-equation comparisons (384), 541 cadence decisions and actual bounded GLB fixtures pass; Apple compiler/GPU/pixel acceptance remains open.

The optional environment draw now accepts cloudy as well as clear regimes when original native weather/detail inputs exist. The source CPU sensor uses the signed base field, exact broad/medium humidity tap filtering, IMC/off and altitude bounds; local camera density is smoothed and separate directional cloud transmission is sampled from the aircraft (moon direction when indicated). These drive the original scene environment-strength law without borrowing visual opacity. Regime/rewind changes exclude stale cubes and the default path is not changed. Portable test executes 960 actual pinned CPU sensor cases over identical generated bytes (52 heterogeneous cloud hits and 145 IMC admissions), plus prior 384 IBL and 120 transmission references. No Metal compiler/device or provider data touched; full clearcoat, sheen, environment cube/pixel/performance and upstream animated style acceptance are open.

Opt-in Cirrus fuselage with valid authored map roles and a committed matching environment now uses .8 clearcoat and the source .17-to-.065 wet roughness. The separate geometric-normal layer uses r187 punctual GGX, the roughness-bent environment direction and DFG, indirect coat-only AO, and Schlick attenuation of outgoing non-emissive light. Existing local direct under-layer remains distinct; no claim of complete Three material or native pixel parity. Tested 320 layer records, prior 384 IBL records and bounded GLB fixtures; Linux build and macOS syntax passed.

Portable Cirrus quilt and stitch atlas selection uses the original flipped-V boundaries, sheen hues and .48 roughness, with r187 Charlie/Neubelt direct sheen, IBL fit, AO and energy retention. It is deliberately unbound: cabin material distinction and admission of the original legally supplied cockpit atlas must precede live use; no synthetic or nearest-role substitute. Fixtures verify 81 UV placements and all 27 admitted responses. Highest remaining source work in this area is original cockpit material-role and metric-local geometry selection, five distinct procedural surface paths plus proper atlas custody; next outside materials are full parity of camera workflows, paired provider-owned scenery and original capture checks, not another appearance toggle. Apple shader/pixel/performance and provider/model rights are independent final gates.

The opt-in SR22T imports original hull/interior/trim/carbon/metal roles, scaled metric-local coordinates and unsquared vertex red AO. Source-valid quilt/stitch sheen enters the actual draw only on supplied embedded UV0 cockpit_color/normal/ARM roles, explicit ARM reuse and matching committed cube. Its color/normal/roughness/conditional AO and Charlie/Neubelt terms are independent from non-atlas cabin paint; outside the admitted atlas there is no sheen substitution. Five roles, nested scales, missing-name/hull refusal, actual synthetic GLBs, 81 atlas checks and prior portable optics/build passed. Cockpit procedural fallback / full material and native Apple pixels remain open.

The optional Cirrus path sorts transparent aircraft draws first by the original node-scoped authored order (ordinary 0, propeller blur 11, canopy 12), then depth; a shared material never acquires a different node's priority and paint changes preserve the layer. GLB fixture passes alongside the previous optics and custody checks, with no platform rendering claim. Next meaningful source issue: original metric nappa, carpet, carbon, hull mask and brushed gunmetal node graphs, plus source-backed tangents and procedural bump; these now have role/metric custody without guessing their appearance.

Admitted Cirrus carbon now uses the original dominant local plane, 3 mm twill with derivative fade, metric instrument bezel recess and brow AO, height bump with world derivative clamp, and separate geometric-normal .37/.29 clearcoat. It uses a committed environment only and leaves generic lighting/any unsupported materials unchanged. Gunmetal base vertices now preserve authored VEC4 tangent or derive the original local brush orthogonal; tangent does not yet imply live anisotropic lighting. Executed 360 original carbon shader-node cases, synthetic GLB role/tangent and malformed input checks, prior optics/layer fixtures, Linux build and macOS syntax. No Apple render and no cabin texture bundles.

The independent portable Three r187 MaterialX 3-D Jenkins-gradient and Euclidean cell fields now drive the original nappa, suede and carpet graphite/grain channels, hull seam height and relief, interior-only altitude/normal carpet gate, and atlas bypass for genuine supported subregions. 240 executed pinned graph fixtures against independent noise equations cover signed metric coordinates, derivative footprint fade, hue/roughness/relief and correct role behavior; no supplied maps, Apple GPU or default renderer changes. Next: wire exact noise and source textures to native per-fragment leather, then distinct anisotropic brushed gunmetal and native comparison.

The opt-in committed aircraft environment path now feeds original metric nappa, suede and carpet fields into recognized Cirrus hull/trim/interior shaders, keeping the admitted quilt/stitch atlas path and default renderer intact. Shader sources retain original roughness, pigment, procedural height, relief, sheen and scalar AO inputs; the direct underlying native light remains the port's existing simplification. Portable original field oracle (240 cases), IBL/clearcoat cases and Swift build/macOS target syntax passed. Metal compiler/runtime and authentically supplied model imagery are unverified.

Admitted Cirrus gunmetal uses the original two metric brush frequencies, bevel color, roughness, shallow bump, metalness and environment intensity. The opt-in native draw carries supplied or original generated tangents through node/aircraft transforms, uses r187 anisotropic GGX for its key light and a separate bitangent-bent reflection direction for committed IBL; diffuse irradiance keeps the material normal. Actual local GLB rotation, nonuniform scale, reflection handedness and invalid tangent fixtures pass alongside the Swift build, macOS-target syntax and prior IBL/coat/cabin oracles. This is not an Apple Metal compile, full Three lighting parity, or runtime validation.

Experimental A350 optics now admit named Airframe and FlightDeck geometry from one supplied GLB and switch whole groups on cockpit transitions as upstream; missing group falls back to the previous behavior and no proxy cabin is created. FlightDeck-only Seat, Leather, Glare, Grip and Panel use original local grain, pigment, bump, roughness and sheen inputs on committed environment. Local GLB positive/negative role fixtures, Swift build, macOS-target parse and prior IBL oracles passed. Apple draw and genuine model compatibility remain unverified. Original cockpit lamps, Plate artwork, residual glass material behavior and full Three direct lighting are separate.

Admitted A350 FlightDeck now uses the original two aircraft-local point light positions, colors, radii and day/night intensity curves in the native diffuse layer, plus original grouped environment strengths for surfaces already eligible for native IBL. A portable test executes the pinned A350 assembly update against 81 sun angles and both cockpit/exterior states; source and native group visibility and intensity curves agree. Swift build, macOS syntax and local GLB regression pass. This is not the original per-light specular or a verified Apple rendering; Plate carrier artwork, special emissive/Glass/Skylight semantics, native GPU validation and authentic local model remain separate.

Experimental A350 source roots now distinguish Plate, Backlit, Lamps, Glass and Skylight by original material name. Embedded Plate maps win; an optional regular local 3072×808 PNG capped at 12 MiB may fill an unmapped UV0 Plate via --a350-plate FILE (explicit local --airframe and --aircraft heavy, --airframe-optics experimental, --airframe-rig enabled, no Hangar switching). No supplied image or substitute artwork. Backlit/Lamps/Glass take original linearized emissive color and Lamps/Glass follow original cockpit/daylight conditions. Glass/Skylight keep authored GLB alpha/mask semantics; no refraction is implied. Portable GLB role, UV, embedded precedence and blend fixtures plus executed original 81-angle material oracle, Swift build and macOS target syntax passed. PNG upload/sorting, authentic model and visual behavior remain Apple-only checks. The original generated carrier canvas is not ported.

The opt-in A350 now has a first-party Swift drawing plan for the original 3072×808 gradient, instrument frames, graduations, screws, panel labels and A350-1000/N350FX identification. Embedded Plate or explicit user-local PNG wins; only admitted unmapped Plate UV0 receives the automatic mipmapped sRGB fallback. No browser runtime or bundled art. The executed pinned original Canvas plan agrees on all 488 draw records and 155,136 sampled solid geometry pixels. Swift build, macOS target parse and GLB regressions passed, but CoreGraphics/CoreText glyph and shadow pixels, actual Metal texture upload and authentic A350 render remain unverified.

Only the admitted original exterior recognizes Beacon, Skin and Wing. Native opt-in keeps the original Beacon period 1.28 s and on duration 0.105 s, with steady low light when reduced flashes is active; Skin and Wing use the original wet roughness curves with authored metallic and auxiliary map ownership intact. Actual local GLB plus original assembly oracle on 81 pose/update records including cadence boundaries and dry-to-wet extremes passed, alongside Swift build/macOS parse and existing optics checks. Not validated on Apple or with an authentic aircraft model.

The native local catalog now offers the original Surprise me interaction: choose from the visible matches if at least two, otherwise reset to the complete catalog, and advance if the random selection is already selected. It selects without launching, updating history, or asking any provider for data; existing terrain preflight still applies separately. AppKit source also aligns collection/filter reset behavior. The portable selector matched 264 executions of the exact pinned original TS function, the prior 93 preference events passed, and Swift build/macOS target parse passed. Actual AppKit interaction on Apple remains unverified.

The existing native Atlas picker now previews original decimal and degrees/minutes/seconds coordinate inputs, hemisphere/reordered forms, full-width punctuation and ±85° polar clamping, then uses the original approach offset, bearing, camera target and Atlas conditions before the usual local-terrain admission. Typed previews do not contact geocoders or pollute saved catalog IDs; typed recents remain session-only. Executed upstream parser/projection tested 535 inputs and both paths on 522 admitted previews; actual synthetic Terrarium admission/refusal across Chase, Survey and Formation, 338 catalog rankings, Swift build and macOS-target syntax passed. No AppKit run or real imagery coverage claimed.

Launch and in-flight Atlas now route pasted Flyby text/link data away from name search and offer a separate confirmation before existing local terrain admission. Supported framed, landmark and coordinate codes keep their original pose, aircraft, lens and conditions; malformed links or an incompatible in-flight aircraft never degrade into a different flight. Links are never opened or sent and nothing is added to persistent Atlas history for these direct imports. Original shared-input classification, authentic pinned Lofoten payload, accepted and missing synthetic elevation/imagery, duplicate and partial payload refusal, and old-scene isolation passed alongside Swift build/macOS parse. Actual Apple UI and hardware, or switching to another authentic airframe while live, remain unverified or separately gated.

The in-flight Hangar can stage the other aircraft from supplied compatible GLBs. Original per-aircraft rig/anchor/geometry and A350 optical display custody are checked before GPU resources and paint preference complete; only then is one complete airframe published. Preserves position, vertical speed, pitch, track/bank, flap state, autopilot/program and altitude, resets lateral transients, retunes cruise while carrying RPM, and keeps valid camera mode/fixed subject with reset offsets. Cancelled/stale/missing candidates leave the current aircraft alive. Two synthetic local GLBs and six rejected mutations plus 42 executed original motion/optics-focus transitions, Swift build and macOS target syntax passed. Actual AppKit/Metal resource creation and authentic model parity remain unverified.

An in-flight Flyby can now change model only with the configured compatible local Hangar selection and the existing paired local terrain source. A sealed/compatible target airframe and independently staged destination+look target are both required. Current profile, paint/world generations and active work are rechecked before uploading both; no suspension or fallible step separates publication of the new aircraft and terrain/pose. The pinned Lofoten A350 code passed from a synthetic Cirrus with disjoint DEM+imagery and named actual GLB; missing imagery, wrong/incomplete aircraft and cancellation retained the old scene. Existing Live Atlas and fixed-wing switch oracles, Swift build and macOS target syntax passed. Apple runtime and real model validation remain outstanding.

The Flight Hub can explicitly share the current original framed payload via the OS picker, or copy the identical caption; unsupported service falls back to clipboard with a selectable manual alternative. No automatic send, browser open, photo attachment or clipboard write on opening/cancel. Default native builds use the same original local code plus newline/#Tailfin; explicit --flyby-share-base HTTP(S) enables the original URL/caption form after scrubbing credentials, prior query and fragment. Eleven executed pinned source payloads including local IPv6 and explicit deployment plus invalid input controls, 1,144 source locale strings, Swift build and macOS target syntax passed. AppKit OS share/pasteboard behavior remains unrun.

Atlas route and coordinate-code integration fixtures now use the same neutral synthetic offshore location and synthetic local terrain. No fixture performance or app behavior changes.


### Local city facade photos

The opt-in HDR local vector draw now shades glass with the pinned reflected ray,
3–380 m street projection, .72/.98 photo feather, 1.6 mip street tap, solar glint
(power 156), grazing fringe, and 0/.4 mip roof taps. It uses the existing
city/cloud shadow factor for direct light and glint. The committed paired mesh
and raster share one origin; an async per-texture mip build cannot leak an older
window. Normal city, harbor, legacy, and directed-capture paths are unchanged.
Portable Clang / browser expression comparisons matched 1,024 cases and 1,658
effective photo taps, including 44 bright pane cases. This is not source imagery
parity (one caller-supplied paired raster, not two browser atlases), the original
aerial perspective, or native runtime evidence.

### Original A350 FlightDeck finish

The pinned model's single cockpit mesh contains 23 independently drawn
primitives. Admission now follows the primitive (as the browser's loader does),
so the real Seat, Leather, Glare, Grip and Panel finally enter their existing
source procedural material path. When the original-clouds optics shader is
available their preview can use the procedural color and bump before the sky
environment becomes ready; it does not use a stale cube.

The four additional opaque FlightDeck materials with a scalar-only
`KHR_materials_clearcoat` (Lamps, Red, Porcelain and Titanium on the pinned
asset) use their local GLB factors, not a hard-coded safety preset. Two
aircraft-fixed point lights feed the dielectric GGX layer with their original
positions, colors, inverse-square attenuation, cutoff and day/night gains.
The clear layer respects source Fresnel energy and adds emissive content after
reflection. With an admitted sky cube, it also uses the existing r187 DFG
lookup and roughness-indexed reflection. The two display surfaces, exterior,
Cirrus, unsupported texture-mapped coat, and default non-optics paths are not
changed. This is the isolated clear layer, not full physical base-material or
Apple visual parity.

The portable comparison evaluates the actual MSL helpers against independent
r187 source equations across 768 light cases. To also verify real model
admission and ensure the Cirrus is unaffected, run
`node native/scripts/airbus-cabin-coat.mjs /local/decoded-A350.glb /local/decoded-SR22T.glb`
after building the native package. The tool only reads supplied models and
makes disposable local negative fixtures; no model is distributed.

### Experimental A350 exterior materials

The actual A350 exterior has 19 materials across 81 draws and 158,116
triangles. Its stock GLB has no normal, roughness, or occlusion maps, so
the former map-gated physical path only handled Skin and Wing; it rendered
the engine fan vanes, titanium, alloy, and most glazing and trim as diffuse
colors. The original also specifies scalar clearcoat on 26 of those draws
(90,688 triangles), independently of any data map.

Opt in with `--airbus-exterior-optics experimental` on a local flight using
the actual A350, `--airframe-rig enabled` and `--airframe-optics experimental`.
The A350 gets its independent scalar roughness/metalness and coat, original
Skin/Wing wetness, roughness derivatives, GGX, sky/ground hemisphere fill,
and source sun or moon direction with cloud attenuation. Its optional
indirect term reuses the admitted filtered sky cube, not a fake placeholder
sample. The flag does not affect Cirrus or the A350 FlightDeck; the stable
unflagged render and its original Skin/Wing response remain selected
normally. The standalone frozen proof does not select this flag yet.

`swift build --package-path native --target TailfinCore -j 1`, then
`node native/scripts/airbus-exterior.mjs [local-decoded-A350.glb]` runs
2,048 shipped shader-math samples and 144 lighting states against the
original equations. The optional asset argument separately verifies the 81
actual draws and original scalar values; no model, picture, or new asset
is provided here. The real Metal compiler/target still needs verification
in exterior day/rain/dusk and paired original screenshots. The pilot's
view, original aircraft shadow map and point-source lightning reflection,
and image-level rendering parity are not validated by the probe.

### Experimental A350 exterior self-shadow

On an admitted local A350, `--airbus-self-shadow experimental` is a second,
separate opt-in and requires `--airbus-exterior-optics experimental`. It submits
one 2048² directional depth pass before the color pass in the same command.
The captured frame uses the same airframe model, attitude, control poses,
and selected sun or moon direction as exterior lighting. The near/far fit,
42 m half extent, snapped target, biases, face culling and five rotated PCF
locations follow the original. The lighting mask affects direct light on the
base and clearcoat, not the hemisphere, indirect sky or glow. Nothing is
written to the model, paint, or terrain. Non-opaque casters are not admitted
to this stock-airframe-only pass; it doesn't cast ground/building or
FlightDeck shadows. Unflagged launch, album and sealed frozen proof stay
unchanged.

Build TailfinCore then run `node native/scripts/airbus-self-shadow.mjs
[local-decoded-A350.glb]`. The portable proof checks the reference matrix
(including a vertical look-at edge case), receiver biases, original frustum,
and literal MSL tap math against an independent implementation. The optional
local asset check confirms 81 eligible draws, 158,116 triangles, 2 two-sided
materials, and 33 changed exterior transforms at nonzero controls, with no
FlightDeck casting. The actual Metal depth compare sampler, raster winding,
same-command depth hazard behavior and pixel parity still need an Apple
run and a matched original screenshot before enabling the pipeline by default.
