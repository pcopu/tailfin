#!/usr/bin/env python3
"""Prepare the two Lofoten flights from pinned, open inputs. No network by default."""
import argparse
from contextlib import ExitStack
import hashlib
import io
import json
import os
from pathlib import Path
from tempfile import TemporaryDirectory, NamedTemporaryFile
from urllib.request import HTTPRedirectHandler, build_opener

import numpy as np
from PIL import Image
import rasterio
from rasterio.transform import from_bounds
from rasterio.warp import reproject, Resampling, transform_bounds
from rasterio.windows import from_bounds as window_for_bounds

SCENE = "S2A_32WPA_20240721_0_L2A"
S2 = "https://sentinel-cogs.s3.us-west-2.amazonaws.com/sentinel-s2-l2a-cogs/32/W/PA/2024/7/" + SCENE
DEM = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium"
# Each extent is half-open. These are the exact --plan-world-surface footprints
# at both the original sharing.md launch and the Atlas Lofoten launch.
BOUNDS = {10: (547, 244, 550, 246), 11: (1095, 488, 1099, 492)}
DEM_HASH = {
    10: "7cc7d0ab2101326774be57a125b3a679aa76a29b356615f110444a747157351a",
    11: "f17f66aa0f8a7177cc307ce573e03ab32cd95e7d822365eb8d0ed3db6a7f92d3",
}
SATELLITE = {
    "TCI": (173076829, "8580342fce9ca6e84c1f505224281e44f105f42016913b34bec471686bba122d"),
    "SCL": (501782, "42d9ffc16cc738b5215b41dd64af9ce8ba16b631dc58acdfe43c77395a73e48c"),
}
CREDITS = """Lofoten local pilot. Not Esri World Imagery or EOX.
Contains modified Copernicus Sentinel data 2024. Sentinel-2A L2A TCI, 2024-07-21,
reprojected and downsampled to Web Mercator. Scene classification used to check coverage.
https://registry.opendata.aws/sentinel-2-l2a-cogs/
https://cds.climate.copernicus.eu/licences/ec-sentinel
Mapzen Terrain Tiles via AWS Open Data. Norway terrain data © Kartverket.
European terrain: Copernicus EU-DEM, funded by the European Union.
Global sources include NOAA ETOPO1 and USGS GMTED2010 / SRTM.
https://registry.opendata.aws/terrain-tiles/
https://github.com/tilezen/joerd/blob/master/docs/attribution.md
"""


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def get(path, url, cap, online):
    if not path.exists() and online:
        path.parent.mkdir(parents=True, exist_ok=True)
        with build_opener(NoRedirect).open(url, timeout=90) as response:
            if response.status != 200:
                raise ValueError(f"Unexpected status {response.status}: {url}")
            with NamedTemporaryFile(dir=path.parent) as dst:
                for data in iter(lambda: response.read(1 << 20), b""):
                    if dst.tell() + len(data) > cap:
                        raise ValueError(f"Input exceeds bound: {url}")
                    dst.write(data)
                dst.flush()
                os.link(dst.name, path)  # no clobber if a second process populated the cache
    if not path.is_file() or path.is_symlink() or not 0 < path.stat().st_size <= cap:
        raise ValueError(f"Missing or invalid input: {path}. To fetch missing data, add --download.")
    return path


def rgb_mosaic(tci, scl, z, include_water):
    x0, y0, x1, y1 = BOUNDS[z]
    n, scale = 2**z, 40075016.68557849 / 2**z
    bounds = ((x0 - n/2)*scale, (n/2 - y1)*scale, (x1 - n/2)*scale, (n/2 - y0)*scale)
    width, height = (x1 - x0)*256, (y1 - y0)*256
    transform = from_bounds(*bounds, width, height)
    # SCL is the coverage guard. Zero reflectance in an individual TCI channel
    # (e.g. over dark water) is a measurement, not by itself a gap.
    windows = []
    for dataset in (scl, tci):
        area = transform_bounds("EPSG:3857", dataset.crs, *bounds, densify_pts=64)
        window = window_for_bounds(*area, transform=dataset.transform)
        windows.append(rasterio.windows.Window(int(window.col_off)-4, int(window.row_off)-4,
                                              int(window.width)+10, int(window.height)+10))
    classes = scl.read(1, window=windows[0], boundless=True, fill_value=0)
    if classes.min() < 2 or classes.max() > 11:
        raise ValueError("Uncovered or defective Sentinel scene; refusing to invent imagery.")
    pixels = np.empty((height, width, 3), dtype=np.uint8)
    for band in range(3):
        # Supply a plain array, not the dataset's declared per-band nodata=0.
        reproject(tci.read(band+1, window=windows[1]), pixels[:, :, band],
                  src_crs=tci.crs, src_transform=tci.window_transform(windows[1]),
                  dst_crs="EPSG:3857", dst_transform=transform, resampling=Resampling.average,
                  warp_mem_limit=32, num_threads=1)
    water = None
    if include_water:
        # L2A scene classification 6 = water. Average the indicator, not
        # the category numbers. Other classes provide no positive signal.
        water = np.empty((height, width), dtype=np.uint8)
        reproject((classes == 6).astype(np.uint8)*255, water,
                  src_crs=scl.crs, src_transform=scl.window_transform(windows[0]),
                  dst_crs="EPSG:3857", dst_transform=transform, resampling=Resampling.average,
                  warp_mem_limit=32, num_threads=1)
    return pixels, water


