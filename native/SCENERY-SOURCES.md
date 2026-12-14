# Tailfin scenery providers

Reference implementation: Felix Yang’s Tailfin at `522c6550e0181cd64bef41434d4a724f6037a105`. The code license and third-party map-data/service terms are separate. Original models and scenery tiles are not bundled.

| Layer used by the reference | Provider and terms | Native path |
|---|---|---|
| Terrain elevations | [Mapzen Terrain Tiles on the AWS Open Data Registry](https://registry.opendata.aws/terrain-tiles/), Terrarium PNG, with [underlying data-source credits](https://github.com/tilezen/joerd/blob/master/docs/attribution.md) | Opt-in live elevation from the same S3 bucket and alternate hostname; numeric terrain, not photos. Visible credit button opens attribution. |
| Daytime satellite/aerial imagery | [Esri World Imagery](https://developers.arcgis.com/documentation/mapping-and-location-services/mapping/basemaps/arcgis-styles/) | Not enabled. Esri's current developer path requires authorized application access and provider attribution. A public HTTP response from a legacy tile address does not establish permission. |
| Daytime alternate imagery | [EOX Sentinel-2 cloudless 2021](https://eox.at/2022/05/sentinel-2-cloudless-2021/), [EOxCloudless terms](https://cloudless.eox.at/documentation/license) | Not enabled by default. Noncommercial attribution/share-alike conditions or a separate commercial license apply. |
| Buildings and mapped surface features | [OpenFreeMap](https://openfreemap.org/quick_start/) vector tiles, OpenMapTiles / [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), [current public service terms](https://openfreemap.org/tos/) | Not bundled and not a satellite source. Public service use must comply with its interactive and user-initiated download limits. |
| Night-light mask | [NASA GIBS / VIIRS Night Lights](https://nasa-gibs.github.io/gibs-api-docs/) | Separate from the daytime texture; not substituted for satellite scenery. |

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
