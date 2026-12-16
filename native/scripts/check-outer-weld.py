#!/usr/bin/env python3
"""Measure only the in-frustum input albedo jump at the true six-tile weld."""
import argparse
import json
from pathlib import Path
import re
import runpy
import struct
import subprocess
import tempfile

import numpy as np

HERE=Path(__file__).resolve().parent
C=runpy.run_path(str(HERE/"compare-scenery.py"))
N=C["N"]
RING="bc29eeb422b5dcbaeba8b790cc65e02339fe7125d087d5e7ccc16f149b5b1df5"


def linear(c):
    c=c/255.
    return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)


def sample(data,xz,start,cell,offset):
    uv=np.clip((xz-start)/cell+offset,[0,0],[data.shape[1]-1,data.shape[0]-1])
    j,k=np.floor(uv).astype(int).T;u,v=(uv-np.c_[j,k]).T
    l=np.minimum(data.shape[1]-1,j+1);n=np.minimum(data.shape[0]-1,k+1)
    if data.ndim==3:
        u=u[:,None];v=v[:,None]
    return (data[k,j]*(1-u)+data[k,l]*u)*(1-v)+(data[n,j]*(1-u)+data[n,l]*u)*v


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    for kind in ("app","plan","world","outer","capsule"):
        parser.add_argument(kind,type=Path)
    a=parser.parse_args()
    source=(HERE.parent/"Sources/TailfinMetal/SceneryOuterRing.swift").read_text()
    body=re.search(r"    float measuredOuterSeamWeight\(.*?^    \}",source,re.M|re.S)[0]
    assert "sceneryOuterKnown(uv,flags,s.cellTag)" in source and "s.cellTag==1u && observedWater==0.f && s.coastal.x>=38.f" in source
    assert "if(exact.a>=.9999f) land=mix" in source and "oceanComposite(sea,sea.sky)" in source
    prior=N["standalone_file"](a.capsule,3_129_209);pair=N["capsule"](prior)
    blob=prior.read_bytes()
    i=12+struct.unpack_from("<I",blob,8)[0]+257**2*4
    fine=np.frombuffer(blob,"u1",257**2*4,i).reshape(257,257,4)
    manifest=a.outer/"terrain-outer.json"
    C["pin"](manifest,RING);m=json.loads(manifest.read_bytes())
    def exact(name,dims):
        index=m["payloads"][name]
        path=N["standalone_file"](a.outer/name,index["bytes"])
        C["pin"](path,index["sha256"])
        return np.frombuffer(path.read_bytes(),"u1").reshape(*dims)
    known=(exact("z10-class-unknown.u8",(512,768))==0).astype("f8")
    wet=(exact("z10-water.u8",(512,768))>0).astype("f8")
    coarse=linear(exact("z10-color.srgba8",(512,768,4))[...,:3])
    fine_color=linear(fine[...,:3])
    footprint,cell=(np.asarray(m["atlas"][k]) for k in ("texelAreaOriginMetres","texelSpacingMetres"))
    plan_file=N["standalone_file"](a.plan,24_576)
    case,_=C["plan"](plan_file.parent,{"plan":plan_file.name,"shot":"inlet-shore"})
    p=C["pose"]({**case["camera"],"fov":case["camera"]["verticalFOVDeg"]},case)
    diffs=[]
    f=np.linspace(-11000,11000,4097)
    for side in range(4):
        xz=np.column_stack([f,np.full_like(f,[-11000,11000][side%2])])
        if side>=2:
            xz=xz[:,::-1]
        h=sample(pair.height.astype("f8"),xz,-11000,85.9375,0)
        # Conservative four-tap known/dry gates before applying photo contrast
        # at the seam. Frustum eligibility is not visible-layer labeling.
        good=(sample(known,xz,footprint,cell,-.5)>.999999)&(sample(wet,xz,footprint,cell,-.5)<.000001)
        good &= (sample(fine[...,3].astype("f8"),xz,-11000,85.9375,0)>=254.999)&(h>=38)
        q=p.project_components(np.c_[xz[:,0],h-((xz[:,0]-p.eye[0])**2+(xz[:,1]-p.eye[2])**2)/12742000,xz[:,1]])
        good &= (q[:,2]>.08)&(np.abs(q[:,0])<=q[:,2])&(np.abs(q[:,1])<=q[:,2])
        rgb0=sample(coarse,xz,footprint,cell,-.5);rgb1=sample(fine_color,xz,-11000,85.9375,0)
        diffs.extend(np.linalg.norm(rgb0-rgb1,axis=1)[good])
    assert len(diffs)==990
    quantiles=np.quantile(diffs,[.5,.95,1.])
    assert 0.025<quantiles[1]<.045 and quantiles[2]>.1
    with tempfile.TemporaryDirectory(prefix="tailfin-outer-weld-") as t:
        tmp=Path(t);cpp=tmp/"weld.cpp";program=tmp/"weld"
        cpp.write_text("""
#include <algorithm>
#include <iostream>
#include <iomanip>
float smoothstep(float low,float high,float v) {
   auto t=std::clamp((v-low)/(high-low),0.f,1.f);return t*t*(3.f-2.f*t);
}
"""+body+"""
int main(){float u;std::cout<<std::setprecision(10);
 while(std::cin>>u)std::cout<<measuredOuterSeamWeight(u)<<'\\n';}
""")
        subprocess.run(["c++","-std=c++20","-O2",cpp,"-o",program],check=True)
        d=np.linspace(-2,514,4113)
        control=np.clip(d/512,0,1)
        want=1-control**2*(3-2*control)
        proc=subprocess.run([program],input="\n".join(map(str,d)),text=True,capture_output=True,check=True)
        got=np.fromstring(proc.stdout,sep="\n")
        assert np.max(np.abs(want-got))<4.5e-7 and got[0]==1 and got[-1]==0
        assert np.all(np.diff(got)<2e-7)
        result=tmp/"must-not-exist"
        def cli(*args,ok=True,shot="inlet-shore"):
            p=subprocess.run([a.app,"--check-scenery-once",a.plan,shot,a.world,result,*args],capture_output=True,text=True)
            assert (p.returncode==0)==ok and not result.exists(),p.stderr
            return json.loads(p.stdout) if ok else None
        ring=["--terrain-outer",str(a.outer)];seam=["--terrain-outer-seam","measured-albedo"]
        base=cli(*ring);candidate=cli(*ring,*seam)
        proof=candidate.pop("terrainOuterSeam")
        assert candidate==base and base["rendered"] is False
        assert proof=={"transform":"measured-albedo","scope":"known-elevated-dry-outer-weld-only","widthMetres":512,
                       "fineRGBASHA256":N["COLOR"],"exteriorManifestSHA256":RING,"geometryOrCoverageChanged":False}
        cli(*seam,ok=False)
        cli(*ring,*seam,shot="ridge-light",ok=False)
        cli(*ring,*seam,"--source-daylight-sky","original-browser",ok=False)
    print(json.dumps(dict(rendered=False,weldSightlines=len(diffs),p50=float(quantiles[0]),
        p95=float(quantiles[1]),peak=float(quantiles[2]),sourceAlbedoJumpAtKnownRimAfter=0,
        unchangedGeometryAndWater=True,negativeAdmissions=3,evaluatedProfileRows=len(d))))


if __name__=="__main__":
    main()
