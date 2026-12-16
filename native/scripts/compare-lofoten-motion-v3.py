#!/usr/bin/env python3
"""Register two actual Lofoten motion anchors and project independent support."""
import argparse
from dataclasses import dataclass
import hashlib
import json
import math
import os
from pathlib import Path
import re
import runpy
import struct

import numpy as np
from PIL import Image

S = runpy.run_path(str(Path(__file__).with_name("compare-lofoten.py")))
A = S["A"]
require, read, pin, digest = S["require"], S["read"], S["pin"], S["digest"]
W, H, PIN, MODEL, HEIGHT, COLOR = (S[k] for k in ("W", "H", "PIN", "MODEL", "HEIGHT", "COLOR"))
SHAPE = (H, W)
CAPSULE = "8fe11358605b5c5dcedbbb870274c625d11d1e96af6c0194c47ac21f304f629c"
PLAN = "5377ef7d962592d2a7f9d085cd959d541b643dc3e90ef50036539700483cd5f4"
GRID = "7332bbb1de8b3d425d2a49bad01b115cdb0845de2149f3fc1d83972d5beb2f69"
NATIVE_MODEL = "6239395d877011d11c5b4d6af366d0cce9bf1574ae3e8ac1a113d1c73c7fbbd9"
SOFTWARE = re.compile(r"software|swiftshader|llvmpipe|unknown|warp", re.I)
ANCHORS = (0, 59, 119, 179)
HERO, WIND = S["HERO"], [205440.9598012898, -78443.65166966675]
PLANE = (0, 6000, 0)
TARGET = (7770.6, 5.614099382032785, 5479)
ERODE = 2


def sha(data):
    return hashlib.sha256(data).hexdigest()


@dataclass(frozen=True)
class Pair:
    height: np.ndarray
    archived_support: np.ndarray


def standalone_file(path, maximum):
    path = Path(os.path.abspath(path))
    require(path.is_file() and path.resolve()==path and 0<path.stat().st_size<=maximum,
            f"Missing, linked or oversized standalone input: {path.name}")
    return path


def capsule(path):
    path = standalone_file(path, 3_129_209)
    require(path.stat().st_size == 3_129_209, "Incorrect bounded capsule size")
    data = path.read_bytes()
    require(sha(data) == CAPSULE and data[:8] == b"TFPAIR1\0", "Unknown or modified paired input")
    n = struct.unpack_from("<I", data, 8)[0]
    require(512 <= n <= 4096, "Malformed paired capsule header")
    header = json.loads(data[12:12+n])
    require((header["version"], header["browserPin"], header["grid"], header["origin"],
             header["spacing"], header["drawable"]) == (1, PIN, 257, [-11000, -11000], 85.9375, [W, H]),
            "Wrong scene basis")
    payloads = (("height.f32le", 257*257*4, HEIGHT), ("color.srgba8", 257*257*4, COLOR),
                ("supported.u8", W*H, S["SUPPORT"]))
    offset = 12+n
    fields = []
    for entry, (name, size, expected) in zip(header["payloads"], payloads, strict=True):
        field = data[offset:offset+size]
        require(entry == dict(name=name, bytes=size, sha256=expected) and len(field) == size
                and sha(field) == expected, "Unexpected capsule payload")
        fields.append(field)
        offset += size
    require(offset == len(data), "Trailing capsule data")
    height = np.frombuffer(fields[0], dtype="<f4").reshape(257, 257)
    require(np.all(np.isfinite(height)), "Nonfinite DEM")
    return Pair(height, np.frombuffer(fields[2], dtype=np.uint8).reshape(SHAPE))


def close(value, expected, eps, field):
    require(len(value) == len(expected) and math.dist(value, expected) < eps, "Unmatched " + field)


def cue(i):
    require(type(i) is int and 0 <= i < 180, "Unexpected motion tick")
    t = (i+1)/60
    u = i/179
    e = u*u*(3-2*u)
    orbit = (82*.00165*e, 30*.0023*e, math.exp(-80*.0011*min(i+1,179)/179))
    return t, orbit, (WIND[0]+20*t, WIND[1]-14*t)


