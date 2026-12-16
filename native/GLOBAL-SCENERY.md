# Global scenery coverage matrix

Scope: pinned browser upstream `522c6550e0181cd64bef41434d4a724f6037a105` and the native terrain ingestion/planner. This does **not** claim native Apple render, whole-world availability, or Esri pixels in the Lofoten capture pilot.

| Scenario | Browser upstream | Native and remaining gap |
| --- | --- | --- |
| Mapzen elevation: AWS primary miss | Terrarium from AWS path-style S3, then the same bucket's virtual-host endpoint only if 200 ms of the original deadline remain (`tile-streamer.ts`). | Same provider order and remaining-budget rule. Admission decodes and bounds the PNG before returning; tests inject both hosts. Live elevation-only requests stay opt-in, bounded and serial, with no persistent HTTP cache; the original load scheduler, wider adaptive coverage and Web Cache Storage are not matched on this path. |
| Pan or short route across ±180° | Unwrapped columns for placement, wrapped X for requests, no Y wrap (`geo-math.ts`, `tile-scheduler.ts`). | Tested inverse geographic coordinates, a 36-tile default z10 window at 84.7°N, 180°, and four waypoints crossing the seam. Genuine neighbors blend in both elevation and the strict paired imagery sampler. This does not verify long-haul live rebasing or complete imagery/LOD coverage; the separate three-ring local path is not a live global data provider. |
| Mercator poles and high southern latitude | Procedural Arctic sea ice and Antarctic plateau beyond ±85.05°; edge fills on raster overrun; original satellite z13 cap south of 60°S. | Strict Mapzen and paired local paths reject unfillable polar windows rather than wrap Y or fabricate land. A start still needs its full window inside Mercator, not merely a valid center; both pole-side overruns refuse before fetching. Browser procedural polar scenery/color and its transition are missing. The authorized fixed native surface is not the original full adaptive southern imagery ladder. |
| Primary imagery missing | Original legacy Esri World Imagery; on fetch failure, EOX Sentinel-2 cloudless at z≤14; coarser real parents can fill absent fine imagery (`tile-streamer.ts`, `atlas-compositor.ts`). | Authorized Esri live mode uses the documented authenticated service, not the original legacy public endpoint, and has no EOX runtime rail or automatic fallback to a different data provider. Fine-to-base and optional supplied local alternatives are independently tested; a real coarser pair can replace a missing fine pair where configured. A wholly missing imagery layer is not labeled satellite scenery. See [Scenery sources](SCENERY-SOURCES.md#authorized-daytime-imagery-macos-opt-in) for attribution, authorization and capture/storage exclusions. |
| Offline and incomplete coverage | Retains cached real tiles, with source-specific procedural z≤10 fallback when enabled; procedural and real imagery are tracked separately. | The in-process reader retains a complete Mapzen mesh on loss, never admits a partial mesh and recovers when data returns. A cold offline launch needs a complete supplied local package; the Lofoten pilot only covers its named local extent. Original cold-start terrain synthesis and provider cache continuity are not matched. |

## Reproduce without network

From the repo root, build the debug native Swift package, then run:

```sh
node native/scripts/global-scenery.mjs
node native/scripts/terrain-source-cascade.mjs
```

The first command exercises the same `TerrainStreamInput.mapzen` constructor as the app. It compiles a temporary external runner against the built `TailfinCore` objects and injects synthetic Terrarium PNGs, using no provider client, tokens, paid calls, or terrain assets. Pass the Swift debug build directory as its optional argument to reuse an existing equivalent build. The second executes 240 comparisons against the pinned browser source and also checks the local alternate provider and its explicit opt-in. Both require Node 22.2+; the second needs the original pin present locally and built native replay executables.

At 84.7°N a valid 16 km default-zoom footprint straddles six rows and six columns, including both sides of the longitude seam. The earlier budget of 32 rejected this location before reaching the provider. The budget of 36 does not extend the raster, alter the resolution, add a new provider or permit a new imagery use.