def prepare(cache, root, online, include_water):
    sources, outputs = {}, {}
    def emit(path, data):
        dst = root / path
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(data)
        outputs[path] = hashlib.sha256(data).hexdigest()

    with ExitStack() as stack:
        stack.enter_context(rasterio.Env(GDAL_CACHEMAX=32 * 1024**2, PROJ_NETWORK="OFF"))
        scenes = {}
        for kind, (limit, expected) in SATELLITE.items():
            url = f"{S2}/{kind}.tif"
            file = get(cache / f"{kind}.tif", url, limit, online)
            if digest(file) != expected:
                raise ValueError(f"Wrong pinned input: {file}")
            sources[url] = expected
            scenes[kind] = stack.enter_context(rasterio.open(file))

        for z, (x0, y0, x1, y1) in BOUNDS.items():
            tiles, combined = {}, hashlib.sha256()
            for x in range(x0, x1):
                for y in range(y0, y1):
                    url = f"{DEM}/{z}/{x}/{y}.png"
                    png = get(cache / str(z) / f"{x}-{y}.png", url, 1 << 20, online).read_bytes()
                    combined.update(png)
                    sources[url] = hashlib.sha256(png).hexdigest()
                    tiles[x, y] = png
            if combined.hexdigest() != DEM_HASH[z]:
                raise ValueError(f"Mapzen z{z} bytes changed. Review before updating the pin.")

            mosaic, water = rgb_mosaic(scenes["TCI"], scenes["SCL"], z, include_water and z == 11)
            for (x, y), png in tiles.items():
                with Image.open(io.BytesIO(png), formats=["PNG"]) as image:
                    if image.size != (256, 256) or image.mode != "RGB":
                        raise ValueError("Unexpected Terrarium PNG.")
                    emit(f"elevation/{z}/{x}-{y}.rgb", image.tobytes())
                i, j = 256*(y-y0), 256*(x-x0)
                emit(f"imagery/{z}/{x}-{y}.rgb", mosaic[i:i+256, j:j+256].tobytes())
                if water is not None:
                    emit(f"water/{z}/{x}-{y}.r8", water[i:i+256, j:j+256].tobytes())

    revision = "lofoten-" + hashlib.sha256(json.dumps(outputs, sort_keys=True).encode()).hexdigest()
    config = dict(latitude=67.98178, longitude=12.90236, spacing=22000/256, surfaceGrid=257,
                  baseDEM=10, baseColor=10, detailDEM=11, detailColor=11, revision=revision)
    if include_water:
        config["waterCoverageZoom"] = 11
    emit("surface.json", (json.dumps(config, indent=2)+"\n").encode())
    emit("CREDITS.txt", CREDITS.encode())
    manifest = dict(scene=SCENE, captureUTC="2024-07-21T11:02:03.341Z", windowMetres=22000,
                    rasterio=rasterio.__version__, gdal=rasterio.__gdal_version__,
                    sourceSHA256=sources, fileSHA256=outputs)
    (root / "manifest.json").write_text(json.dumps(manifest, indent=2, sort_keys=True)+"\n")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("cache", type=Path, help="private input cache, outside the checkout")
    ap.add_argument("output", type=Path, help="new output folder, outside the checkout")
    ap.add_argument("--download", action="store_true", help="fetch only missing pinned public files")
    ap.add_argument("--water-coverage", action="store_true", help="add measured Sentinel classification water fractions")
    args = ap.parse_args()
    repo = Path(__file__).resolve().parents[2]
    if any(p.resolve().is_relative_to(repo) for p in (args.cache, args.output)):
        ap.error("Choose paths outside this checkout.")
    if args.output.exists() or args.output.is_symlink():
        ap.error("Output must not already exist.")
    with TemporaryDirectory(dir=args.output.parent) as tmp:
        root = Path(tmp) / "world"
        prepare(args.cache, root, args.download, args.water_coverage)
        root.rename(args.output)
    print(f"Prepared 22 paired tiles in {args.output}, not Esri. Retain CREDITS.txt.")


if __name__ == "__main__":
    main()
