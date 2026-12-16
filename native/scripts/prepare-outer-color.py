#!/usr/bin/env python3
"""Offline exact same-scene 2× photography on the already admitted z10 outer mesh."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path

import numpy as np
import rasterio
from rasterio.enums import ColorInterp, Resampling
from rasterio.transform import from_bounds
from rasterio.warp import reproject, transform_bounds
from rasterio.windows import Window, from_bounds as crop

RING="bc29eeb422b5dcbaeba8b790cc65e02339fe7125d087d5e7ccc16f149b5b1df5"
TCI=(173076829,"8580342fce9ca6e84c1f505224281e44f105f42016913b34bec471686bba122d")
SCL=(501782,"42d9ffc16cc738b5215b41dd64af9ce8ba16b631dc58acdfe43c77395a73e48c")
AREA=(67.98178,12.90236)
MERC=40075016.68557849
WIDTH,HEIGHT=1536,1024
SOURCE="S2A_32WPA_20240721_0_L2A"


def need(condition,error):
    if not condition:
        raise ValueError(error)


def file_hash(p, limit):
    need(p.resolve(strict=True)==p and p.is_file() and not p.is_symlink() and
         0<p.stat().st_size<=limit,"Need exact regular local file: "+p.name)
    with p.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()


def sha(data):
    return hashlib.sha256(data).hexdigest()


def load_ring(p):
    base=p/"terrain-outer.json"
    need(file_hash(base,16_384)==RING,"Outer manifest does not match the admitted geometry")
    m=json.loads(base.read_bytes())
    for filename,row in m["payloads"].items():
        p2=p/filename
        need(filename==p2.name and p2.stat().st_size==row["bytes"] and file_hash(p2,row["bytes"])==row["sha256"],
             "Existing outer geometry, source color or flags changed")
    return m


def bounds(m):
    origin=m["atlas"]["texelAreaOriginMetres"]
    step=m["atlas"]["texelSpacingMetres"]
    need(m["atlas"]["size"]==[768,512] and step[0]==step[1],"Wrong fixed outer texture footprint")
    lat,lon=AREA
    phi=math.radians(lat);scale=math.cos(phi)
    cx=(lon/360)*MERC
    cy=math.log(math.tan(phi)+1/scale)*MERC/(2*math.pi)
    x,z=origin;sx,sz=step
    return (cx+x/scale,cy-(z+sz*512)/scale,cx+(x+sx*768)/scale,cy-z/scale)


def window(dataset,target):
    box=transform_bounds("EPSG:3857",dataset.crs,*target,densify_pts=64)
    w=crop(*box,transform=dataset.transform)
    x,y=math.floor(w.col_off)-4,math.floor(w.row_off)-4
    x2,y2=math.ceil(w.col_off+w.width)+4,math.ceil(w.row_off+w.height)+4
    need(0<=x<x2<=dataset.width and 0<=y<y2<=dataset.height and (x2-x)*(y2-y)<16_000_000,
         "Refuse missing original aerial coverage/apron")
    return Window(x,y,x2-x,y2-y)


def project(values,dataset,win,dst,resampling):
    out=np.full((HEIGHT,WIDTH),np.nan,dtype="f4")
    reproject(values,out,src_crs=dataset.crs,src_transform=dataset.window_transform(win),
              dst_crs="EPSG:3857",dst_transform=dst,dst_nodata=np.nan,resampling=resampling,
              warp_mem_limit=64,num_threads=1)
    need(np.all(np.isfinite(out)),"A required outdoor pixel has no recorded input")
    return out


def lut():
    s=np.arange(256,dtype="f8")/255.
    return np.where(s<=.04045,s/12.92,((s+.055)/1.055)**2.4).astype("f4")


def encode(linear):
    return np.clip(np.floor(np.where(linear<=.0031308,linear*12.92,
                      1.055*np.maximum(linear,0)**(1/2.4)-.055)*255+.5),0,255).astype("u1")


def pyramid(rgb):
    levels=[]
    while True:
        h,w=rgb.shape[:2]
        rgba=np.full((h,w,4),255,dtype="u1")
        rgba[...,:3]=encode(rgb)
        levels.append(rgba.tobytes())
        if (w,h)==(1,1):
            break
        if (w,h)==(3,2): # The last NPOT level covers its complete cell area.
            rgb=np.mean(rgb,axis=(0,1),keepdims=True,dtype="f4")
        else:
            need(w%2==0 and h%2==0,"Unexpected NPOT chain shape")
            rgb=(rgb[::2,::2]+rgb[1::2,::2]+rgb[::2,1::2]+rgb[1::2,1::2])*.25
    return b"".join(levels),len(levels)


def measured(ring,m,rgb):
    old=lut()[np.frombuffer((ring/"z10-color.srgba8").read_bytes(),dtype="u1").reshape(512,768,4)[...,:3]]
    def positions(n):
        pos=(np.arange(n*2,dtype="f4")+.5)/2-.5
        lo=np.clip(np.floor(pos).astype(int),0,n-1)
        hi=np.clip(np.floor(pos).astype(int)+1,0,n-1)
        return lo,hi,(pos-np.floor(pos)).astype("f4")
    a,b,t=positions(768)
    cols=old[:,a]*(1-t)[None,:,None]+old[:,b]*t[None,:,None]
    j,k,w=positions(512)
    paired=cols[j]*(1-w)[:,None,None]+cols[k]*w[:,None,None]
    x,z=m["atlas"]["texelAreaOriginMetres"];dx,dz=m["atlas"]["texelSpacingMetres"]
    x2=x+(np.arange(WIDTH)+.5)*dx/2
    z2=z+(np.arange(HEIGHT)+.5)*dz/2
    outside=(np.abs(z2[:,None])>=11000)|(np.abs(x2[None,:])>=11000)
    oldwater=np.frombuffer((ring/"z10-water.u8").read_bytes(),dtype="u1").reshape(512,768)
    unknown=np.frombuffer((ring/"z10-class-unknown.u8").read_bytes(),dtype="u1").reshape(512,768)
    good=outside & np.repeat(np.repeat((oldwater==0)&(unknown==0),2,0),2,1)
    m=good[:,1:]&good[:,:-1]
    def edges(photo):
        luma=np.dot(lut()[encode(photo)],np.array([.2126,.7152,.0722]))
        return float(np.abs(np.diff(luma,axis=1))[m].mean())
    base,new=edges(paired),edges(rgb)
    need(base>0 and new>base,"No measured detail gain in known unchanged outer land")
    return dict(knownExteriorLandHorzEdges=int(m.sum()),oldLinearGradient=base,newLinearGradient=new,ratio=new/base)


def main():
    a=argparse.ArgumentParser(description=__doc__)
    for n in ("outer","tci","scl","output"):
        a.add_argument(n,type=Path)
    a.add_argument("--check-only",action="store_true")
    p=a.parse_args()
    ring,tc,sc,dest=[Path(os.path.abspath(x)) for x in (p.outer,p.tci,p.scl,p.output)]
    m=load_ring(ring)
    for infile,(n,digest) in ((tc,TCI),(sc,SCL)):
        need(infile.stat().st_size==n and file_hash(infile,n)==digest,"Unexpected source scene")
    target=bounds(m);dst=from_bounds(*target,WIDTH,HEIGHT)
    need(abs(dst.a+dst.e)<1e-8,"Photo footprint uses unequal meter-per-pixel scales")
    with rasterio.open(tc) as t,rasterio.open(sc) as s:
        need(t.crs.to_epsg()==32632 and s.crs==t.crs and tuple(t.res)==(10,10) and tuple(s.res)==(20,20)
             and t.colorinterp==(ColorInterp.red,ColorInterp.green,ColorInterp.blue),"Wrong Sentinel band layout")
        w,sw=window(t,target),window(s,target)
        cls=s.read(1,window=sw)
        need(np.all((cls>=2)&(cls<=11)),"Coverage apron contains non-observed source")
        observed=project(np.ones(cls.shape,dtype="f4"),s,sw,dst,Resampling.average)
        need(np.all(observed==1),"Photo scene not fully observed across terrain footprint")
        colors=np.stack([project(lut()[t.read(c,window=w)],t,w,dst,Resampling.average) for c in [1,2,3]],axis=-1)
    need(np.all((colors>=0)&(colors<=1)),"Reprojected photo outside source range")
    raw,levels=pyramid(colors)
    manifest=dict(version=1,width=WIDTH,height=HEIGHT,mipLevels=levels,mipSHA256=sha(raw),outerSHA256=RING,
                  baseColorSHA256=m["payloads"]["z10-color.srgba8"]["sha256"],sourceSHA256=TCI[1],sclSHA256=SCL[1],
                  texelAreaOriginMetres=m["atlas"]["texelAreaOriginMetres"],texelScaleMetres=m["atlas"]["texelSpacingMetres"][0]/2)
    check=json.dumps(manifest,sort_keys=True,indent=2,allow_nan=False).encode()+b"\n"
    metrics=measured(ring,m,colors)
    if p.check_only:
        need(file_hash(dest/"terrain-outer-photo.rgba8",len(raw))==manifest["mipSHA256"] and
             file_hash(dest/"terrain-outer-photo.json",4096)==sha(check),"Previously generated private output changed")
    else:
        need(dest.parent.is_dir() and dest.parent.resolve()==dest.parent,"Choose a real private output parent")
        dest.mkdir(mode=0o700)
        for name,data in (("terrain-outer-photo.json",check),("terrain-outer-photo.rgba8",raw)):
            with open(dest/name,"xb",opener=lambda n,f:os.open(n,f,0o600)) as f:
                f.write(data)
    print(json.dumps(dict(rendered=False,scene=SOURCE,manifestSHA256=sha(check),mipBytes=len(raw),
                          **manifest,**metrics),allow_nan=False))


if __name__=="__main__":
    main()