@dataclass(frozen=True)
class Pose:
    eye: np.ndarray
    forward: np.ndarray
    up: np.ndarray
    right: np.ndarray
    fov: float

    @classmethod
    def take(cls, row):
        eye, f, u = (np.array(row[k], dtype=np.float64) for k in ("eye", "forward", "up"))
        fov = row["fov"]
        require(all(v.shape == (3,) and np.all(np.isfinite(v)) for v in (eye, f, u))
                and math.dist(eye, PLANE) < 360
                and 28 < fov <= 32 and abs(np.dot(f, u)) < 1e-5
                and abs(np.linalg.norm(f)-1) < 1e-5 and abs(np.linalg.norm(u)-1) < 1e-5,
                "Unexpected held-camera basis")
        f = f/np.linalg.norm(f)
        right = np.cross(f, u)
        right /= np.linalg.norm(right)
        return cls(eye, f, np.cross(right, f), right, fov)

    def project_components(self, points):
        d = points - self.eye
        f = math.tan(math.radians(self.fov)/2)
        return np.stack((d @ self.right/(f*W/H), d @ self.up/f, d @ self.forward), axis=-1)

    def check_formation(self, i):
        _, (yaw, pitch, zoom), _ = cue(i)
        require(abs(self.fov - 32*zoom) < 1e-4, "Wrong lens for this frame")
        tx, ty, tz = TARGET
        q = self.project_components(np.array([PLANE, (tx, ty-(tx*tx+tz*tz)/12742000, tz)]))
        require(np.min(q[:, 2]) > 0, "Camera target behind viewer")
        xy = q[:, :2] / q[:, 2:]
        ax, ay = np.clip((-.435+yaw, -.23+pitch), (-.52, -.53), (.52, .53))
        close(xy[0]*[W/2,H/2], (ax*W/2,ay*H/2), .7, "aircraft framebuffer position")
        close(xy[1]*[W/2,H/2], (-.61*ax*W/2,-.58*ay*H/2), .7, "landmark framebuffer position")
        height = math.tan(math.radians(self.fov)/2)
        depth = 73.8/(2*.33*height*min(W/H,1.95))
        require(abs(q[0,2]-depth)<.5, "Wrong held exterior framing depth")


XY = np.meshgrid(-11000 + np.arange(257)*85.9375, -11000 + np.arange(257)*85.9375)


def draw_triangle(mask, pixels):
    lo = np.maximum(0, np.ceil(np.min(pixels, axis=0)-.5)).astype(int)
    hi = np.minimum([W-1,H-1], np.floor(np.max(pixels, axis=0)-.5)).astype(int)
    l, t = lo
    r, b = hi
    if l>r or t>b:
        return
    x, y = np.arange(l,r+1)[None,:]+.5, np.arange(t,b+1)[:,None]+.5
    a, u, v = pixels
    for j, (p, q) in enumerate(((a,u),(u,v),(v,a))):
        k = (q[0]-p[0])*(y-p[1]) - (q[1]-p[1])*(x-p[0])
        if j == 0:
            sign = k >= 0
            inv = k <= 0
        else:
            sign &= k >= 0
            inv &= k <= 0
    mask[t:b+1,l:r+1] |= sign | inv


def projected_support(pair, pose, near=.08, far=160_000, include_cells=None):
    """Triangle coverage at exact pixel centers, not contents of a color buffer."""
    if include_cells is not None:
        require(include_cells.shape==(256,256) and include_cells.dtype==bool,"Expected an exact terrain-cell selection")
    x, z = XY
    y = np.maximum(pair.height, 0)-((x-pose.eye[0])**2+(z-pose.eye[2])**2)/12742000
    q = pose.project_components(np.stack((x,y,z), axis=-1))
    v, u, d = q[...,0], q[...,1], q[...,2]
    plane = np.stack((d-near, far-d, d-v, d+v, d-u, d+u), axis=-1)
    vis = plane >= 0
    outside = ~vis[:-1,:-1]&~vis[:-1,1:]&~vis[1:,:-1]&~vis[1:,1:]
    mask = np.zeros(SHAPE, dtype=bool)
    points = q.reshape(-1,3)
    planes = plane.reshape(-1,6)
    grid = np.arange(257*257).reshape(257,257)
    def render(poly):
        p = np.array(poly)
        pixels = (p[:,:2] / p[:,2:]*[W/2,-H/2])+[W/2,H/2]
        for i in range(1,len(p)-1):
            draw_triangle(mask,pixels[[0,i,i+1]])
    active=~np.any(outside,axis=-1)
    if include_cells is not None:
        active &= include_cells
    for j,i in np.argwhere(active):
        a,b,c,e = grid[j,i],grid[j,i+1],grid[j+1,i],grid[j+1,i+1]
        for inds in ((a,b,e),(a,e,c)):
            values = planes[list(inds)]
            if np.any(np.all(values<0,axis=0)):
                continue
            poly = [(points[k], planes[k]) for k in inds]
            for k in np.flatnonzero(np.any(values<0,axis=0)):
                clipped = []
                prev, p = poly[-1]
                for nxt, n in poly:
                    if (p[k]>=0)!=(n[k]>=0):
                        t = p[k]/(p[k]-n[k])
                        clipped.append((prev+t*(nxt-prev), p+t*(n-p)))
                    if n[k]>=0:
                        clipped.append((nxt,n))
                    prev, p = nxt, n
                poly = clipped
                if not poly:
                    break
            if len(poly)>=3:
                render([p for p,_ in poly])
    return mask


