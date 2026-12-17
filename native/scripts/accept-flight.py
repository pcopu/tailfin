#!/usr/bin/env python3
"""Run one evidence lane at a time. JSON lines on stdout; logs on stderr."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile
import uuid

ROOT = Path(__file__).resolve().parents[2]
PIN = "522c6550e0181cd64bef41434d4a724f6037a105"
START = "67.98178,12.90236"
# No model is distributed here. Two private decodes of the pinned A350.
A350 = {
    "6239395d877011d11c5b4d6af366d0cce9bf1574ae3e8ac1a113d1c73c7fbbd9",
    "7b2da0de788399dbd32fffc9e3521b4b798ae60a4bef56b2607888097f96b9c4",
}
DEBUG = ROOT / "native/.build/debug/TailfinMetal"


# Source-only proof corpus: one public upstream Flyby, the public local Atlas
# destination list, stock clear-control script, and deliberately synthetic smoke.
# This does not contain or assert rights to the private airframe or real tiles.
PROOF_CORPUS = {
    "flight-code.txt": "854a02cdbbdbfb2da46048e0e4de8223aee3061b45fc8bcb6c81a7fc95521993",
    "atlas.json": "f0e712856daddd2c64d473f5cdb360c70c326648bf9942902931320dc7dd3dc1",
    "lofoten.json": "5377ef7d962592d2a7f9d085cd959d541b643dc3e90ef50036539700483cd5f4",
    "smoke/world/surface.json": "321777ab918455fdfe2b934ed9c8121543d384abe5ba8b794bfaa01e74a0c5ae",
    "smoke/world/elevation/0/0-0.rgb": "a0b9c1f0b261099bc0f8928bcc23ef9035429af4e2ed476ce56eb116530bdb61",
    "smoke/world/imagery/0/0-0.rgb": "52ddf9f21075830e57c839c3c002bc45e49a81ec8aab1ac96b2ee6749ff764c4",
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def report(gate, status="pass", **info):
    print(json.dumps(dict(gate=gate, status=status, **info), allow_nan=False), flush=True)


def command(*args, capture=False, timeout=None):
    try:
        proc = subprocess.run(args, cwd=ROOT, text=True, timeout=timeout,
                              stdout=subprocess.PIPE if capture else sys.stderr)
    except subprocess.TimeoutExpired:
        raise ValueError(f"{Path(args[0]).name} timed out after {timeout} seconds") from None
    require(proc.returncode == 0, f"{Path(args[0]).name} {args[1]} exited {proc.returncode}")
    return proc.stdout.strip() if capture else None


def query(*args):
    return json.loads(command(*args, capture=True))


def git(*args):
    return command("git", *args, capture=True)


def digest(path):
    with path.open("rb") as stream:
        sha = hashlib.sha256()
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            sha.update(chunk)
        return sha.hexdigest()


def proof_corpus(directory):
    directory = directory.absolute()
    require(directory.is_dir() and directory == directory.resolve(), "Invalid source-only proof directory")
    for name, expected in PROOF_CORPUS.items():
        path = directory / name
        require(path.is_file() and path.resolve() == path
                and 0 < path.stat().st_size <= 1_048_576 and digest(path) == expected,
                f"Invalid source-only proof file: {name}")
    report("proof-corpus", upstream=PIN, pinnedFiles=len(PROOF_CORPUS), rendered=False)
    return directory


def synthetic(bin_path, proof=None):
    def check(fixture):
        command(bin_path, "--check-offline-library", fixture)
        grid = query(bin_path, "--check-world-surface", fixture / "world", "0,0")
        require(grid == dict(status="base", elevationZoom=0, imageryZoom=0, count=129,
                             elevation=1024, rgba=[80, 150, 30, 255]), "Unexpected synthetic grid")
    if proof is not None:
        check(proof / "smoke")
    else:
        with tempfile.TemporaryDirectory(prefix="tailfin-smoke-") as directory:
            fixture = Path(directory) / "local"
            command("node", "native/scripts/make-apple-smoke-fixture.mjs", fixture)
            check(fixture)
    report("synthetic-local-library")


def portable():
    # These scripts are journey and differential probes. Never infer a Metal runtime
    # result from the Linux CLI, Clang C++ shims or Swift's syntax-only Apple parse.
    require(__debug__ and not os.getenv("PYTHONOPTIMIZE"), "Enable Python assertions")
    git("cat-file", "-e", PIN + "^{commit}")
    command("swift", "build", "--package-path", "native", "-j", os.getenv("SWIFT_JOBS", "2"))
    for tool in ("TailfinReplay", "TailfinStudio"):
        command("swift", "build", "--package-path", "native", "-c", "release",
                "--product", tool, "-j", os.getenv("SWIFT_JOBS", "2"))
    report("swift-build", revision=git("rev-parse", "HEAD"), upstream=PIN)
    synthetic(DEBUG)
    probes = {
        "studio-music": ["node", "native/scripts/prepare-studio.mjs", "--check"],
        "appkit-source": ["bash", "native/scripts/accept-flight-ui.sh"],
        "fixed-terrain-normals": ["node", "native/scripts/check-fixed-terrain-normals.cjs"],
        "city-footprint-priority": ["node", "native/scripts/city-footprint-priority.mjs", "--local-scene"],
        **{name: [sys.executable, f"native/scripts/{name}.py"] for name in (
            "lint-metal-graph", "check-cloud-field-msl", "check-cloud-light-filter")},
        "replay-parity": ["node", "native/scripts/replay-parity.mjs", "--prebuilt"],
        **{name: ["node", f"native/scripts/{name}.mjs"] for name in (
            "airframe-controls", "airframe-optics", "livery-glb",
            "flight-handling", "flight-layers", "flight-hub", "atlas-local", "atlas-handoff", "atlas-coordinate-bookmarks",
            "live-hangar-switch",
            "flyby-local", "offline-library", "surface-stream", "ocean-surface", "global-scenery", "cohesive-cascade", "progressive-terrain", "polar-surface", "check-mapzen-polar-edge", "check-ridge-wet-interior", "check-land-inland-spec", "check-night-pigment", "city-facade-reflections",
            "lightning-shutter", "check-live-terrain-tropics", "check-live-paired-land-flash", "cloud-launch-phase", "check-display-transfer", "check-source-bloom", "check-terrain-aerial", "check-fixed-terrain-photo-mips", "check-tier-geometric-bump", "cirrus-avionics", "cirrus-pfd", "cirrus-mfd",
            "cirrus-map-route", "cirrus-radar", "cirrus-vision", "cirrus-overlay", "cirrus-com-position",
            "airbus-panes", "airbus-readout", "airbus-cabin-coat", "airbus-exterior", "airbus-self-shadow",
            "audio-controls", "flight-soundscape", "showcase-plan", "showcase-preflight", "showcase-director", "check-showcase-cloud-phase", "check-showcase-camera-filter", "showcase-video-raster")},
    }
    failures = []
    for name, argv in probes.items():
        try:
            command(*argv)
            report(name)
        except (OSError, ValueError) as exc:
            failures.append(name)
            report(name, "failed", error=str(exc))
    report("apple-gpu-and-interaction", "not-run")
    report("provider-and-browser-comparison", "not-run")
    require(not failures, "Failed: " + ", ".join(failures))


def apple(build, proof=None, staged=None):
    require(sys.platform == "darwin", "Requires an authorized Mac; no GPU checks run")
    receipt = dict(line.split("=", 1) for line in (build / "receipt").read_text().splitlines())
    expected = staged or (git("rev-parse", "HEAD"), git("rev-parse", "HEAD:native"))
    require(receipt.get("status") == "compiled-not-run" and receipt.get("configuration") == "release"
            and (receipt.get("commit"), receipt.get("native_tree")) == tuple(expected),
            "Build is not the release staged from the expected commit and native tree")
    if staged:
        command("bash", ROOT / "native/scripts/prepare-apple-acceptance.sh", "--verify-staged", *expected, build)
    folder = Path(receipt["binary_directory"])
    expected = (build / "binary-sha256").read_text().splitlines()
    for product in ("TailfinMetal", "TailfinReplay", "TailfinStudio"):
        path = folder / product
        require(path.resolve().is_relative_to((build / "build").resolve())
                and f"{digest(path)}  {path}" in expected, f"Wrong binary: {product}")
    binary = folder / "TailfinMetal"
    report("apple-build", revision=receipt["commit"], sha256=digest(binary))
    cache = command(binary, "--check-metal-cloud-cache", capture=True)
    match = re.search(r"8192 field and light cells; max (\d+)/(\d+) UNORM codes\.", cache)
    require(match and max(map(int, match.groups())) <= 2, "Expected both cache errors <=2 codes")
    report("apple-cache", observation=cache)
    smoke = command(binary, "--check-metal-cloud-pipeline", capture=True)
    require("verified clear/cloudy/IMC 8×8" in smoke, "Expected all three pipeline cases")
    report("apple-injected-pipeline", observation=smoke)
    synthetic(binary, proof)
    return binary


def plane(binary, path):
    sha = digest(path)
    require(sha in A350, "Expected a pinned private A350 decode, not a proxy")
    rig = query(binary, "--inspect-airframe-rig", path, "heavy")
    require(not rig["absent"] and len(set(rig["bound"])) == 13, "Incomplete A350 controls")
    optics = query(binary, "--inspect-airframe-optics", path, "--experimental")
    require(len(optics) == 104 and sum(x["airbusPanes"] for x in optics) == 1
            and sum(x["airbusReadout"] for x in optics) == 1, "Incomplete A350 surfaces")
    maps = query(binary, "--inspect-airframe-data-maps", path, "0", "standard")
    require(sum(m["airbusGroup"] == 1 for m in maps) == 81 and
            sum(m["airbusGroup"] == 2 for m in maps) == 23, "Wrong exterior/cockpit grouping")
    report("a350-input", sha256=sha, bindings=len(rig["bound"]), surfaces=len(optics))
    return sha


def flight_code(proof=None):
    if proof is not None:
        return (proof / "flight-code.txt").read_text().strip()
    text = git("show", PIN + ":docs/sharing.md")
    return next(line for line in text.splitlines() if line.startswith("tf:version=1;lat=67.98178;"))


def paint_spec(folder):
    if folder is None:
        return None

    def local(name):
        path = folder / name
        require(path.is_file() and not path.is_symlink(), f"Expected a local {name}")
        return path

    path = local("finish.json")
    require(0 < path.stat().st_size <= 16_384, "Wrong finish size")
    data = path.read_bytes()
    draft = json.loads(data)
    spec = dict(source="native-airliner", finishSHA256=hashlib.sha256(data).hexdigest(),
                skin=1, wing=9, fin=2, accents=5)
    # Do not look for, load or hash unused artwork.
    for mark in ("github", "x"):
        visible = draft[mark]["visible"]
        require(isinstance(visible, bool), "Invalid finish visibility")
        if visible:
            artwork = local(mark + "-mark.path")
            require(0 < artwork.stat().st_size <= 1024, "Wrong mark size")
            spec[mark + "MarkSHA256"] = digest(artwork)
    return spec


def capture_args(model, world, album, paint=None, ocean=False, proof=None, horizon=False, phase=False, output=False, exterior=False, drawable=False, bloom=False, shadow=False, aerial=False, wet_sun=False):
    # No provider, online tiles, generic flag passthrough or automatic export.
    args = ["--framed-flyby", flight_code(proof), "--world-surface", world, "--airframe", model,
            "--airframe-rig", "enabled", "--airframe-optics", "experimental",
            "--renderer", "experimental-hdr", "--album", album, "--capture-framed-once", "enabled"]
    if paint is not None:
        args.extend(["--airliner-paint", paint])
    if ocean:
        args.extend(["--ocean-surface", "experimental"])
    if horizon:
        args.extend(["--ocean-horizon", "experimental"])
    if phase:
        args.extend(["--cloud-phase", "original-flyby"])
    if output:
        args.extend(["--output-transform", "original-browser"])
    if exterior:
        args.extend(["--airbus-exterior-optics", "experimental"])
    if drawable:
        args.extend(["--capture-drawable", "2000x1300"])
    if bloom:
        args.extend(["--source-bloom", "original-browser"])
    if shadow:
        args.extend(["--airbus-self-shadow", "experimental"])
    if aerial:
        args.extend(["--terrain-aerial", "original-browser"])
    if wet_sun:
        args.extend(["--wet-terrain-sun", "original-browser"])
    return args


def same_ocean(observation, ocean):
    require(observation["ocean"] is ocean and observation["classifiedWater"] is ocean,
            "Expected both the ocean pass and the classified mask, or neither")


def same_cloud_phase(observation, requested):
    actual = observation.get("cloudPhase")
    if not requested:
        require(actual is None, "Unexpected original Flyby cloud phase")
        return
    require(isinstance(actual, dict)
            and all(actual[key] == expected for key, expected in dict(
                settleSteps=6, requestedStep=.45, timePerStep=.1, weatherTextureSpan=64000).items()),
            "Wrong clamped weather settle cadence")
    scale = 40075016.68557849 / 360
    lat, lon = 67.98178, 12.90236
    initial = [math.fmod((lon - 7.98) * scale * math.cos(math.radians(lat)), 256000),
               math.fmod((46.58 - lat) * scale, 256000)]
    settled = [initial[0] + 12, initial[1] - 8.4]
    for key, expected in (("geographic", initial), ("hero", initial), ("wind", settled)):
        require(len(actual[key]) == 2 and all(abs(x - y) < 1e-8 for x, y in zip(actual[key], expected)),
                "Wrong original geographic phase/hero: " + key)


def same_grid(actual, expected):
    # Generation is a per-stream ticket; base then detail takes two requests,
    # whereas a direct detail query only takes one.
    for field in ("demZoom", "colorZoom", "grid", "spacing", "originX", "originZ", "heightSHA256", "rgbaSHA256"):
        require(actual[field] == expected[field], f"Wrong local grid: {field}")


def surface(binary, world, model, model_sha, paint=None, ocean=False, proof=None, horizon=False, phase=False, output=False, exterior=False, drawable=False, bloom=False, shadow=False, aerial=False, wet_sun=False):
    expected_paint = paint_spec(paint)
    # The local pilot can be regenerated independently. Require the exact
    # 22 Terrarium and 22 Sentinel-2 RGB payloads, not just claimed metadata.
    config = json.loads((world / "surface.json").read_text())
    manifest = json.loads((world / "manifest.json").read_text())
    files = manifest["fileSHA256"]
    plan = query(binary, "--plan-world-surface", world, START)
    tiles = sorted(plan["base"] + plan["detail"])
    fingerprint = hashlib.sha256("".join(f"{files[k]}  {k}\n" for k in tiles).encode()).hexdigest()
    require(manifest["scene"] == "S2A_32WPA_20240721_0_L2A" and len(tiles) == 44
            and fingerprint == "7f7b25f0a290aa00b552c41c217af97524bc42af3454357f432770c1f9a9e746",
            "Not the pinned Lofoten pilot or incomplete plan")
    masks = sorted(plan.get("water", []))
    require(not ocean or config.get("waterCoverageZoom") == 11,
            "The Lofoten ocean gate requires the classified coastal pack")
    if config.get("waterCoverageZoom") is not None:
        mask_sha = hashlib.sha256("".join(f"{files[k]}  {k}\n" for k in masks).encode()).hexdigest()
        require(len(masks) == 16 and mask_sha == "3da5d6489837b30890da9f231a0b7925e3e5f69f6b3003df9d40379d196293d2",
                "Expected the pinned coastal masks")
    for name in tiles + masks + ["surface.json", "CREDITS.txt"]:
        path = world / name
        require(path.resolve() == path and digest(path) == files[name], f"Changed pilot file: {name}")
    result = query(binary, "--check-world-detail", world, START)
    grid = config.get("surfaceGrid", 129)
    require((grid, config["spacing"]) in ((129, 171.875), (257, 85.9375))
            and (config["latitude"], config["longitude"]) == (67.98178, 12.90236)
            and result["status"] == "detail" and result["count"] == grid
            and result["elevationZoom"] == result["imageryZoom"] == 11,
            "Local detail was incomplete, changed or fell back")
    report("local-pair", scene=manifest["scene"], grid=grid, fingerprint=fingerprint)
    if masks:
        mask = query(binary, "--inspect-ocean-surface", world)
        require(mask["water"] + mask["land"] == mask["covered"] == grid * grid
                and 0.6 < mask["water"] / mask["covered"] < 0.75, "Unexpected masked water coverage")
        report("coastal-mask", water=mask["water"], land=mask["land"], rendered=False)
    base = query(binary, "--check-world-base", world, START)
    require(base["status"] == "base" and base["elevationZoom"] == base["imageryZoom"] == 10,
            "Missing paired base")
    code = flight_code(proof)
    flyby = query(binary, "--check-world-flyby", world, code)
    x, y, z = flyby["subjectPosition"]
    require(flyby["canonicalCode"] == code and flyby["position"] == [0, 6000, 0]
            and abs(x - 7770.6) < 1e-5 and abs(z - 5479) < 1e-5 and math.isfinite(y),
            "Wrong Golden Cumulus framed launch")
    report("golden-cumulus-flyby", subjectMeters=y, rendered=False)
    with tempfile.TemporaryDirectory(prefix="tailfin-control-") as directory:
        album = Path(directory) / "unwritten-album"
        dry = query(binary, "--check-framed-capture", *capture_args(model, world, album, paint, ocean, proof, horizon, phase, output, exterior, drawable, bloom, shadow, aerial, wet_sun))
        require(dry["rendered"] is False and not album.exists() and dry["flyby"] == flyby
                and dry["airframeSHA256"] == model_sha and dry["bindings"] == 13,
                "Frozen launch did not match independent input checks")
        same_grid(dry["surface"], result["surface"])
        same_ocean(dry, ocean)
        same_cloud_phase(dry, phase)
        require(dry.get("outputTransform") == ("original-browser" if output else None),
                "Framed launch selected the wrong display transform")
        require(dry.get("airbusExteriorOptics") is (True if exterior else None),
                "Framed launch selected the wrong original A350 material option")
        require(dry.get("requestedDrawable") == (dict(width=2000, height=1300, quality="high") if drawable else None),
                "The selected scene would not lock the comparison drawable at high quality")
        require(dry.get("sourceBloom") is (True if bloom else None), "Framed launch selected the wrong source bloom")
        require(dry.get("airbusSelfShadow") is (True if shadow else None),
                "Framed launch selected the wrong A350 self-shadow option")
        require(dry.get("sourceTerrainAerial") is (True if aerial else None),
                "Framed launch selected the wrong paired terrain aerial perspective")
        if aerial:
            report("source-terrain-aerial-inputs", rendered=False, grid=grid)
        require(dry.get("sourceOceanTerrainSun") is (True if wet_sun else None),
                "Framed launch selected the wrong classified wet terrain shadow")
        if wet_sun:
            report("wet-terrain-sun-inputs", rendered=False, grid=grid)
        if phase:
            report("original-cloud-phase", rendered=False, settleSeconds=.6, wind=dry["cloudPhase"]["wind"])
        segments = dry.get("proceduralOceanSegments")
        if horizon:
            require(type(segments) is int and 0 < segments <= 4 * (grid - 1),
                    "Missing or invalid classified ocean continuation")
            report("procedural-ocean-candidate", segments=segments, rendered=False)
        else:
            require(segments is None, "Unexpected procedural ocean continuation")
        require(dry.get("paint") == expected_paint, "Wrong local finish or material assignments")
        if expected_paint:
            report("local-airliner-paint", sha256=expected_paint["finishSHA256"], rendered=False)
        report("frozen-launch-inputs", oceanRequested=ocean, rendered=False)
        if proof is not None:
            atlas, plan = proof / "atlas.json", proof / "lofoten.json"
        else:
            atlas, plan = Path(directory) / "atlas.json", "examples/lofoten.json"
            command("node", "native/scripts/export-local-atlas.mjs", "en", atlas)
        take = query(binary, "--showcase-preflight", plan, atlas, world, "60")
    require(take["weather"] == "sky-clear" and take["sun"] == [24, 254]
            and take["aircraft"] == "a350-1000" and take["shot"] == 7
            and take["destination"] == "lofoten-islands" and take["spanMeters"] == 13200
            and take["elevationZoom"] == take["imageryZoom"] == 11
            and [row["index"] for row in take["poses"]] == list(range(180)),
            "Unexpected clear control schedule")
    report("clear-control-poses", poses=180, rendered=False)
    return result["surface"], y, expected_paint, segments


def verify_frame(frame, subject_height):
    require(frame["aircraft"] == "heavy" and frame["shotId"] == 7
            and frame["weather"] == "golden-cumulus", "Wrong aircraft, camera or weather")
    require(frame["orbit"] == dict(yaw=0, pitch=0, zoom=1), "Camera moved")
    sky = frame["conditions"]
    require(sky["sunElevation"] == 14 and sky["sunAzimuth"] == 238 and sky["coverage"] == 0.51,
            "Sun or cloud settings changed")
    # Flyby target offsets are normalized Mercator, relative to the START anchor.
    lat, lon = map(float, START.split(","))
    scale = 40075016.68557849 * math.cos(math.radians(lat))
    y = math.asinh(math.tan(math.radians(lat))) - 2 * math.pi * 5479 / scale
    target = sky["subject"]
    require(target["fov"] == 32 and abs(target["elevation"] - subject_height) < 1e-4
            and abs(target["latitude"] - math.degrees(math.atan(math.sinh(y)))) < 1e-6
            and abs(target["longitude"] - (lon + 360 * 7770.6 / scale)) < 1e-6,
            "Wrong target or lens")
    # The one-shot renderer warms its GPU history, not the simulation clock.
    distance = 111320 * math.hypot(frame["lat"] - lat, (frame["lon"] - lon) * math.cos(math.radians(lat)))
    require(distance < 0.1 and abs(frame["altM"] - 6000) < 0.01
            and abs(frame["headingDeg"] - 180) < 0.01, "Expected frozen startup pose")
    return round(distance, 3)


def composition(receipt, width, height, subject_height):
    # Independently project the actual Float32 camera, not just the saved shot ID.
    # Source: pinned src/camera/landmark-chase.ts, neutral formation orbit.
    eye, f, up = (receipt[key] for key in ("eye", "forward", "up"))
    right = (f[1]*up[2] - f[2]*up[1], f[2]*up[0] - f[0]*up[2], f[0]*up[1] - f[1]*up[0])

    def dot(a, b):
        return sum(x * y for x, y in zip(a, b))

    require(abs(dot(f, up)) < 1e-4, "Skewed view")
    aspect = width / height
    half = math.tan(math.radians(receipt["fov"] / 2))
    t = min(1.0, max(0.0, (aspect - 0.76) / (1.45 - 0.76)))
    portrait = t * t * (3 - 2 * t)
    ax, ay = -0.435 * portrait, -0.46 + 0.23 * portrait

    def offset(position, x, y):
        delta = [a - b for a, b in zip(position, eye)]
        z = dot(delta, f)
        require(z > 0, "Framed subject behind camera")
        px = (dot(delta, right) / (z * half * aspect) - x) * width / 2
        py = (dot(delta, up) / (z * half) - y) * height / 2
        return z, math.hypot(px, py)

    # The 73.8 m wingspan sets the apparent size of the A350. The landmark
    # elevation here is relative to the simulator's curved ground, not raw DEM.
    x, z = 7770.6, 5479.0
    h = subject_height - (x*x + z*z) / 12742000
    depth, plane_error = offset((0, 6000, 0), ax, ay)
    gap, target_error = offset((x, h, z), -0.61 * ax, -0.58 * ay)
    expected = min(0.74 * math.hypot(x, h - 6000, z),
                   73.8 / (2 * (0.405 - 0.075 * portrait) * half * min(aspect, 1.95)))
    require(gap > depth and abs(depth - expected) < 0.5, "Wrong A350 framing distance")
    error = max(plane_error, target_error)
    require(error < 1, "Aircraft or landmark off the source framing by at least one pixel")
    return round(error, 4)


def verify_locked_raster(receipt, selected):
    proof = receipt.get("raster")
    if not selected:
        require(proof is None, "Unrequested frozen comparison raster proof")
        return
    require(isinstance(proof, dict) and receipt["width"] == 2000 and receipt["height"] == 1300,
            "Expected the exact matched drawable and same-frame raster receipt")
    dimensions = ((2000, 1300),) * 3
    got = tuple((proof[prefix + "Width"], proof[prefix + "Height"]) for prefix in ("drawable", "scene", "depth"))
    require(got == dimensions and proof["quality"] == "high" and
            isinstance(proof["metalDevice"], str) and proof["metalDevice"].strip(),
            "Expected full-size high-quality HDR color/depth without enlargement")


def verify_photo(folder, model_sha, sample, subject_height, expected_paint, ocean, segments, phase=False, output=False, exterior=False, drawable=False, bloom=False, shadow=False, aerial=False, wet_sun=False):
    photo = json.loads((folder / "photo.json").read_text())
    receipt = json.loads((folder / "receipt.json").read_text())
    image = folder / "original.png"
    with image.open("rb") as stream:
        header = stream.read(24)
    require(header[:16] == b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR", "Missing PNG header")
    width, height = struct.unpack(">II", header[16:])
    require(0 < width <= 4096 and 0 < height <= 4096 and photo["width"] == receipt["width"] == width
            and photo["height"] == receipt["height"] == height, "PNG size mismatch")
    verify_locked_raster(receipt, drawable)
    expected_mips = [[1000, 650], [500, 325], [250, 162], [125, 81], [62, 40]] if bloom else None
    require(receipt.get("bloomMipSizes") == expected_mips,
            "The completed GPU frame did not use the exact requested bloom pyramid")
    if bloom:
        report("original-source-bloom", mipSizes=expected_mips)
    expected_shadow = dict(scope="a350-exterior-self", mapWidth=2048, mapHeight=2048, casterDraws=81,
                           twoSidedCasterDraws=2) if shadow else None
    require(receipt.get("airbusSelfShadow") == expected_shadow,
            "The completed GPU frame did not use the exact requested A350 shadow casters")
    if shadow:
        report("a350-self-shadow", **expected_shadow)
    expected_aerial = dict(transform="original-browser", stage="resolved-paired-surface",
                           sampleGrid=sample["grid"]) if aerial else None
    require(receipt.get("terrainAerial") == expected_aerial,
            "The completed draw did not use the requested original paired-terrain aerial perspective")
    expected_wet_sun = dict(transform="original-browser",scope="finite-paired-wet",taps=8,
                            sampleGrid=257,auxiliaryReflectionPath=False) if wet_sun else None
    require(receipt.get("wetTerrainSun") == expected_wet_sun,
            "The completed draw did not use the requested classified wet terrain sunlight")
    require(photo["hasReceipt"] is True and receipt["version"] == photo["version"] == 1
            and photo["id"] == receipt["photoID"]
            and uuid.UUID(photo["id"]) == uuid.UUID(folder.name)
            and photo["frame"] == receipt["frame"] and digest(image) == receipt["sha256"],
            "Wrong photo, frame, or PNG hash")
    for flag in ("gpuCompleted", "rig", "optics", "pairedSurface", "loadedAirframe"):
        require(receipt[flag] is True, f"Missing {flag}")
    require(receipt["fallback"] is False and receipt["renderer"] == "experimental-hdr"
            and receipt["cloudField"] == "original", "Fallback, legacy or synthetic clouds")
    require(receipt["airframeSHA256"] == model_sha and receipt["airframe"] == "heavy"
            and receipt["airframeDraws"] == 81, "Wrong aircraft or no draws")
    require(receipt["blending"] is False and receipt["cockpit"] is False,
            "Transition in progress or exterior not visible")
    for key in ("eye", "forward", "up"):
        require(len(receipt[key]) == 3 and all(map(math.isfinite, receipt[key])), "Invalid view")
    require(abs(receipt["fov"] - 32) < 1e-4 and all(
        abs(math.hypot(*receipt[k]) - 1) < 1e-4 for k in ("forward", "up")), "Unexpected camera")
    same_ocean(receipt, ocean)
    same_cloud_phase(receipt, phase)
    display = receipt.get("outputTransfer")
    if output:
        require(isinstance(display, dict) and display["transform"] == "original-browser"
                and abs(display["settledCameraDensity"]) < 1e-7
                and abs(display["exposure"] - 1.0054) < 1e-7,
                "The GPU receipt did not encode the pinned Golden Cumulus source exposure")
        report("original-display-transfer", exposure=display["exposure"],
               settledCameraDensity=display["settledCameraDensity"])
    else:
        require(display is None, "Unrequested original-browser display transform")
    material = receipt.get("airbusExterior")
    if exterior:
        require(isinstance(material, dict) and material["environmentReady"] is True
                and 26 <= material["shadedDraws"] <= 81 and material["clearcoatedDraws"] == 26,
                "The GPU receipt did not encode the original A350 exterior and 26 clearcoat draws")
        report("a350-exterior-materials", **material)
    else:
        require(material is None, "Unrequested original A350 exterior material optics")
    require(receipt.get("proceduralOceanSegments") == segments,
            "Capture did not encode the admitted procedural ocean continuation")
    require(receipt.get("paint") == expected_paint, "Capture did not use the admitted finish")
    same_grid(receipt["surface"], sample)
    distance = verify_frame(photo["frame"], subject_height)
    report("same-drawable-evidence", oceanEncoded=ocean, proceduralOceanSegments=segments,
           originalFlybyPhase=phase, sha256=receipt["sha256"], width=width, height=height,
           draws=receipt["airframeDraws"], metersFromStart=distance,
           projectionErrorPx=composition(receipt, width, height, subject_height))
    if aerial:
        report("original-terrain-aerial", **expected_aerial)
    if wet_sun:
        report("original-wet-terrain-sun", **expected_wet_sun)
    report("browser-visual-parity", "not-run")


def launch(binary, model, world, album, paint, ocean, proof=None, horizon=False, phase=False, output=False, exterior=False, drawable=False, bloom=False, shadow=False, aerial=False, wet_sun=False):
    require(not album.is_relative_to(ROOT), "Use a private new album outside the checkout")
    album.mkdir(mode=0o700)
    command(binary, *capture_args(model, world, album, paint, ocean, proof, horizon, phase, output, exterior, drawable, bloom, shadow, aerial, wet_sun), timeout=240)
    photos = [p for p in album.iterdir() if (p / "photo.json").is_file()]
    require(len(photos) == 1, "Expected exactly one new saved photo")
    return photos[0]


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    lanes = cli.add_subparsers(dest="lane", required=True)
    for name in ("portable", "apple", "model", "inputs", "launch", "verify", "proof"):
        parser = lanes.add_parser(name)
        if name in ("apple", "launch"):
            parser.add_argument("build", type=Path)
            parser.add_argument("--staged-source", nargs=2, metavar=("COMMIT", "NATIVE_TREE"),
                                help="Use the pinned source-only proof stage instead of a Git checkout")
        if name == "proof":
            parser.add_argument("proof", type=Path)
        if name in ("inputs", "verify"):
            parser.add_argument("--proof-dir", type=Path, metavar="DIR",
                                help="Use a stage's pinned proof corpus without needing upstream Git objects")
        if name in ("model", "inputs", "launch", "verify"):
            parser.add_argument("model", type=Path)
        if name in ("inputs", "launch", "verify"):
            parser.add_argument("world", type=Path)
            parser.add_argument("--ocean-surface", choices=("experimental",),
                                help="Require the Lofoten masked pack and the native ocean pass")
            parser.add_argument("--ocean-horizon", choices=("experimental",),
                                help="Require and verify a procedural sea horizon outside positively classified coverage")
            parser.add_argument("--cloud-phase", choices=("original-flyby",),
                                help="Require the original Flyby geographic cloud origin and clamped weather settle")
            parser.add_argument("--output-transform", choices=("original-browser",),
                                help="Verify opt-in browser ACES/sRGB at the settled original Flyby phase")
            parser.add_argument("--airbus-exterior-optics", choices=("experimental",),
                                help="Require and verify independently enabled A350 exterior materials")
            parser.add_argument("--capture-drawable", choices=("2000x1300",),
                                help="Require actual full-sized Metal drawable and HDR color/depth at High")
            parser.add_argument("--source-bloom", choices=("original-browser",),
                                help="Require the original glow on the full-size original-output capture")
            parser.add_argument("--airbus-self-shadow", choices=("experimental",),
                                help="Require exact A350 exterior self-shadow casters on the matched drawable")
            parser.add_argument("--terrain-aerial", choices=("original-browser",),
                                help="Require original paired terrain aerial perspective on the locked drawable")
            parser.add_argument("--wet-terrain-sun", choices=("original-browser",),
                                help="Require finite original terrain-sun taps on verified wet Lofoten receivers")
            parser.add_argument("--airliner-paint", type=Path, metavar="DIR",
                                help="Match a locally supplied A350 finish and any visible mark artwork")
        if name == "launch":
            parser.add_argument("new_album", type=Path)
        if name == "verify":
            parser.add_argument("photo_folder", type=Path)
    args = cli.parse_args()
    aerial = getattr(args, "terrain_aerial", None) == "original-browser"
    require(not aerial or (args.capture_drawable == "2000x1300" and args.ocean_horizon is None),
            "Source terrain aerial perspective requires the locked drawable and no procedural ocean continuation")
    wet_sun = getattr(args, "wet_terrain_sun", None) == "original-browser"
    require(not wet_sun or (args.capture_drawable == "2000x1300" and
                           args.ocean_horizon is None and args.ocean_surface == "experimental"),
            "Wet terrain sun needs the full matched drawable, classified local ocean and no procedural continuation")
    if args.lane == "portable":
        return portable()
    if args.lane == "proof":
        return proof_corpus(args.proof)
    proof = None
    if args.lane in ("apple", "launch"):
        build = args.build.resolve()
        if args.staged_source:
            proof = proof_corpus(build / "proof")
        binary = apple(build, proof, args.staged_source)
    else:
        if getattr(args, "proof_dir", None):
            proof = proof_corpus(args.proof_dir)
        binary = DEBUG
    if args.lane == "apple":
        return
    model = args.model.resolve()
    model_sha = plane(binary, model)
    if args.lane == "model":
        return
    world = args.world.resolve()
    paint = args.airliner_paint.resolve() if args.airliner_paint else None
    ocean = args.ocean_surface == "experimental"
    horizon = args.ocean_horizon == "experimental"
    require(not horizon or ocean, "The horizon option requires the masked ocean option")
    phase = args.cloud_phase == "original-flyby"
    output = args.output_transform == "original-browser"
    exterior = args.airbus_exterior_optics == "experimental"
    drawable = args.capture_drawable == "2000x1300"
    bloom = args.source_bloom == "original-browser"
    shadow = args.airbus_self_shadow == "experimental"
    require(not shadow or (drawable and exterior), "The A350 self-shadow requires exterior optics and the locked drawable")
    require(not bloom or (drawable and output), "Source bloom requires the locked drawable and original-browser output")
    require(not output or phase, "Original-browser output requires the original Flyby cloud phase")
    sample, height, spec, segments = surface(binary, world, model, model_sha, paint, ocean, proof, horizon, phase, output, exterior, drawable, bloom, shadow, aerial, wet_sun)
    if args.lane == "launch":
        photo = launch(binary, model, world, args.new_album.resolve(), paint, ocean, proof, horizon, phase, output, exterior, drawable, bloom, shadow, aerial, wet_sun)
        verify_photo(photo, model_sha, sample, height, spec, ocean, segments, phase, output, exterior, drawable, bloom, shadow, aerial, wet_sun)
    if args.lane == "verify":
        verify_photo(args.photo_folder.resolve(), model_sha, sample, height, spec, ocean, segments, phase, output, exterior, drawable, bloom, shadow, aerial, wet_sun)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, StopIteration) as error:
        report("acceptance", "failed", error=str(error))
        sys.exit(1)
