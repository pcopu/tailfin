#!/usr/bin/env python3
"""Verify the literal finite Metal shore sampler and exact authorized local mask admission."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile

import numpy as np

SHA="b3e055442457b1bfc7bf4fdda25380562b80344ea82c1e835c27f1e1b2f56a9c"


def check(ok,msg):
    if not ok: raise SystemExit(msg)


CPP=r"""
#include <cmath>
#include <cstdint>
#include <iostream>
#include <fstream>
#include <vector>
#include <concepts>
#include <iomanip>
using uint=unsigned;
struct uint2;
struct Yes { bool x,y; };
bool any(Yes p){return p.x||p.y;}
struct float2 {
  float x,y;
  float2(float a=0):x(a),y(a){} float2(float a,float b):x(a),y(b){}
  explicit float2(uint2);
};
struct uint2 {
  uint x,y;
  uint2(uint a,uint b):x(a),y(b){}
  explicit uint2(float2 a):x(uint(a.x)),y(uint(a.y)){}
};
float2::float2(uint2 a):x(a.x),y(a.y){}
float2 operator+(float2 a,float2 b){return {a.x+b.x,a.y+b.y};}
float2 operator-(float2 a,float2 b){return {a.x-b.x,a.y-b.y};}
float2 operator*(float2 a,float2 b){return {a.x*b.x,a.y*b.y};}
float2 operator/(float2 a,float b){return {a.x/b,a.y/b};}
Yes operator<(float2 a,float b){return {a.x<b,a.y<b};}
Yes operator>(float2 a,float b){return {a.x>b,a.y>b};}
float2 floor(float2 a){return {std::floor(a.x),std::floor(a.y)};}
float min(float a,float b){return std::fmin(a,b);}
float2 min(float2 a,float2 b){return {min(a.x,b.x),min(a.y,b.y)};}
float2 clamp(float2 a,float2 b,float2 c){return {std::fmax(b.x,min(a.x,c.x)),std::fmax(b.y,min(a.y,c.y))};}
float mix(float a,float b,float t){return a+(b-a)*t;}
struct float4 {
  float2 xy;
  float z,w;
};
enum class access {read};
template<class T,access mode> struct texture2d {
  const unsigned char* data;
  unsigned get_width()const {return 1024;}
  unsigned get_height()const {return 1024;}
  struct Texel {float2 rg;};
  Texel read(uint2 q)const {
    if(q.x>=1024||q.y>=1024)std::abort();
    auto p=data+2*(q.y*1024+q.x);
    return {{float(p[0])/255.f,float(p[1])/255.f}};
  }
};
"""
END=r"""
int main(int argc,char** argv) {
  if(argc!=2)return 2;
  std::ifstream in(argv[1],std::ios::binary);
  std::vector<unsigned char> pixels(2097152);
  if(!in.read(reinterpret_cast<char*>(pixels.data()),pixels.size())) return 2;
  const texture2d<float,access::read> tex{pixels.data()};
  float x,z;std::cout<<std::setprecision(9);
  while(std::cin>>x>>z) std::cout<<admittedFineShore(float2(x,z),float4{float2(-11000),85.9375f,257.f},tex)<<'\n';
}
"""


def probe(mask,data,folder):
    text=(Path(__file__).parent.parent/"Sources/TailfinMetal/PairedShoreRaster.swift").read_text()
    code=re.search(r'static let arithmetic="""\n(.*?)\n    """',text,re.S)
    check(code is not None,"Changed production shader marker")
    c=folder/"mask.cpp"; c.write_text(CPP+code[1]+END)
    exe=folder/"literal-shore"
    subprocess.run([os.getenv("CXX","c++"),"-O2","-ffp-contract=off","-std=c++20",str(c),"-o",str(exe)],check=True)
    rng=np.random.default_rng(772)
    # Grid-aligned edges, actual class-transition interpolation and interior controls.
    xy=rng.uniform(-11012,11012,(18000,2)).astype("f4")
    boundary=np.asarray([(x,z) for x in (-11001,-11000,-10999,10999,11000,11001)
                        for z in (-11001,-11000,-10250,0,7000,10999,11000,11001)],dtype="f4")
    pixels=np.argwhere((data[:,:,0]>0)&(data[:,:,0]<255))
    ok=rng.choice(len(pixels),min(8000,len(pixels)),replace=False)
    diag=((pixels[ok,::-1]+rng.uniform(.1,.9,(len(ok),2)))*22000/1024-11000).astype("f4")
    xy=np.vstack((xy,boundary,diag))
    args="\n".join(" ".join(format(float(v),".9g") for v in at) for at in xy)+"\n"
    raw=subprocess.check_output([exe,mask],input=args,text=True)
    actual=np.fromstring(raw,sep=" ")
    expected=[]
    for at in xy:
        x,y=((at+np.float32(11000))/np.float32(22000)).tolist()
        if min(x,y)<0 or max(x,y)>1:
            expected.append(-1);continue
        x,y=np.clip((x*1024-.5,y*1024-.5),0,1023)
        i,j=int(x),int(y);u,v=x-i,y-j
        a,b,c,d=(data[k,l] for k,l in ((j,i),(j,min(i+1,1023)),(min(j+1,1023),i),(min(j+1,1023),min(i+1,1023))))
        if min(a[1],b[1],c[1],d[1])!=255:
            expected.append(-1);continue
        expected.append(((1-v)*((1-u)*a[0]+u*b[0])+v*((1-u)*c[0]+u*d[0]))/255)
    check(len(actual)==len(expected) and np.array_equal(actual<0,np.array(expected)<0),"Unknown and boundary handling differ")
    error=float(np.max(np.abs(actual-expected)))
    check(error<.00015,"Actual Metal arithmetic diverged from independent bilinear rule")
    return dict(samples=len(actual),refusedUnknownOrOutside=int(np.count_nonzero(actual<0)),
                interpolatedKnown=int(np.count_nonzero((actual>0)&(actual<1))),maxAbsInterpolationError=error)


def admission(a,tmp):
    root=a.raster.resolve()
    result=tmp/"must-not-exist"
    def run(shot,*opts,passes=True):
        args=[a.binary.resolve(),"--check-scenery-once",a.plan.resolve(),shot,a.world.resolve(),result,*opts]
        out=subprocess.run(args,capture_output=True,text=True)
        check((out.returncode==0)==passes and not result.exists(),"Unexpected live/dry admission "+out.stderr)
        return json.loads(out.stdout) if passes else None
    base=run("inlet-shore")
    on=run("inlet-shore","--terrain-shore-mask",root)
    real=on.pop("shoreRaster",None)
    check(real and real["descriptor"]["maskSHA256"]==SHA and real["known"]==968367 and real["unknown"]==80209
          and real["positiveWater"]==736237 and base==on and base["rendered"] is False,"Wrong physical treatment")
    rejects=0
    run("ridge-light","--terrain-shore-mask",root,passes=False);rejects+=1
    run("inlet-shore","--terrain-shore-mask",root,"--terrain-normals","original-browser",passes=False);rejects+=1
    for name,variant in (("altered bytes",1),("short raster",2),("alias",3),("bad descriptor",4)):
        dest=tmp/(str(variant)+"-invalid");dest.mkdir()
        shutil.copyfile(root/"terrain-shore.json",dest/"terrain-shore.json")
        source=root/"terrain-shore.rg8"
        if variant==3: (dest/source.name).symlink_to(source)
        else:
            pixels=bytearray(source.read_bytes())
            if variant==1:pixels[3]^=1
            if variant==2:pixels.pop()
            (dest/source.name).write_bytes(pixels)
            if variant==4:
                p=dest/"terrain-shore.json"
                d=json.loads(p.read_text());d["scope"]="unmatched";p.write_text(json.dumps(d))
        run("inlet-shore","--terrain-shore-mask",dest,passes=False);rejects+=1
    return rejects


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("binary","plan","world","raster"):p.add_argument(n,type=Path)
    a=p.parse_args()
    mask=a.raster.resolve()/"terrain-shore.rg8"
    raw=mask.read_bytes()
    check(hashlib.sha256(raw).hexdigest()==SHA,"Wrong authorized input")
    with tempfile.TemporaryDirectory() as t:
        d=Path(t)
        stats=probe(mask,np.frombuffer(raw,dtype="u1").reshape((1024,1024,2)),d)
        print(json.dumps(dict(**stats,negativeAdmissionCases=admission(a,d),noRender=True)))