def erode(mask):
    p = np.pad(mask,ERODE)
    out = mask.copy()
    for v in range(2*ERODE+1):
        for u in range(2*ERODE+1):
            out &= p[v:v+H,u:u+W]
    return out


def geometry(pair, p, n=None, near=.08, far=160_000):
    canonical = projected_support(pair,p,near,far)
    known = canonical
    diff = None
    if n is not None:
        native = projected_support(pair,n,near,far)
        diff = int((canonical^native).sum())
        require(diff<520, "Registered camera bases disagree on geometric footprint")
        known = canonical&native
    admitted = erode(known)
    raw = admitted.astype(np.uint8).tobytes()
    return admitted, raw, dict(canonicalPixels=int(canonical.sum()), cameraFootprintDisagreementPixels=diff,
        commonBeforeBorderErosion=int(known.sum()), erosionPixels=ERODE, admittedPixels=int(admitted.sum()),
        unsupportedOrBorderPixels=W*H-int(admitted.sum()), scope="geometry only; not cloud/aircraft/terrain occlusion",
        nearMetres=near,farMetres=far,maskSHA256=sha(raw))


def scene(receipt):
    require(all(receipt[k] == v for k,v in dict(heightSHA256=HEIGHT,rgbaSHA256=COLOR,grid=257,
        demZoom=11,colorZoom=11,spacing=85.9375,originX=-11000,originZ=-11000).items()), "Changed paired scene")


def motion(m, i, take):
    t, _, wind = cue(i)
    require(m["index"] == i and abs(m["time"]-t)<1e-7 and m["takeID"]==take
            and m["weatherAdvances"]==i+1 and m["inputSHA256"]==GRID and m["fallback"] is False
            and m["hdrScene"]==[W,H] and m["displayEncoding"]=="sRGB", "Mixed motion/raster/fallback")
    close(m["wind"],wind,1e-5,"drift phase")
    close(m["hero"],HERO,1e-5,"hero")


def native_trace(trace):
    require(trace["version"]==1 and trace["renderer"]=="Metal" and trace["fps"]==60
        and trace["zeroDeltaWarmupSamples"]==list(range(1,9)) and trace["sourcePlanSHA256"]==PLAN
        and trace["anchorIndices"]==list(ANCHORS) and trace["mode"] in ("anchors","all")
        and trace["completePNGSequence"] is (trace["mode"]=="all")
        and trace["rawModelSHA256"]==NATIVE_MODEL and len(trace["frames"])==180
        and re.fullmatch(r"[a-zA-Z0-9-]{8,64}",trace["takeID"]), "Invalid native completed-tick trace")
    scene(trace["surface"])
    for i,r in enumerate(trace["frames"]):
        require(r["gpuCompleted"] is True, "Native draw did not complete")
        m = r["motion"]
        motion(m,i,trace["takeID"])
        p = m["temporal"]
        require(p["sample"]==i+9 and p["rawSize"]==[1280,832] and p["resolveSize"]==[W,H]
                and type(p["historyValid"]) is bool and 0<=p["motionFactor"]<=1
                and len(p["subpixel"])==2 and all(math.isfinite(x) for x in p["subpixel"])
                and len(p["windStepMetres"])==2 and all(math.isfinite(x) for x in p["windStepMetres"]),
                "Native cloud cadence or physical pipeline mismatch")
        close(p["windOffsetMetres"],[float(np.float32(x)) for x in m["wind"]],.009,"bound cloud wind")
        close(r["aircraftPosition"],PLANE,1e-6,"native held aircraft")
        close(r["orbit"],cue(i)[1],1e-6,"native camera setup")
        Pose.take(r).check_formation(i)
        if i in ANCHORS or trace["completePNGSequence"]:
            require(all(r.get(k) for k in ("png","pngSHA256","receipt","receiptSHA256")),"Missing native readback")
        else:
            require(not any(r.get(k) for k in ("png","pngSHA256","receipt","receiptSHA256")),
                    "Anchors-only run contains an unaccounted image")


