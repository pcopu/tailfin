# Two Lofoten flights on a bounded, real surface

This is a **22 km local pilot**, not a worldwide cache or a replacement for the
licensed Esri option. It uses the same Mapzen Terrarium elevation service as
the original. Its satellite image is a **different source**, Sentinel-2A
L2A true color, not the reference Esri World Imagery or EOX mosaic. Do not
use it to claim identical source pixels. The application makes no network
requests for this surface.

## Prepare privately

From the repository root, use Python 3.10+, NumPy, Pillow and Rasterio
(prepared with Rasterio 1.5.2). The compiler and app do not need Python.
Use a parent directory outside the checkout. The output must be new.

```sh
work=$(mktemp -d)
python3 -m venv "$work/venv"
"$work/venv/bin/pip" install numpy pillow rasterio
"$work/venv/bin/python" native/scripts/prepare-lofoten-surface.py \
    "$work/cache" "$work/world" --download
```

Only `--download` permits missing inputs to be fetched. At most 24 serial
requests: two public Sentinel files (~174 MB total) and 22 Mapzen PNGs,
no redirects, tokens or paid services. Omit that flag to rebuild offline
from the same cache. Source pins are checked before raster decoding;
a missing or changed source fails rather than creating filler. Keep
`CREDITS.txt` and `manifest.json` alongside the result. The manifest records
SHA-256 values of all source and derived files, excluding itself. Do not
commit the cache or generated surface.

The source scene `S2A_32WPA_20240721_0_L2A` (21 July 2024, 11:02 UTC)
has a scene-wide 0.53% cloud estimate, **not** a cloud-free guarantee. The
10 m UTM 32N image is area-averaged onto Web Mercator. The 20 m scene
classification checks for no-data and defective samples. A zero in a true
color channel over dark water is not itself no-data. There is no recoloring
or assumed bathymetry. Elevation is unpacked to RGB without changing the
Terrarium bytes.

## Verify without starting a renderer

```sh
swift build --package-path native --product TailfinMetal
app=native/.build/debug/TailfinMetal
flight=$(grep '^tf:version=1;lat=67\.98178;' docs/sharing.md)
"$app" --plan-world-surface "$work/world" 67.98178,12.90236
"$app" --check-world-surface "$work/world" 67.98178,12.90236
"$app" --check-world-flyby "$work/world" "$flight"
```

The plan has six base pairs (z10) and sixteen detail pairs (z11). Expect
`detail`, both zooms 11 and a 257 × 257 mesh from the surface check. The
optional local `surfaceGrid` is 129 by default or 257 for denser sampling;
the latter at 85.9375 m spacing gives a 22 km square. Cascades keep their
own grid setting. This is not the source's original 10 m ground resolution.

`--check-world-flyby` admits the same complete **base pair** as live launch
and resolves the real subject height if the code lacks one. This is the
[shared golden-cumulus example](../docs/sharing.md): A350-1000, 6,000 m,
heading 180°, shot 7, 32° lens, sun 14°/238°. It is **not** the Atlas take.

For the separate clear-sky control use Node 24 and the original pinned
`522c6550e0181cd64bef41434d4a724f6037a105` object (or pass a checkout
containing that upstream object as the last argument to the catalog script).

```sh
node native/scripts/export-local-atlas.mjs en "$work/atlas.json"
"$app" --showcase-preflight examples/lofoten.json "$work/atlas.json" \
    "$work/world" 60 > "$work/clear-poses.json"
```

Expect 180 poses over three seconds, 13,200 m span and sun 24°/254°.
The control starts about 573 m north of the shared flight and specifies a
subject elevation, so don't compare the two as if they were matching frames.
Neither check is proof of Apple GPU execution, original packed-atlas detail,
ocean shading, aircraft materials or cloud-render completion.

On a Mac, the live surface flags are `--world-surface "$work/world"
--framed-flyby "$flight"`; combine with separately authorized local airframe
and renderer options. The live source can roll from base to detail at this
altitude. Leaving the supplied area requires more real data. The measured
Sentinel water is dark; the spectral classifier alone can miss open ocean.

## Credits

Contains modified Copernicus Sentinel data 2024.
[Sentinel-2 COGs on AWS](https://registry.opendata.aws/sentinel-2-l2a-cogs/),
[Copernicus terms](https://cds.climate.copernicus.eu/licences/ec-sentinel).
[Mapzen Terrain Tiles via AWS](https://registry.opendata.aws/terrain-tiles/),
Norway terrain data © Kartverket. See the full
[terrain-source credits](https://github.com/tilezen/joerd/blob/master/docs/attribution.md).
