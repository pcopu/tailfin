#!/usr/bin/env python3
"""Offline scenery-shot fixture and CPU line-of-sight audit; never renders images."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import runpy
import struct

import numpy as np

D = runpy.run_path(str(Path(__file__).with_name("compare-lofoten-motion-v3.py")))
SOURCE = "522c6550e0181cd64bef41434d4a724f6037a105"
CLEAR_PLAN = "5377ef7d962592d2a7f9d085cd959d541b643dc3e90ef50036539700483cd5f4"
GOLDEN = "tf:version=1;lat=67.98178;"
GOLDEN_SHA = "7a7139e02e969c2d8f3be5d64c215fb589a0632f76d487ee93188ba2f0b463d8"
R = 6371000
SPACING = 85.9375
EDGE = 11000
WIDTH, HEIGHT = 2000, 1300
COLS, ROWS = 320, 208

# Metres in the fixed original east/up/south coordinate system.
SHOTS = (
    ("ridge-light", (2100, 1550, -1800), (6050, 400, -5700), 34, "clear"),
    ("inlet-shore", (5000, 1550, 5900), (7650, 75, 2500), 38, "clear"),
    ("golden-sky", (2400, 2800, 7300), (7300, 1800, -4000), 42, "golden"),
)


def digest(b):
    return hashlib.sha256(b).hexdigest()


def load_inputs(path, plan, sharing):
    pair = D["capsule"](path)
    raw = path.read_bytes()  # The validated local format and size bind this offset.
    color = 12 + struct.unpack_from("<I", raw, 8)[0] + 257**2*4
    water = 1 - np.frombuffer(raw, "u1", 257**2*4, color).reshape(257, 257, 4)[..., 3]/255.
    clear = plan.read_bytes()
    D["require"](digest(clear)==CLEAR_PLAN, "Use the exact pinned original clear showcase plan")
    cues = json.loads(clear)["cues"]
    sunny = next(c["args"] for c in cues if c.get("call")=="setTimeOfDay")
    clear_weather = next(c["args"][0] for c in cues if c.get("call")=="setWeather")
    golden = [line for line in sharing.read_bytes().splitlines() if line.startswith(GOLDEN.encode())]
    D["require"](len(golden)==1 and digest(golden[0])==GOLDEN_SHA, "Missing original shared Golden Cumulus record")
    golden = golden[0].decode("ascii")
    fields = dict(p.split("=",1) for p in golden.removeprefix("tf:").split(";"))
    D["require"](fields["lat"]=="67.98178" and fields["lon"]=="12.90236"
                 and fields["weather"]=="golden-cumulus" and fields["sunEl"]=="14" and fields["sunAz"]=="238",
                 "Unmatched original Golden Cumulus record")
    presets = {
        "clear": dict(weather=clear_weather, sunElevationDeg=sunny[0], sunAzimuthDeg=sunny[1],
                      source="examples/lofoten.json; weather and sun only", cloudDensityMultiplier=0,
                      cloudCirrusStrength=0),
        "golden": dict(weather="golden-cumulus", sunElevationDeg=14, sunAzimuthDeg=238,
                       rawCloudCoverage=.51, effectiveCloudCoverage=.7092,
                       heroMetres=D["HERO"], settledWindMetres=D["WIND"],
                       source="docs/sharing.md; weather/lighting/phase only", linkSHA256=digest(golden.encode())),
    }
    return pair, water, presets


def normalized(v):
    v = np.asarray(v, dtype=np.float64)
    return v / np.linalg.norm(v)


def pose(eye, look, fov):
    forward = normalized(np.asarray(look) - eye)
    right = normalized(np.cross(forward, [0, 1, 0]))
    up = normalized(np.cross(right, forward))
    return dict(eye=list(eye), forward=forward.tolist(), up=up.tolist(), right=right.tolist(),
                verticalFOVDeg=fov)


def sample(field, x, z):
    """Continuous per-triangle interpolation on the exact shared (a,b,e)/(a,e,c) topology."""
    u, v = (np.clip((a+EDGE)/SPACING,0,256) for a in (x,z))
    i, j = (np.minimum(a.astype(int),255) for a in (u,v))
    fx, fz = u-i, v-j
    a, e = field[j,i], field[j+1,i+1]
    ae = a + (e-a)*np.minimum(fx,fz)
    return ae + np.where(fx>=fz,(field[j,i+1]-a)*(fx-fz),(field[j+1,i]-a)*(fz-fx))


def survey(height, water, p):
    """Coarse nearest-hit planning counts (42.96875m max march); not an acceptance mask."""
    x,y = np.meshgrid((np.arange(COLS)+.5)*2/COLS-1,1-(np.arange(ROWS)+.5)*2/ROWS)
    f = math.tan(math.radians(p["verticalFOVDeg"])/2)
    eye = np.asarray(p["eye"])
    d = np.asarray(p["forward"])[None,None,:] + f*(
            x[...,None]*(WIDTH/HEIGHT)*np.asarray(p["right"]) + y[...,None]*np.asarray(p["up"]))
    d /= np.linalg.norm(d, axis=-1)[...,None]
    # Every chosen eye starts strictly within the local horizontal rectangle.
    D["require"](np.max(np.abs(eye[[0,2]]))<EDGE, "Camera outside pinned local geometry")
    H = np.maximum(height,0)
    exits = [(np.where(d[...,i]<0,-EDGE,EDGE)-eye[i])/np.maximum(np.abs(d[...,i]),1e-10)
             *np.where(d[...,i]<0,-1,1) for i in (0,2)]
    limit = np.minimum(*exits)
    first = np.zeros((ROWS,COLS),dtype=np.uint8)
    step = SPACING/2
    for depth in np.arange(step, min(float(np.max(limit)), 160_000)+step, step):
        idx = (depth<=limit+step)&(first==0)
        if not np.any(idx):
            break
        coords = eye+np.minimum(depth,limit[idx])[:,None]*d[idx]
        sx,sy,sz = coords.T
        HH = sample(H,sx,sz)
        local_h = HH - ((sx-eye[0])**2+(sz-eye[2])**2)/(2*R)
        hit = sy<=local_h
        wet = sample(water,sx[hit],sz[hit])
        raw = HH[hit]
        first.flat[np.flatnonzero(idx)[hit]] = np.where((raw<=9)&(wet>=.9),1,np.where((raw>=38)&(wet<=.1),2,3))
    above = d[...,1]>-math.sqrt(1-(R/(R+eye[1]))**2)
    shoreline = (first==1).copy()
    land = first==2
    for _ in range(5):
        z = np.pad(shoreline,1)
        shoreline = np.logical_or.reduce([z[j:j+ROWS,i:i+COLS] for j in range(3) for i in range(3)])
    counts = dict(directWaterRays=int((first==1).sum()), directLandRays=int(land.sum()),
                  mixedOrUnclassifiedHitRays=int((first==3).sum()),
                  landRaysWithin5SamplesOfWater=int((land&shoreline).sum()),
                  aboveSphericalSeaLimbNoLocalHitRays=int(((first==0)&above).sum()),
                  missingOrBeyondGeometryBelowLimbRays=int(((first==0)&~above).sum()))
    return counts


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("capsule",type=Path)
    p.add_argument("original_plan",type=Path,help="exact original examples/lofoten.json")
    p.add_argument("original_sharing",type=Path,help="original docs/sharing.md containing the Golden Cumulus pin")
    p.add_argument("--exact-footprint", action="store_true",
                   help="also project admitted mesh triangles at all full-raster pixel centers")
    a = p.parse_args()
    pair,w,presets = load_inputs(a.capsule,a.original_plan,a.original_sharing)
    picks = []
    for name, eye, aim, fov, preset in SHOTS:
        cp = pose(eye,aim,fov)
        counts = survey(pair.height,w,cp)
        pick = dict(id=name,camera=cp,preset=preset,cpuSightlines=counts)
        if a.exact_footprint:
            args = tuple(np.array(cp[k]) for k in ("eye","forward","up","right"))
            _, _, pick["cpuCanonicalFootprint"] = D["geometry"](
                pair,D["Pose"](*args,fov),near=.08,far=160_000)
        picks.append(pick)
    settings = dict(mode="paired-fixed-scenery-plan-only",rendered=False,
        originalRevision=SOURCE, drawable=[WIDTH,HEIGHT], sourceGridSHA256=D["GRID"], nativeHeightSHA256=D["HEIGHT"], nativeRGBASHA256=D["COLOR"],
        capsuleSHA256=D["CAPSULE"], anchor=[67.98178,12.90236], coordinateAxes="east/up/south, metres",
        nearFarMetres=[.08,160_000], noExtraCaptureDraw=True, simulationTimeSeconds=0, zeroDeltaWarmupDraws=8,
        worldMotion="locked; no streaming, LOD switch, recenter or replay", aircraft="not a scored component",
        projectionControls="no geometric gap may be labeled sky; water outside shared footprint not scored",
        cpuLattice=[COLS,ROWS], cpuRayStepMaxMetres=SPACING/2, sourcePresets=presets, shots=picks)
    print(json.dumps(settings,indent=2,allow_nan=False))


if __name__=="__main__":
    main()