def native_anchor(r, row, trace):
    require(r["version"]==1 and r["renderer"]=="experimental-hdr" and r["gpuCompleted"] is True
        and r["fallback"] is False and r["cloudField"]=="original" and r["airframe"]=="heavy"
        and r["airframeDraws"]==81 and r["airframeSHA256"]==trace["rawModelSHA256"]
        and r.get("paint") is None and r.get("proceduralOceanSegments") in (0,None)
        and r.get("wetTerrainSun") is None
        and all(r[k] is True for k in ("loadedAirframe","rig","optics","pairedSurface","ocean","classifiedWater"))
        and r["blending"] is False and r["cockpit"] is False
        and (r["width"],r["height"])==(W,H)
        and r["motion"]==row["motion"] and r["sha256"]==row["pngSHA256"],
        "Unmatched native anchor receipt/PNG/state")
    scene(r["surface"])
    A["verify_locked_raster"](r,True)
    A["same_cloud_phase"](r,True)
    close([r["frame"]["orbit"][k] for k in ("yaw","pitch","zoom")],row["orbit"],1e-6,"recorded flight orbit")
    # Same canonical still body, subject, lens and conditions; only motion orbit differs.
    A["verify_frame"]({**r["frame"],"orbit":{"yaw":0,"pitch":0,"zoom":1}},TARGET[1])
    require(r["outputTransfer"]["transform"]=="original-browser"
            and math.isfinite(r["outputTransfer"]["exposure"]) and r["outputTransfer"]["exposure"]>0
            and r["airbusExterior"]["environmentReady"] is True
            and 26<=r["airbusExterior"]["shadedDraws"]<=81 and r["airbusExterior"]["clearcoatedDraws"]==26
            and r["airbusSelfShadow"]==dict(scope="a350-exterior-self",mapWidth=2048,mapHeight=2048,
                                           casterDraws=81,twoSidedCasterDraws=2)
            and r["bloomMipSizes"]==[[1000,650],[500,325],[250,162],[125,81],[62,40]]
            and r.get("terrainAerial")==dict(transform="original-browser",stage="resolved-paired-surface",sampleGrid=257),
            "Missing or incompatible completed native color/material factors")
    for k in ("eye","forward","up"):
        close(r[k],row[k],1e-6,"native frame/receipt "+k)
    require(abs(r["fov"]-row["fov"])<1e-6, "Native trace/receipt lens mismatch")


def browser_anchor(r,i,take):
    m = r["motion"]
    motion(m,i,take)
    require(r["renderer"]=="WebGPU" and r["kind"]=="controlled-matched-local-inputs"
        and r["pinnedOriginal"]==PIN and r["gpuCompleted"] is True and r["stockProviderCoverage"] is False
        and r["finiteLocalGrid"] is True and r["aircraft"]=="a350-1000" and r["paint"]=="authored-no-repaint"
        and r["rawModelSHA256"]==MODEL and r["originalModelGitBlob"]==S["BLOB"]
        and r["heightSHA256"]==HEIGHT and r["rgbaSHA256"]==COLOR and r["rasterDimensions"]==[W,H]
        and r["warmupZeroDeltaDraws"]==8 and abs(r["elapsedSeconds"]-m["time"])<1e-7
        and r["visibleExteriorMeshes"]>0 and abs(r["effectiveCloudCoverage"]-.7092)<1e-6
        and m["temporalSample"]==i+9 and m["cloudRaw"]==[1280,832] and m["cloudResolved"]==[W,H]
        and m["sceneHDR"] is True and m["heldBody"] is True and m["toneMapping"]=="ACESFilmic"
        and m["rendererOutputColorSpace"]=="srgb" and m["geometricMask"]=="external-registered-canonical-pose"
        and .01<=r["near"]<100 and 10_000<r["far"]<10_000_000,
        "Unmatched original anchor source/renderer/clock/display")
    close(r["aircraftPosition"],PLANE,1e-6,"original held aircraft")
    close(m["orbit"],cue(i)[1],1e-6,"original camera setup")
    close(r["restoredWindOffset"],m["wind"],1e-6,"original observed wind")
    close(r["restoredHeroCenter"],m["hero"],1e-6,"original observed hero")
    el,az = map(math.radians,(14,238))
    close(r["sunDirection"],(math.cos(el)*math.sin(az),math.sin(el),-math.cos(el)*math.cos(az)),1e-6,"sun")


