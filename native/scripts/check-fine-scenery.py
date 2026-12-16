#!/usr/bin/env python3
"""Independent indexed-geometry oracle for the admitted offline z11 ridge. Not a render."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import struct
import subprocess
import tempfile

import numpy as np

NUM = 256
SIDE = 769
SPACING = 85.9375
PIXELS = 256 << 11
ORIGINAL = "8fe11358605b5c5dcedbbb870274c625d11d1e96af6c0194c47ac21f304f629c"


def check(ok, msg):
    if not ok:
        raise SystemExit(msg)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def native(app, plan, shot, world, destination, *args, fail=False):
    answer = subprocess.run([app, "--check-scenery-once", plan, shot, world, destination, *args],
                            capture_output=True, text=True)
    check(not destination.exists() and (answer.returncode != 0 if fail else answer.returncode == 0),
          "Wrong admission or unexpected output directory: " + answer.stderr)
    return None if fail else json.loads(answer.stdout)


def terrain(world):
    out = np.empty((1024, 1024), dtype="f8")
    h = hashlib.sha256()
    for j in range(488, 492):
        for i in range(1095, 1099):
            data = (world / f"elevation/11/{i}-{j}.rgb").read_bytes()
            h.update(data)
            rgb = np.frombuffer(data, dtype="u1").astype("f8").reshape(256, 256, 3)
            row, col = (j-488)*256, (i-1095)*256
            out[row:row+256, col:col+256] = rgb[..., 0]*256 + rgb[..., 1] + rgb[..., 2]/256 - 32768
    phi = 67.98178*(math.pi/180)
    # Swift geographic anchoring wraps longitude before normalizing.
    lon = ((12.90236+180) % 360+360) % 360-180
    origin = ((lon+180)/360, (1-math.log(math.tan(phi)+1/math.cos(phi))/math.pi)*.5)
    scale = 1/(40075016.68557849*math.cos(phi))
    t = np.arange(SIDE)
    axis = -11000 + ((t//3)+(t % 3)/3)*SPACING
    x = (origin[0]+axis*scale)*PIXELS-.5-1095*256
    y = (origin[1]+axis*scale)*PIXELS-.5-488*256
    i,j = np.floor(x).astype(int),np.floor(y).astype(int)
    a,b = out[np.ix_(j,i)],out[np.ix_(j,i+1)]
    c,d = out[np.ix_(j+1,i)],out[np.ix_(j+1,i+1)]
    fx,fy = (x-i)[None,:],(y-j)[:,None]
    top,bottom = a+(b-a)*fx,c+(d-c)*fx
    return (top+(bottom-top)*fy).astype("<f4"), h.hexdigest()


def triangle(h,u,v):
    a,b,c,d = h
    return np.where(v<=u,a+(b-a)*u+(d-b)*v,a+(d-c)*u+(c-a)*v)


def selected(old, alpha, raw):
    heights = tuple(v.astype("f8") for v in (old[:-1,:-1],old[:-1,1:],old[1:,:-1],old[1:,1:]))
    positive = np.logical_and.reduce((alpha[:-1,:-1]==255,alpha[:-1,1:]==255,
                                        alpha[1:,:-1]==255,alpha[1:,1:]==255))
    elig = np.minimum.reduce(heights)>=38
    visible = np.zeros((NUM,NUM), dtype=bool)
    for y in range(4):
        for x in range(4):
            prev = triangle(heights,x/3,y/3)
            true = raw[y:y+NUM*3:3,x:x+NUM*3:3]
            w = np.clip((np.minimum(true,prev)-38)/52,0,1)
            visible |= np.abs(true-prev)*w*w*(3-2*w)>1.5
    gates = positive & elig & visible
    gates[[0,-1],:]=False
    gates[:,[0,-1]]=False
    return gates


def draw_list(chosen):
    extended = np.pad(chosen,1)
    faces = []
    joins = 0

    def ij(x,z):
        return z*SIDE+x

    def quad(x,z,k):
        a,b,c,d=ij(x,z),ij(x+k,z),ij(x,z+k),ij(x+k,z+k)
        faces.extend([a,b,d,a,d,c])

    for y in range(NUM):
        for x in range(NUM):
            i,j=x*3,y*3
            if chosen[y,x]:
                for dy in range(3):
                    for dx in range(3):
                        quad(i+dx,j+dy,1)
                continue
            ns=(extended[y,x+1],extended[y+1,x+2],extended[y+2,x+1],extended[y+1,x])
            if not any(ns):
                quad(i,j,3)
                continue
            joins+=1
            # A boundary midpoint belongs to its fixed cardinal side, so it
            # is emitted iff that neighboring cell has three actual edges.
            edge=[[(i+t,j) for t in range(3)],[(i+3,j+t) for t in range(3)],
                  [(i+3-t,j+3) for t in range(3)],[(i,j+3-t) for t in range(3)]]
            rim=[ij(*p) for candidate,k in zip(edge,ns) for p in (candidate if k else candidate[:1])]
            for a,b in zip(rim,rim[1:]+rim[:1]):
                faces.extend([ij(i+1,j+1),a,b])
    return np.asarray(faces,dtype="<u4"),joins


def verify_edges(indices):
    xyz=indices.reshape((-1,3)).astype("i8")
    x,y=xyz%SIDE,xyz//SIDE
    area=(x[:,1]-x[:,0])*(y[:,2]-y[:,0])-(x[:,2]-x[:,0])*(y[:,1]-y[:,0])
    check(np.all(area>0) and int(area.sum())==2*(SIDE-1)**2,"Overlap, reversal, or missing area")
    a=xyz.ravel(); b=xyz[:,[1,2,0]].ravel()
    edges,uses=np.unique(np.minimum(a,b)*SIDE**2+np.maximum(a,b),return_counts=True)
    p,q=edges//SIDE**2,edges%SIDE**2
    equal_outer=np.zeros(edges.size,dtype=bool)
    for m in (0,SIDE-1):
        equal_outer |= ((p%SIDE==m)&(q%SIDE==m))|((p//SIDE==m)&(q//SIDE==m))
    check(np.all(uses[equal_outer]==1) and np.all(uses[~equal_outer]==2),"Internal open edge or T-junction")
    return int(np.count_nonzero(~equal_outer))


def data(old,raw,chosen):
    g=np.arange(SIDE)
    k=np.minimum(g//3,NUM-1)
    u=(g//3)+(g%3)/3-k
    h=tuple(old[np.ix_(k+y,k+x)].astype("f8") for y,x in ((0,0),(0,1),(1,0),(1,1)))
    u,v=u[None,:],u[:,None]
    prior=triangle(h,u,v)
    sites=np.pad(chosen,1)
    y,x=np.meshgrid(g//3,g//3,indexing="ij")
    vx,vz=g[None,:]%3==0,g[:,None]%3==0
    allowed = sites[y+1,x+1] & (~vx|sites[y+1,x]) & (~vz|sites[y,x+1]) & ~(vx&vz)
    t=np.where(allowed,np.clip((np.minimum(raw,prior)-38)/52,0,1),0)
    extra=(raw-prior)*t*t*(3-2*t)
    fix=(u*(1-u)+v*(1-v))*SPACING*SPACING/(2*6_371_000)
    tcoast=tuple(np.clip((v+1)/2,0,1) for v in h)
    coast=np.where(extra!=0,1,triangle(tuple(t*t*(3-2*t) for t in tcoast),u,v))
    values=np.stack((prior+extra,np.where(extra==0,triangle(tuple(np.maximum(v,0) for v in h),u,v)-fix,
                                          prior+extra),coast,np.zeros_like(coast)),axis=-1).astype("<f4")
    changed=values[...,0]!=prior.astype("<f4")
    check(np.all(~changed|allowed) and np.array_equal(values[::3,::3,0],old),"Changed original or unadmitted vertex")
    return values,int(changed.sum()),float(np.abs(extra).max())


def emit_exact_geometry(destination, vertices, indices, digest):
    """Write the exact independently matched GPU-upload bytes to a new private file."""
    root=Path(os.path.abspath(destination.parent))
    check(root.resolve(strict=True)==root and root.is_dir(),"Choose an existing, non-symlink private directory")
    check(destination.name not in ("", ".", ".."),"Choose a new file in that directory")
    # x=open-exclusive does not follow a symlink or change an existing user's file.
    path=root/destination.name
    try:
        with open(path,"x+b",opener=lambda name,flags: os.open(name,flags,0o600)) as out:
            out.write(vertices)
            out.write(indices)
            out.seek(0)
            check(sha(out.read())==digest,"Written geometry failed its exact raster-input digest")
    except FileExistsError:
        raise SystemExit("Refusing to replace an existing file or symlink") from None
    return len(vertices)+len(indices)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ("binary","plan","world","tfpair"):
        p.add_argument(name,type=Path)
    p.add_argument("--photo",type=Path,help="optional exact same-source land raster; compare independent and joint factors")
    p.add_argument("--emit-comparison-geometry",type=Path,
                   help="optional NEW private file, raw Float32x4 sites then UInt32 triangles, after exact native admission")
    a=p.parse_args()
    corpus=a.tfpair.read_bytes()
    check(sha(corpus)==ORIGINAL and corpus[:8]==b"TFPAIR1\0","Unexpected private paired capsule")
    offset=12+struct.unpack_from("<I",corpus,8)[0]
    old=np.frombuffer(corpus,dtype="<f4",count=257**2,offset=offset).reshape(257,257)
    alpha=np.frombuffer(corpus,dtype="u1",count=257**2*4,offset=offset+old.nbytes).reshape(257,257,4)[...,3]
    raw,tile=terrain(a.world)
    check(np.array_equal(raw[::3,::3],old),"Independent source failed to reproduce all original knots")
    chosen=selected(old,alpha,raw)
    mesh,changed,morph=data(old,raw,chosen)
    index,joined=draw_list(chosen)
    no_gaps=verify_edges(index)
    vertices,indices=mesh.tobytes(),index.tobytes()
    digest=sha(vertices+indices)
    with tempfile.TemporaryDirectory() as temp:
        out=Path(temp)
        opt=("--terrain-fine-geometry","local-z11")
        paths=[p.resolve() for p in (a.binary,a.plan,a.world)]
        baseline=native(*paths[:2],"ridge-light",paths[2],out/"base")
        treat=native(*paths[:2],"ridge-light",paths[2],out/"on",*opt)
        witness=treat.pop("fineTerrain",None)
        check(witness and baseline==treat and baseline["rendered"] is False,"Changed another frozen input")
        expected=dict(sourceTileSHA256=tile,sourceHeightSHA256=sha(raw.tobytes()),renderedGeometrySHA256=digest,
                      sampleGrid=SIDE,unchangedCoarseKnots=257**2,refinedCells=int(chosen.sum()),
                      stitchedCells=joined,changedSamples=changed,triangles=int(index.size//3),
                      supportedExtentChanged=False,imageryChanged=False,waterMaskChanged=False)
        for k,v in expected.items():
            check(witness.get(k)==v,f"{k} expected {v}, native {witness.get(k)}")
        check(abs(witness["maximumLiftOrCutMetres"]-morph)<1e-10,"Different measured displacements")
        daylight=("--source-daylight-sky","original-browser")
        source_base=native(*paths[:2],"ridge-light",paths[2],out/"source-base",*daylight)
        source_fine=native(*paths[:2],"ridge-light",paths[2],out/"source-refined",*opt,*daylight)
        check(source_fine.pop("fineTerrain",None)==witness and source_base==source_fine and
              source_base.pop("sourceDaylightSky",False) is True and baseline.pop("sourceDaylightSky",True) is False and
              source_base==baseline,"Source-fidelity ridge staging changed independent inputs")
        baseline["sourceDaylightSky"]=False
        native(*paths[:2],"inlet-shore",paths[2],out/"wrong-shot",*opt,fail=True)
        native(*paths[:2],"ridge-light",paths[2],out/"mix",*opt,"--terrain-land-light","original-browser",fail=True)
        if a.photo:
            photo=("--terrain-photo-raster",str(a.photo.resolve()))
            single=native(*paths[:2],"ridge-light",paths[2],out/"photo",*photo)
            combined=native(*paths[:2],"ridge-light",paths[2],out/"combined",*opt,*photo)
            color=single.pop("photo",None)
            check(color and color.get("width")==2048 and color.get("height")==2048 and
                  color.get("mipSHA256")=="17c0f4b8a3f64e3b456c6d3897d703ec87258ec1488af1d4caf3489df81c2ed4",
                  "Wrong independent approved color-only input")
            check(combined.pop("photo",None)==color and combined.pop("fineTerrain",None)==witness and
                  baseline==single==combined, "Combined geometry/color changed another input or either factor")
            native(*paths[:2],"ridge-light",paths[2],out/"wrong-extra",*opt,*photo,"--terrain-normals","original-browser",fail=True)
            native(*paths[:2],"ridge-light",paths[2],out/"wrong-mix",*opt,*photo,*daylight,fail=True)
            native(*paths[:2],"ridge-light",paths[2],out/"wrong-photo",*opt,"--terrain-photo-raster",str(out/"absent"),fail=True)
    export={}
    if a.emit_comparison_geometry:
        export=dict(comparisonGeometrySHA256=digest,
                    comparisonGeometryBytes=emit_exact_geometry(a.emit_comparison_geometry,vertices,indices,digest))
    print(json.dumps(dict(rendered=False, **export, photoCombinationChecked=bool(a.photo), originalKnots=257**2,refinedCells=int(chosen.sum()),stitchedCells=joined,
                          emptyInternalEdges=0,validatedInteriorEdges=no_gaps,triangles=int(index.size//3),
                          changedSamples=changed,maximumLiftOrCutMetres=morph)))
if __name__=="__main__":
    main()
