#!/usr/bin/env python3
"""Prepare a private color-only 2048² Lofoten raster from already pinned local sources."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

import numpy as np
import rasterio
from rasterio.enums import ColorInterp, Resampling
from rasterio.transform import from_bounds
from rasterio.warp import reproject, transform_bounds
from rasterio.windows import Window, from_bounds as window_for_bounds

SOURCE = "S2A_32WPA_20240721_0_L2A"
TCI = (173076829,"8580342fce9ca6e84c1f505224281e44f105f42016913b34bec471686bba122d")
SCL = (501782,"42d9ffc16cc738b5215b41dd64af9ce8ba16b631dc58acdfe43c77395a73e48c")
HEIGHT = "3c1bc0d3b14ba4e92328cd8d6da620382dbc9a0a9b93d3b1dea2f611de5574f3"
RGBA = "411348b978c945674fd68d236e3bbe1f23c3c3250fdae6ca80acbb1817e028ff"
MIPS = "17c0f4b8a3f64e3b456c6d3897d703ec87258ec1488af1d4caf3489df81c2ed4"
N = 2048
SIDE = 22000.
HALF = SIDE / 2
START = (67.98178,12.902360000000044)
MERC = 40075016.68557849


def need(ok,key):
    if not ok:
        raise ValueError(key)


def sha(value):
    return hashlib.sha256(value).hexdigest()


def file_pin(p,n,d):
    need(p.is_file() and p.resolve()==p and p.stat().st_size==n,"Missing or unexpected local input "+p.name)
    h=hashlib.sha256()
    with p.open("rb") as f:
        for b in iter(lambda:f.read(1024**2),b""):
            h.update(b)
    need(h.hexdigest()==d,"Unpinned bytes "+p.name)


def geom():
    phi=START[0]*math.pi/180; cs=math.cos(phi); lon=START[1]
    geo_x=(lon+180)/360
    geo_z=(1-math.log(math.tan(phi)+1/cs)/math.pi)*.5
    cx,cy=MERC*(geo_x-.5),MERC*(.5-geo_z)
    meters=HALF/cs
    return cx-meters,cy-meters,cx+meters,cy+meters


def source_window(source,bounds):
    w=window_for_bounds(*transform_bounds("EPSG:3857",source.crs,*bounds,densify_pts=64),
                        transform=source.transform)
    lo=(math.floor(w.col_off)-4,math.floor(w.row_off)-4)
    hi=(math.ceil(w.col_off+w.width)+4,math.ceil(w.row_off+w.height)+4)
    need(0<=lo[0]<hi[0]<=source.width and 0<=lo[1]<hi[1]<=source.height,
         "Pinned COG does not cover the entire window with a real data apron")
    need((hi[0]-lo[0])*(hi[1]-lo[1])<=12_000_000,"Unexpected source window size")
    return Window(*lo,hi[0]-lo[0],hi[1]-lo[1])


def reproject_area(source,values,win,dst,size,resample=Resampling.average):
    out=np.full((size,size),np.nan,dtype="f4")
    reproject(values,out,src_crs=source.crs,src_transform=source.window_transform(win),
              dst_crs="EPSG:3857",dst_transform=dst,dst_nodata=np.nan,
              resampling=resample,warp_mem_limit=32,num_threads=1)
    need(np.all(np.isfinite(out)),"A projected target pixel lacked classified source coverage")
    return out


def encode(out):
    srgb=np.where(out<=.0031308,out*12.92,1.055*np.power(np.maximum(out,0),1/2.4)-.055)
    return np.clip(np.floor(srgb*255+.5),0,255).astype("u1")


def decode_lut():
    a=np.arange(256,dtype="f8")/255.
    return np.where(a<=.04045,a/12.92,((a+.055)/1.055)**2.4).astype("f4")


def reduce2(l):
    return (l[::2,::2]+l[1::2,::2]+l[::2,1::2]+l[1::2,1::2])*.25


def check_surface(args):
    report=json.loads(subprocess.check_output([str(args.metal),"--check-world-detail",
                                                str(args.world),"67.98178,12.90236"],
                                               timeout=90))
    mesh=report["surface"]
    need(report["status"]=="detail" and
         [mesh[k] for k in ("grid","spacing","originX","originZ","demZoom","colorZoom")]
         ==[257,85.9375,-11000,-11000,11,11] and
         (mesh["heightSHA256"],mesh["rgbaSHA256"])==(HEIGHT,RGBA),
         "The prepared color is only for the exact 22 km classified elevation and RGBA pair")


def rgb_and_quality(t,s):
    bounds=geom()
    dst=from_bounds(*bounds,N,N)
    need(dst.a>0 and dst.e<0 and abs(dst.a+dst.e)<2e-9,
         "Raster must have equal projected square texels, ordered north to south and west to east")
    need(t.count==3 and t.dtypes==("uint8",)*3 and t.colorinterp==(ColorInterp.red,ColorInterp.green,ColorInterp.blue)
         and t.crs.to_epsg()==32632 and s.crs==t.crs and tuple(t.res)==(10,10) and tuple(s.res)==(20,20),
         "Unexpected tagged Sentinel TCI/SCL source lattice")
    win,sw=source_window(t,bounds),source_window(s,bounds)
    classes=s.read(1,window=sw)
    need(classes.min()>=2 and classes.max()<=11,"Coverage refused: invalid/no-data pixels in the pinned Sentinel classification apron")
    # The classes here only certify where the color exists. Do not emit or
    # infer a new shoreline/water mask from unknown, dark, cloud or snow classes.
    unknown=reproject_area(s,(~np.isin(classes,[4,5,6])).astype("f4"),sw,dst,N)
    cloud=reproject_area(s,np.isin(classes,[8,9,10]).astype("f4"),sw,dst,N)
    rgb=np.empty((N,N,3),dtype="u1")
    lut=decode_lut()
    for i in (1,2,3):
        pixels=t.read(i,window=win)
        # The TCI dataset declares code 0 as per-band nodata; black/dark water
        # can have legitimate code 0. Coverage comes from SCL, not color code.
        out=reproject_area(t,lut[pixels],win,dst,N)
        need(out.min()>=0 and out.max()<=1,"Unexpected color light range")
        rgb[...,i-1]=encode(out)
    return rgb,{"epsg3857BoundsXY":list(bounds),"northwestPixelCenterXY":list(dst*(.5,.5)),
        "southeastPixelCenterXY":list(dst*(N-.5,N-.5)),"tciSourceWindowPixels":[int(win.width),int(win.height)],
        "sourceClassificationWindowPixels":[int(sw.width),int(sw.height)],
        "fullyLocatedSourceTexels":N*N,
        "texelsTouchingUnknownAsLandOrWater":int((unknown>0).sum()),"texelsTouchingSCLCloud":int((cloud>0).sum()),
        "sourceQualityNotAltered":"observed imagery unchanged except fixed resampling; no invented clear sky or water"}


def generate_mips(base):
    # All moments originate in the quantized physical output's level zero.
    # Intermediate mips are not fed back after quantization.
    lut=decode_lut()
    light=lut[base]
    all_bytes=[];records=[];offset=0
    for i in range(12):
        n=N>>i
        a=np.full((n,n,4),255,dtype="u1")
        a[:,:,:3]=base if i==0 else encode(light)
        raw=a.tobytes()
        need(len(raw)==n*n*4,"Invalid mip byte count")
        records.append({"level":i,"width":n,"height":n,"offset":offset,"bytes":len(raw),"sha256":sha(raw)})
        offset+=len(raw);all_bytes.append(raw)
        if n!=1:
            light=reduce2(light)
    data=b"".join(all_bytes)
    need(len(data)==22_369_620,"Invalid complete 2048² RGBA8 chain")
    return data,records


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    for a in ("tci","scl","world","metal","output"):
        ap.add_argument("--"+a,required=True,type=Path)
    ap.add_argument("--check-only",action="store_true",help="Check a previously staged output, never rewrite it")
    args=ap.parse_args()
    for k in ("tci","scl","world","metal","output"):
        setattr(args,k,Path(os.path.abspath(getattr(args,k))))
    output=args.output
    need(not output.is_relative_to(Path(__file__).resolve().parents[2]),"Keep generated imagery outside the repository")
    need(output.parent.is_dir() and output.parent.resolve()==output.parent,"Need exact local private parent")
    if not args.check_only:
        need(not output.exists() and not output.is_symlink(),"Choose a new output, never overwrite")
    file_pin(args.tci,*TCI);file_pin(args.scl,*SCL)
    check_surface(args)
    with rasterio.Env(PROJ_NETWORK="OFF",GDAL_CACHEMAX=32*1024**2):
        with rasterio.open(args.tci) as t,rasterio.open(args.scl) as s:
            rgb,quality=rgb_and_quality(t,s)
    chain,levels=generate_mips(rgb)
    need(sha(chain)==MIPS,"Reprojection differs from the audited mip bytes; check Rasterio/GDAL and pinned inputs")
    descriptor={"version":1,"width":2048,"height":2048,"heightSHA256":HEIGHT,"rgbaSHA256":RGBA,
                "sourceSHA256":TCI[1],"mipSHA256":sha(chain)}
    descriptive=(json.dumps(descriptor,sort_keys=True,indent=2)+"\n").encode()
    files={"terrain-photo.rgba8":chain,"terrain-photo.json":descriptive}
    if args.check_only:
        for name,data in files.items():
            file_pin(output/name,len(data),sha(data))
    else:
        with TemporaryDirectory(dir=output.parent) as temp:
            staged=Path(temp)/"raster"
            staged.mkdir(mode=0o700)
            for name,data in files.items():
                fd=os.open(staged/name,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
                with os.fdopen(fd,"wb") as f:
                    f.write(data)
                file_pin(staged/name,len(data),sha(data))
            need(not output.exists() and not output.is_symlink(),"Output already exists")
            staged.rename(output)
    out={"checkOnly":args.check_only,"rendered":False,"datasetsFetched":0,"colorSource":SOURCE,
        "capturedUTC":"2024-07-21T11:02:03.341Z","notice":"Contains modified Copernicus Sentinel data 2024. Not Esri or EOX imagery.",
        "verifiedExistingClassifiedPair":True,"mips":levels,"imageByteCount":len(chain),
        "gridOriginMetres":[-HALF,-HALF],"sideLengthMetres":SIDE,"texelMeters":SIDE/N,
        "axisOrder":"row-major north to south then west to east; opaque RGBA8; whole footprint, half-texel center convention",
        "oldMeshSpacingMeters":85.9375,"sourceTransfer":"source TCI RGB interpreted sRGB as in original local pilot; area resample in linear light, retain sRGB bytes",
        "rasterio":rasterio.__version__,"gdal":rasterio.__gdal_version__,"descriptor":descriptor,
        "descriptorSHA256":sha(descriptive),"quality":quality}
    print(json.dumps(out,sort_keys=True),flush=True)

if __name__=="__main__":
    main()