def browser_trace(trace):
    require(trace["version"]==3 and trace["renderer"]=="WebGPU" and trace["revision"]==PIN
        and trace["rawModelSHA256"]==MODEL and trace["originalModelGitBlob"]==S["BLOB"]
        and trace["drawable"]==trace["hdrScene"]==[W,H] and trace["quality"]=="high"
        and trace["fps"]==60 and trace["flightHeld"] is True and trace["constantGrid"] is True
        and trace["displayEncoding"]=="sRGB" and trace["elapsedAtStart"]==0
        and trace["zeroDeltaWarmupDraws"]==8 and trace["cacheFallback"] is False
        and trace["weather"]=="golden-cumulus" and trace["coverage"]==.51 and trace["sun"]==[14,238]
        and trace["anchorIndices"]==list(ANCHORS) and trace["fullPixelsSaved"] is False
        and trace["stockProviderCoverage"] is False and trace["originalStockCoverageRefused"] is True
        and trace["hardwareAttested"] is True and len(trace["frames"])==180
        and re.fullmatch(r"[a-zA-Z0-9-]{8,64}",trace["takeID"]), "Invalid completed original trace")
    grid=trace["terrain"]
    require(grid==dict(grid=257,spacing=85.9375,origin=[-11000,-11000],
                       heightSHA256=HEIGHT,rgbaSHA256=COLOR), "Original used a different sampled terrain grid")
    for i,r in enumerate(trace["frames"]):
        motion({**r,"takeID":trace["takeID"],"displayEncoding":trace["displayEncoding"]},i,trace["takeID"])
        require(r["gpuCompleted"] is True and r["heldBody"] is True
                and re.fullmatch(r"[a-f0-9]{64}",r["pngSHA256"])
                and r["temporalSample"]==i+9 and r["cloudRaw"]==[1280,832]
                and r["cloudResolved"]==[W,H] and type(r["historyValid"]) is bool,
                "Original frame did not complete or cadence changed")
        close(r["aircraftPosition"],PLANE,1e-6,"original held aircraft")
        close(r["orbit"],cue(i)[1],1e-6,"original camera setup")
        Pose.take(r).check_formation(i)
        if i in ANCHORS:
            require(all(r.get(k) for k in ("png","anchorReceipt","anchorReceiptSHA256")),"Missing original anchor readback")
        else:
            require(not any(r.get(k) for k in ("png","anchorReceipt","anchorReceiptSHA256")),
                    "Unexpected original image outside anchor indices")


def browser_trace_anchor(br,row):
    m = br["motion"]
    require(br["pngSHA256"]==row["pngSHA256"] and abs(br["fov"]-row["fov"])<1e-6,
            "Original anchor receipt is not linked to completed trace")
    for k in ("eye","forward","up","aircraftPosition"):
        close(br[k],row[k],1e-6,"original trace/receipt "+k)
    for k in ("orbit","wind","hero","advection"):
        close(m[k],row[k],1e-6,"original trace/receipt "+k)
    require(m["historyValid"] is row["historyValid"]
            and m["temporalSubpixel"]==row["subpixel"] and m["actualExposure"]==row["exposure"],
            "Original anchor temporal or exposure state differs from its trace")


def png_format(path):
    with Image.open(path) as image:
        require(image.format=="PNG" and image.size==(W,H) and image.mode in ("RGB","RGBA")
                and image.n_frames==1,"Expected one actual 2000x1300 anchor PNG")
        image.verify()


def hardware(root,meta):
    pin(read(root,meta["logs"],4_000_000),meta["logsSHA256"])
    require(re.fullmatch(r"[a-f0-9]{40}",meta["revision"])
        and isinstance(meta["hardware"],str) and 4<=len(meta["hardware"].strip())<=200
        and not SOFTWARE.search(meta["hardware"]),
        "Need separately corroborated physical renderer")


