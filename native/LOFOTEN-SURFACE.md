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

## Optional classified coastal water

For a second surface, reuse the same cache without downloading new data:

```sh
"$work/venv/bin/python" native/scripts/prepare-lofoten-surface.py \
    "$work/cache" "$work/coast" --water-coverage
"$app" --inspect-ocean-surface "$work/coast"
```

The 16 z11 `water/Z/X-Y.r8` files contain 256² unsigned bytes each. Each
byte is the area fraction (0–255) of [Sentinel-2 SCL class 6, water](https://documentation.dataspace.copernicus.eu/APIs/SentinelHub/Data/S2L2A.html).
This is positive satellite evidence, not a marine survey. Clouds and shadows
can leave holes; the mask doesn't suppress spectral water or invent depths.
The raw RGB and DEM are unchanged. The local mesh stores the complement
of bilinearly sampled coverage in its otherwise unused alpha channel.

Only the opt-in `--ocean-surface experimental` material reads that evidence.
It is faded above 9 m and cut off at 38 m to avoid painting ocean on
mountain lakes. A configured `waterCoverageZoom` requires the whole coverage
window; an incomplete layer cannot replace a ready surface. Missing the
option entirely retains the old spectral-only path. This mode is separate
from local vector overlays, packed capture, cascades and licensed streaming.
The inspection is a CPU diagnostic, not proof of Apple shader output.

## Credits

Contains modified Copernicus Sentinel data 2024.
[Sentinel-2 COGs on AWS](https://registry.opendata.aws/sentinel-2-l2a-cogs/),
[Copernicus terms](https://cds.climate.copernicus.eu/licences/ec-sentinel).
[Mapzen Terrain Tiles via AWS](https://registry.opendata.aws/terrain-tiles/),
Norway terrain data © Kartverket. See the full
[terrain-source credits](https://github.com/tilezen/joerd/blob/master/docs/attribution.md).

## Higher-resolution land imagery experiment

The original local test texture is 257² because it is sampled at elevation
vertices, only one sample per 85.94 m across the 22 km patch. That filtering is
visible even in a 2000 × 1300 High Metal screenshot. A separate private
2048² land-photo raster retains about 10.74 m per texel from the *same* licensed
Sentinel-2 scene, with area-center mapping and 12 linear-light mip levels.
It is not higher-resolution elevation, a different provider, wider coverage,
new terrain, synthetic detail, or Esri/EOX texture parity. Geometry, the older
RGBA alpha and spectral color used by the water shader, and the patch perimeter
are unchanged. The rgba8Unorm_srgb land sample uses mip gradients; the existing
positive-water mask is never sampled from the new image.

Use the existing full-drawable frozen comparison and add `--terrain-photo-raster
/path/to/private-raster` to its flags. The path should be canonical. Compare
against a shot from the same build, with the same other flags and this one
omitted. First run `--check-framed-capture` with the complete list of flags
including `--capture-framed-once enabled` and `--capture-drawable 2000x1300`.
The flag rejects a different pair, changed mip bytes/manifest, other raster
sizes and procedural ocean continuation. Ordinary live views, frozen motion
and prior stills keep their existing defaults. A dry run reports the admitted
asset under `terrainPhotoRaster`; only a completed real GPU still can record
the `terrainPhotoRaster` witness on a PNG receipt. A dry run writes no images.

Prepare it with the Python environment used above (verified with Rasterio
1.5.2 / GDAL 3.12.2, NumPy 2.5.5):

```sh
"$work/venv/bin/python" native/scripts/prepare-terrain-photo.py \
    --tci "$work/cache/TCI.tif" --scl "$work/cache/SCL.tif" \
    --world "$work/coast" --metal "$app" --output "$work/photo"
```

The script reads only preexisting local inputs and refuses unknown COG or
output bytes, mismatched terrain, and invalid Sentinel coverage. Use
`--check-only` for an existing private raster.

The directory contains only `terrain-photo.json` (version, width, height,
heightSHA256, rgbaSHA256, sourceSHA256, mipSHA256) and `terrain-photo.rgba8`.
The latter is 22,369,620 opaque row-major RGBA bytes, north to south; each
halving level is adjacent with no padding down to 1². The admitted combined
mip SHA-256 is
`17c0f4b8a3f64e3b456c6d3897d703ec87258ec1488af1d4caf3489df81c2ed4`.
Keep the prepared images and COG out of Git. No Apple GPU image from this
option has yet been verified.
