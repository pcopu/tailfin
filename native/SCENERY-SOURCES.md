# Tailfin scenery providers

Reference implementation: Felix Yang’s Tailfin at `522c6550e0181cd64bef41434d4a724f6037a105`. The code license and third-party map-data/service terms are separate. Original models and scenery tiles are not bundled.

| Layer used by the reference | Provider and terms | Native path |
|---|---|---|
| Terrain elevations | [Mapzen Terrain Tiles on the AWS Open Data Registry](https://registry.opendata.aws/terrain-tiles/), Terrarium PNG, with [underlying data-source credits](https://github.com/tilezen/joerd/blob/master/docs/attribution.md) | Opt-in live elevation from the same S3 bucket and alternate hostname; numeric terrain, not photos. Visible credit button opens attribution. |
| Daytime satellite/aerial imagery | [Esri World Imagery](https://developers.arcgis.com/documentation/mapping-and-location-services/mapping/basemaps/arcgis-styles/) | Not enabled. Esri's current developer path requires authorized application access and provider attribution. A public HTTP response from a legacy tile address does not establish permission. |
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