def original_gpu(log):
    require(log["blocked"]==[] and log["errors"]==[],
            "Original capture crossed a blocked network request or runtime error")
    renderers=[]
    for key in ("gpu","gpuAfter"):
        d=log[key]
        renderer=d["auxAttributes"]["glRenderer"]
        require(isinstance(renderer,str) and re.search(r"apple|metal",renderer,re.I)
                and not SOFTWARE.search(renderer) and any(x.get("vendorId")==0x106B for x in d["devices"])
                and d["featureStatus"]["webgpu"].startswith("enabled"),
                "Original capture lacks physical Apple WebGPU evidence before and after")
        renderers.append(renderer)
    require(renderers[0]==renderers[1],"Original GPU changed between recorded hardware observations")


def output_dir(path):
    path = Path(os.path.abspath(path))
    require(not path.exists() and path.resolve()==path,"Use a new private output folder")
    path.mkdir(mode=0o700)
    return path


def grade(manifest,out):
    manifest=standalone_file(manifest,65536)
    root = manifest.parent
    spec = json.loads(manifest.read_bytes())
    require(spec["version"]==3 and [x["index"] for x in spec["anchors"]]==list(ANCHORS), "Need exact four paired anchors")
    pair = capsule(read(root,spec["capsule"],4_000_000))
    nm,bm = spec["native"],spec["browser"]
    hardware(root,nm);hardware(root,bm)
    require(bm["revision"]==PIN,"Unknown original source revision")
    bp=read(root,bm["trace"],1_000_000)
    pin(bp,bm["traceSHA256"])
    bt=json.loads(bp.read_bytes())
    browser_trace(bt)
    browser_log=read(root,bm["logs"],4_000_000)
    require(browser_log==read(bp.parent,bt["hardwareEvidence"],4_000_000),"Original hardware log was not this trace's log")
    original_gpu(json.loads(browser_log.read_bytes()))
    tp = read(root,nm["trace"],1_000_000)
    pin(tp,nm["traceSHA256"])
    trace = json.loads(tp.read_bytes())
    native_trace(trace)
    divergent_history=[]
    for i,(nr,br) in enumerate(zip(trace["frames"],bt["frames"],strict=True)):
        for k,eps in (("eye",.003),("forward",1e-5),("up",1e-5)):
            close(nr[k],br[k],eps,f"registered trace camera {k} at tick {i}")
        require(abs(nr["fov"]-br["fov"])<1e-4,"Registered trace lens differs")
        if nr["motion"]["temporal"]["historyValid"] is not br["historyValid"]:
            divergent_history.append(i)
    anchors = []
    used_files=set()
    hashes=[set(),set()]
    # Complete input validation and color admission before writing masks/crops.
    for a in spec["anchors"]:
        i=a["index"]
        row=trace["frames"][i]
        nrp=read(tp.parent,row["receipt"],65536)
        pin(nrp,row["receiptSHA256"])
        nr=json.loads(nrp.read_bytes())
        native_anchor(nr,row,trace)
        brow=bt["frames"][i]
        brp=read(bp.parent,brow["anchorReceipt"],65536)
        pin(brp,brow["anchorReceiptSHA256"])
        br=json.loads(brp.read_bytes())
        browser_anchor(br,i,bt["takeID"])
        browser_trace_anchor(br,brow)
        require(nr["raster"]["metalDevice"].lower() in nm["hardware"].lower(), "Mismatched capture device")
        n,p=Pose.take(nr),Pose.take(br)
        for k,eps in (("eye",.003),("forward",1e-5),("up",1e-5)):
            close(getattr(n,k),getattr(p,k),eps,"registered pose "+k)
        require(abs(n.fov-p.fov)<1e-4,"Different physical lens")
        n.check_formation(i);p.check_formation(i)
        images=[read(tp.parent,row["png"],24_000_000),read(bp.parent,brow["png"],24_000_000)]
        for j,(f,h) in enumerate(zip(images,(nr["sha256"],br["pngSHA256"]))):
            require(f not in used_files and h not in hashes[j],"Repeated PNG in distinct captures")
            pin(f,h);png_format(f);used_files.add(f);hashes[j].add(h)
        anchors.append((a,i,n,p,nr,br,images))
    summary=[]
    masks={}
    for a,i,n,p,nr,br,images in anchors:
        covered, raw, g = geometry(pair,p,n,max(.08,br["near"]),br["far"])
        masks[i]=raw
        g.update(index=i,time=cue(i)[0],geometryBasis="canonical original receipt with measured native intersection",
                 nativePNGSHA256=nr["sha256"],browserPNGSHA256=br["pngSHA256"],
                 nativeReceiptSHA256=trace["frames"][i]["receiptSHA256"],
                 browserReceiptSHA256=bt["frames"][i]["anchorReceiptSHA256"])
        ne=nr["outputTransfer"]["exposure"];be=br["motion"]["actualExposure"]
        g["displayExposure"]={"native":ne,"browser":be}
        g["nativeHistoryValid"]=nr["motion"]["temporal"]["historyValid"]
        g["browserHistoryValid"]=br["motion"]["historyValid"]
        g["metrics"]="not run; independent visible labels and matching color/transfer required"
        if "labels" in a:
            labels=a["labels"]
            require(labels["method"] in ("renderer-components","separate-blinded-annotation"), "Unknown visibility provenance")
            notes=read(root,labels["evidence"],262144);pin(notes,labels["evidenceSHA256"])
            require(labels["native"]["mask"]!=labels["browser"]["mask"], "Use independent visibility masks")
            nl,bl=(S["labels"](root,labels[k],h) for k,h in
                   (("native",nr["sha256"]),("browser",br["pngSHA256"])))
            if not math.isfinite(ne) or not math.isfinite(be) or abs(ne-be)>1e-5:
                g["metrics"]="withheld; captured exposure differs"
            else:
                try:
                    ni,nc=S["rgb"](images[0],nm.get("srgbEvidence"),nr,root)
                    bi,bc=S["rgb"](images[1],bm.get("srgbEvidence"),br,root,browser_log)
                except (OSError, ValueError, KeyError, TypeError) as exc:
                    g["metrics"]="withheld; "+str(exc)
                else:
                    g["colorProvenance"]=[nc,bc]
                    g["metrics"]=S["compare_components"](ni,bi,nl,bl,covered)
        summary.append(g)
    report=dict(version=3,status="four matched registered anchors examined; not automatic parity",
                scope="finite shared terrain, per-class visibility only; no original provider or worldwide parity",
                capsuleSHA256=CAPSULE,nativeRevision=nm["revision"],originalRevision=PIN,
                nativeCompletedTickRows=180,nativeTraceClaimsCompletePNGSequence=trace["completePNGSequence"],
                browserCompletedTickRows=180,browserContinuousFramesVerified=False,
                temporalHistoryStatusDifferences=divergent_history,
                wallClockFPSMeasured=False,fullParityClaimed=False,anchors=summary)
    result=json.dumps(report,indent=2,allow_nan=False)
    out=output_dir(out)
    for i,raw in masks.items():
        (out/f"support-{i:03}.u8").write_bytes(raw)
    (out/"result.json").write_text(result+"\n")
    print(result)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    sub=p.add_subparsers(dest="lane",required=True)
    g=sub.add_parser("geometry")
    g.add_argument("capsule",type=Path);g.add_argument("poses",type=Path)
    g.add_argument("new_output",type=Path)
    a=sub.add_parser("grade")
    a.add_argument("manifest",type=Path);a.add_argument("new_output",type=Path)
    ns=p.parse_args()
    os.umask(0o077)
    if ns.lane=="grade":
        return grade(ns.manifest,ns.new_output)
    pair=capsule(ns.capsule)
    poses=[json.loads(s) for s in standalone_file(ns.poses,262144).read_text().splitlines()]
    require(len(poses)==4 and [p["index"] for p in poses]==list(ANCHORS),"Expected four ordered geometry anchors")
    for r in poses:
        Pose.take(r).check_formation(r["index"])
    report=[]
    masks={}
    for row in poses:
        _,raw,info=geometry(pair,Pose.take(row))
        masks[row["index"]]=raw
        report.append(dict(index=row["index"],**info))
    out=output_dir(ns.new_output)
    for i,raw in masks.items():
        (out/f"support-{i:03}.u8").write_bytes(raw)
    print(json.dumps(dict(rendered=False,colorMeasured=False,scope="portable pose geometry only",
              capsuleSHA256=CAPSULE,anchors=report),indent=2))


if __name__=="__main__":
    try:
        main()
    except (OSError,ValueError,KeyError,TypeError,OverflowError) as exc:
        raise SystemExit("V3 evidence not admitted: "+str(exc)) from None
