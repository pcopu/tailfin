#!/usr/bin/env python3
"""Build a bounded independent shoreline mask from a previously authorized local SCL COG only."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct

import numpy as np
import rasterio
from rasterio.enums import Resampling
from rasterio.transform import from_bounds
from rasterio.warp import reproject, transform_bounds
from rasterio.windows import Window, from_bounds as window_for_bounds

SIZE=1024
COG="42d9ffc16cc738b5215b41dd64af9ce8ba16b631dc58acdfe43c77395a73e48c"
PAIR="8fe11358605b5c5dcedbbb870274c625d11d1e96af6c0194c47ac21f304f629c"
HEIGHT="3c1bc0d3b14ba4e92328cd8d6da620382dbc9a0a9b93d3b1dea2f611de5574f3"
COLOR="411348b978c945674fd68d236e3bbe1f23c3c3250fdae6ca80acbb1817e028ff"

def sha(x): return hashlib.sha256(x).hexdigest()
def check(x,why):
    if not x: raise SystemExit(why)

def codec(cog,pair):
    check(cog.resolve()==cog and cog.stat().st_size==501782 and sha(cog.read_bytes())==COG,"Required exact local 2024 Scene Classification Level product")
    pkg=pair.read_bytes()
    check(sha(pkg)==PAIR,"Required exact local matched 22 km Scenery inputs")
    pos=12+struct.unpack_from("<I",pkg,8)[0]
    raw=pkg[pos:pos+264196]; color=pkg[pos+264196:pos+528392]
    check(sha(raw)==HEIGHT and sha(color)==COLOR,"Preset must not change the shadow/terrain image inputs")
    lat,lon=67.98178,12.902360000000044; k=40075016.68557849
    p=lat*math.pi/180; c=math.cos(p)
    mx=k*lon/360; my=k*math.log(math.tan(p)+1/c)/(2*math.pi); r=11000/c
    bounds=(mx-r,my-r,mx+r,my+r)
    dst=from_bounds(*bounds,SIZE,SIZE)
    with rasterio.open(cog) as source:
        w=window_for_bounds(*transform_bounds("EPSG:3857",source.crs,*bounds,densify_pts=64),transform=source.transform)
        x,y=math.floor(w.col_off)-4,math.floor(w.row_off)-4
        x2,y2=math.ceil(w.col_off+w.width)+4,math.ceil(w.row_off+w.height)+4
        check(0<=x<x2<=source.width and 0<=y<y2<=source.height,"SCL lacks apron")
        win=Window(x,y,x2-x,y2-y)
        cls=source.read(1,window=win)
        check(set(np.unique(cls)).issubset(set(range(12))),"Unexpected Sentinel class")
        def warp(a):
            data=np.full((SIZE,SIZE),-1,dtype="f4")
            reproject(a.astype("f4"),data,src_crs=source.crs,src_transform=source.window_transform(win),
                      dst_crs="EPSG:3857",dst_transform=dst,dst_nodata=-1,resampling=Resampling.average,num_threads=1)
            check(np.all((0<=data)&(data<=1)),"Invalid class data/admission")
            return data
        # Positive classes only. Shadow, cloud, snow/ice, dark, unclassified,
        # lost and invalid cells stay unknown, not assumed wet or dry.
        known=warp(np.isin(cls,(4,5,6)))>=1-1e-6
        wet=np.where(known,np.rint(warp(cls==6)*255),0).astype('u1')
    rgba=np.stack((wet,known.astype('u1')*255),axis=-1)
    zz=(np.arange(SIZE)+.5)/SIZE*256
    i=np.floor(zz).astype(int)
    v=(zz-i)[:,None]; u=(zz-i)[None,:]
    old=1-np.frombuffer(color,dtype="u1").reshape(257,257,4)[:,:,3].astype('f8')/255
    a,b,c,d=[old[np.ix_(i+y,i+x)] for y,x in ((0,0),(0,1),(1,0),(1,1))]
    old=(a+(b-a)*u)*(1-v)+(c+(d-c)*u)*v
    large=np.abs(old-wet.astype('f8')/255)
    info=dict(version=1,width=SIZE,height=SIZE,sourceSHA256=COG,heightSHA256=HEIGHT,
              rgbaSHA256=COLOR,maskSHA256=sha(rgba.tobytes()),scope="positive-known-local-scl-456")
    report=dict(rendered=False,known=int(known.sum()),unknown=int((~known).sum()),
                positiveWet=int((wet>0).sum()),wetChangedHalf=int(((large>.5)&known).sum()),
                oldWetNewDry=int(((old>.5)&(wet==0)&known).sum()),
                oldDryNewWet=int(((old==0)&(wet>127)&known).sum()),metersPerTexel=22000/SIZE)
    return rgba,info,report

def main():
    q=argparse.ArgumentParser(description=__doc__)
    q.add_argument("scl",type=Path);q.add_argument("pair",type=Path);q.add_argument("new",type=Path)
    p=q.parse_args()
    check(not p.new.exists(),"Output must be fresh private folder")
    pixels,info,report=codec(p.scl.absolute(),p.pair)
    p.new.mkdir(mode=0o700)
    (p.new/"terrain-shore.rg8").write_bytes(pixels.tobytes())
    (p.new/"terrain-shore.json").write_text(json.dumps(info,sort_keys=True,indent=2)+"\n")
    print(json.dumps({**report,**info}))
if __name__=="__main__":
    main()
