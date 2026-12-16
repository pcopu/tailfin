#!/usr/bin/env python3
"""Private post-capture evidence for the pinned 2000x1300 Tailfin pair."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import runpy

import numpy as np
from PIL import Image, PngImagePlugin

W, H = 2000, 1300
SHAPE = H, W
PIN = "522c6550e0181cd64bef41434d4a724f6037a105"
SUPPORT = "4e1389f7b6db101a5027881131084a6778d420c186d3e5d1efffc0ffd4f1f283"
HEIGHT = "3c1bc0d3b14ba4e92328cd8d6da620382dbc9a0a9b93d3b1dea2f611de5574f3"
COLOR = "411348b978c945674fd68d236e3bbe1f23c3c3250fdae6ca80acbb1817e028ff"
MODEL = "0314ca0e05ff09e4df49ded6c4c5fcbd8d6b47ac261045d0da5c70f1e4a6c815"
BLOB = "69b403a43b6b85f31ba9ef2c3324b042c485aa78"
HERO = [205428.9598012898, -78435.25166966675]
CLASSES = ["unknown", "aircraft", "clearSky", "clouds", "pairedLand", "pairedWater"]
# Predeclared original-pixel viewports. Crops are context, not pixel masks.
CROPS = {
    "airframe": (190, 620, 890, 990),
    "paired-coast": (1050, 400, 1800, 930),
    "clouds": (540, 0, 1710, 558),
    "right-boundary": (1630, 118, 2000, 458),
}
LINEAR = np.array([v / 12.92 if v <= .04045 else ((v + .055) / 1.055)**2.4
                   for v in np.arange(256) / 255], dtype=np.float64)
A = runpy.run_path(str(Path(__file__).with_name("accept-flight.py")))
require, digest = A["require"], A["digest"]


def read(root, name, maximum):
    require(isinstance(name, str) and len(name) <= 1024 and not Path(name).is_absolute(),
            "Use relative evidence filenames")
    p = root / name
    require(p.is_file() and p.resolve() == p and p.is_relative_to(root)
            and 0 < p.stat().st_size <= maximum, f"Do not use missing, linked or oversized evidence: {name}")
    return p


def pin(path, sha):
    require(digest(path) == sha, f"Byte hash mismatch: {path.name}")


def support(path):
    pin(path, SUPPORT)
    data = np.frombuffer(path.read_bytes(), dtype=np.uint8)
    require(data.size == W * H and np.max(data) == 1 and int(data.sum()) == 1_937_442,
            "Wrong direct geometric support")
    return data.reshape(SHAPE).astype(bool)


def rgb(path, srgb_evidence):
    require(path.stat().st_size < 24_000_000, "Oversized PNG")
    with Image.open(path) as im:
        require(im.format == "PNG" and im.size == (W, H) and im.mode in ("RGB", "RGBA")
                and im.n_frames == 1, "Expected original RGB/RGBA PNG at 2000x1300")
        # No interpreting arbitrary ICC primaries or gamma as sRGB. Report as
        # blocked instead of color-converting to make a pair look more similar.
        require(not ({"icc_profile", "gamma", "chromaticity"} & im.info.keys()),
                "PNG has ICC/gamma/chromaticity requiring explicit color review")
        tagged = im.info.get("srgb") in (0, 1, 2, 3)
        require(tagged or (isinstance(srgb_evidence, str) and bool(srgb_evidence.strip())),
                "Unverified display color encoding")
        rgba = np.array(im)
    require(rgba.shape[2] == 3 or bool(np.all(rgba[..., 3] == 255)), "PNG is not opaque")
    return rgba[..., :3], ("PNG sRGB chunk" if tagged else "operator-attested sRGB capture path")


def dimensions(root, e):
    p = read(root, e["png"], 24_000_000)
    receipt = read(root, e["receipt"], 65536)
    log = read(root, e["logs"], 4_000_000)
    pin(log, e["logsSHA256"])
    require(re.fullmatch(r"[0-9a-f]{40}", e["revision"]), "Need exact source revision")
    require(isinstance(e["hardware"], str) and 4 <= len(e["hardware"].strip()) <= 200
            and not re.search("swiftshader|llvmpipe|software|warp|unknown", e["hardware"], re.I),
            "Need verified hardware adapter")
    pixels, color = rgb(p, e["srgbEvidence"])
    return p, json.loads(receipt.read_bytes()), pixels, color, log


def native_gate(p, r, e, log):
    pin(p, r["sha256"])
    require((r["width"], r["height"]) == (W, H)
            and r["renderer"] == "experimental-hdr" and r["cloudField"] == "original"
            and r["airframe"] == "heavy" and r["airframeDraws"] == 81
            and r["airframeSHA256"] in A["A350"] and r.get("paint") is None
            and r.get("proceduralOceanSegments") in (0, None), "Native renderer/model is unmatched")
    for key in ("gpuCompleted", "loadedAirframe", "rig", "optics", "pairedSurface", "ocean", "classifiedWater"):
        require(r[key] is True, f"Missing native capture fact: {key}")
    for key in ("fallback", "cockpit", "blending"):
        require(r[key] is False, f"Unmatched native capture fact: {key}")
    require(all(r["surface"][k] == v for k, v in {
        "heightSHA256": HEIGHT, "rgbaSHA256": COLOR, "grid": 257, "demZoom": 11, "colorZoom": 11,
        "spacing": 85.9375, "originX": -11000, "originZ": -11000,
    }.items()), "Native paired surface does not match overlay")
    A["verify_locked_raster"](r, True)
    require(r["raster"]["metalDevice"].lower() in e["hardware"].lower(),
            "Metal hardware description did not match this drawable's device")
    A["same_cloud_phase"](r, True)
    A["verify_frame"](r["frame"], 5.614099382032785)
    require(abs(r["fov"] - 32) < 1e-6, "Native lens mismatch")
    A["composition"](r, W, H, 5.614099382032785)
    records = [json.loads(line) for line in log.read_text().splitlines() if line.startswith("{")]
    require(any(x.get("gate") == "apple-build" and x.get("status") == "pass"
                and x.get("revision") == e["revision"] for x in records)
            and any(x.get("gate") == "same-drawable-evidence" and x.get("status") == "pass"
                    and x.get("sha256") == r["sha256"] for x in records),
            "Need staged release and accept-flight launch evidence for this exact PNG")


def browser_gate(p, r, e, n):
    pin(p, r["pngSHA256"])
    for key, value in dict(kind="controlled-matched-local-inputs", pinnedOriginal=PIN, renderer="WebGPU",
                           aircraft="a350-1000", paint="authored-no-repaint", originalModelGitBlob=BLOB,
                           rawModelSHA256=MODEL, heightSHA256=HEIGHT, rgbaSHA256=COLOR, coverageMaskSHA256=SUPPORT,
                           directRasterSupportedPixels=1_937_442, rasterDimensions=[W, H], elapsedSeconds=0,
                           warmupZeroDeltaDraws=8).items():
        require(r[key] == value, f"Unmatched browser capture fact: {key}")
    for key, value in dict(gpuCompleted=True, finiteLocalGrid=True, stockProviderCoverage=False,
                           nativeCaptureComparableOnlyWithinMask=True).items():
        require(r[key] is value, f"Unmatched browser scope: {key}")
    require(e["revision"] == PIN and type(r["visibleExteriorMeshes"]) is int and r["visibleExteriorMeshes"] > 0
            and abs(r["effectiveCloudCoverage"] - .7092) < 1e-6
            and math.dist(r["aircraftPosition"], [0, 6000, 0]) < 1e-6
            and abs(r["fov"] - n["fov"]) < 1e-7, "Unmatched browser flight/camera/weather")
    for key, expected, eps in (("eye", n["eye"], .002), ("forward", n["forward"], 1e-5),
                               ("up", n["up"], 1e-5), ("restoredWindOffset", n["cloudPhase"]["wind"], 1e-5),
                               ("restoredHeroCenter", HERO, 1e-5)):
        require(len(r[key]) == len(expected) and math.dist(r[key], expected) < eps, f"Unmatched {key}")
    elev, azim = map(math.radians, (14, 238))
    sun = [math.cos(elev) * math.sin(azim), math.sin(elev), -math.cos(elev) * math.cos(azim)]
    require(math.dist(r["sunDirection"], sun) < 1e-6, "Sun vector did not match original azimuth/elevation")
    require(r["near"] > 0 and r["far"] > r["near"], "Invalid browser clip depth")


def labels(root, e, source_sha):
    p = read(root, e["mask"], 12_000_000)
    pin(p, e["maskSHA256"])
    require(e["pngSHA256"] == source_sha, "Labels applied to the wrong original")
    with Image.open(p) as im:
        require(im.format == "PNG" and im.size == (W, H) and im.mode == "L"
                and im.n_frames == 1, "Labels must be single-channel PNG class IDs, not blended RGB")
        data = np.array(im)
    require(np.max(data) < len(CLASSES), "Incorrect component label")
    return data


def raw_stats(delta):
    abs_delta = np.abs(delta)
    rgb_len = np.linalg.norm(delta, axis=1)
    return dict(pairedPixelCount=len(delta),
                meanSignedRGB=delta.mean(axis=0).tolist(),
                linearRGB_MAE=float(abs_delta.mean()),
                linearRGB_RMSE=float(np.sqrt(np.mean(delta * delta))),
                linearRGB_vectorErrorP50P95=np.percentile(rgb_len, [50, 95]).tolist())


def compare_components(n, b, nl, bl, covered):
    metrics = {}
    for code, name in enumerate(CLASSES[1:], 1):
        valid = covered if code >= 4 else True
        nm, bm = nl == code, bl == code
        common = nm & bm & valid
        union = (nm | bm) & valid
        both_known = (nl != 0) & (bl != 0) & valid
        N = int(common.sum())
        U = int(union.sum())
        metrics[name] = dict(nativeLabelPixels=int(nm.sum()), browserLabelPixels=int(bm.sum()),
                             unionWithinSupport=U, sharedVisiblePixels=N,
                             labelledOutsideSupport=int(((nm | bm) & ~covered).sum()) if code >= 4 else None,
                             disagreementWithBothLabelsKnown=int((union & ~common & both_known).sum()),
                             oneMaskUnknown=int((union & ~both_known).sum()),
                             labelledIoU=(N / U if U else None),
                             # Omit stats on an absent or minute common sample.
                             error=raw_stats(LINEAR[n[common]] - LINEAR[b[common]]) if N >= 128 else None)
    return metrics


def seam(pixels, covered):
    # Every usable column at the first directly supported row. Report includes
    # obscured stretches; no isolation of known land/sea/cloud classes here.
    first = covered.argmax(axis=0)
    cols = np.arange(W)
    possible = np.any(covered, axis=0) & (first >= 4) & (first < H - 4)
    x, y = cols[possible], first[possible]
    usable = np.all([~covered[y - k, x] for k in range(1, 5)], axis=0)
    usable &= np.all([covered[y + k, x] for k in range(4)], axis=0)
    x, y = x[usable], y[usable]
    require(len(x) > 100, "No usable shared geometry edge")
    p = pixels.astype(np.float32)
    center = np.linalg.norm(p[y, x] - p[y - 1, x], axis=1)
    outside = np.linalg.norm(p[y - 2, x] - p[y - 3, x], axis=1)
    inside = np.linalg.norm(p[y + 2, x] - p[y + 1, x], axis=1)
    return dict(samples=len(x), axes="vertical adjacent RGB sample at first-direct-grid row per column",
                scope="diagnostic only; this is the geometric boundary even when obscured by clouds or aircraft",
                rowsRange=[int(y.min()), int(y.max())],
                crossingRGB8_P50P90P95=np.percentile(center, [50, 90, 95]).tolist(),
                insideRGB8_P50P90P95=np.percentile(inside, [50, 90, 95]).tolist(),
                outsideRGB8_P50P90P95=np.percentile(outside, [50, 90, 95]).tolist())


def crops(out, frames):
    encoding = PngImagePlugin.PngInfo()
    encoding.add(b"sRGB", b"\x00")
    for item, pixels in frames:
        im = Image.fromarray(pixels)
        for name, rect in CROPS.items():
            im.crop(rect).save(out / f"{name}-{item}.png", pnginfo=encoding)
    return CROPS


def finish(report, out, frames):
    if out:
        require(out.resolve() == out and not out.exists(), "Choose a new private output directory")
        out.mkdir(mode=0o700)
        report["unalteredPixelCrops"] = crops(out, frames)
        (out / "comparison.json").write_text(json.dumps(report, indent=2, allow_nan=False) + "\n")
    print(json.dumps(report, indent=2, allow_nan=False))


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    lanes = cli.add_subparsers(dest="lane", required=True)
    m = lanes.add_parser("measure", help="Report class-only distances and label disagreement")
    i = lanes.add_parser("inspect", help="Admit an actual pair and save matched crops without scoring")
    for lane in (m,i):
        lane.add_argument("manifest", type=Path)
    d = lanes.add_parser("diagnose")
    d.add_argument("native_png", type=Path)
    d.add_argument("support", type=Path)
    for lane in (m, i, d):
        lane.add_argument("--private-output", type=Path)
    a = cli.parse_args()
    os.umask(0o077)
    out = a.private_output.absolute() if a.private_output else None
    if a.lane == "diagnose":
        pixels, color = rgb(a.native_png, "")
        covered = support(a.support)
        return finish(dict(status="native image diagnostic only; no matched browser or native parity conclusion",
                           sha256=digest(a.native_png), encoding=color, geometricPixels=int(covered.sum()),
                           geometricBoundary=seam(pixels, covered)), out, [("native", pixels)])
    path = a.manifest.resolve(strict=True)
    require(path.stat().st_size <= 65536, "Unexpectedly large manifest")
    root = path.parent
    spec = json.loads(path.read_bytes())
    require(spec["version"] == 1, "Wrong manifest version")
    n, b = spec["native"], spec["browser"]
    npng, nr, ni, nc, nlog = dimensions(root, n)
    bpng, br, bi, bc, _ = dimensions(root, b)
    native_gate(npng, nr, n, nlog)
    browser_gate(bpng, br, b, nr)
    require(nr["sha256"] != br["pngSHA256"], "Same file is not independent renderer evidence")
    covered = support(read(root, spec["support"], W * H))
    report = dict(status="matched inputs and camera admitted; visual review required, no automatic parity pass",
                  scope="one frozen paired-local scene; unsupported air/sea pixels are not scored as terrain",
                  native=dict(revision=n["revision"], sha256=nr["sha256"], hardwareAttested=n["hardware"], color=nc),
                  browser=dict(revision=b["revision"], sha256=br["pngSHA256"], hardwareAttested=b["hardware"], color=bc),
                  geometricSupportedPixels=int(covered.sum()), geometricUnsupportedPixels=int((~covered).sum()),
                  performance="not measured; do not use frozen-frame diagnostics for FPS")
    if a.lane == "measure":
        label = spec["labels"]
        require(label["method"] in ("renderer-components", "separate-blinded-annotation"),
                "Require independent visible-component labels")
        notes = read(root, label["evidence"], 262144)
        pin(notes, label["evidenceSHA256"])
        nl = labels(root, label["native"], nr["sha256"])
        bl = labels(root, label["browser"], br["pngSHA256"])
        report.update(nativeUnknownPixels=int((nl == 0).sum()), browserUnknownPixels=int((bl == 0).sum()),
                      componentLabelMethod=label["method"], errorSpace="display-linear sRGB, native minus browser",
                      componentMetrics=compare_components(ni, bi, nl, bl, covered))
    else:
        report["componentMetrics"] = "not run without independent visible-component labels"
    finish(report, out, [("native", ni), ("browser", bi)])


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError) as exc:
        raise SystemExit(f"Comparison not admitted: {exc}") from None
