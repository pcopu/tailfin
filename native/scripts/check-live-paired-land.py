#!/usr/bin/env python3
"""Execute emitted paired terrain sunlight over actual aligned samples, not pixels."""
import argparse
from pathlib import Path
import re
import runpy
import subprocess
import tempfile

import numpy as np

HERE=Path(__file__).resolve().parent
D=runpy.run_path(str(HERE/"check-paired-terrain-normal.py"))
SRC=HERE.parent/"Sources/TailfinMetal"


def run(base,old,spacing,origin):
    mode=r'\n(.*?)^    #define'
    fixed=re.search(r'static let source="""'+mode,(SRC/"PairedWaterSunMetal.swift").read_text(),re.M|re.S)[1]
    normal=re.search(r'static let source="""'+mode,(SRC/"PairedTerrainNormalMetal.swift").read_text(),re.M|re.S)[1]
    transition=re.search(r'static let shader="""\n(.*?)^    #undef',
                         (SRC/"LivePairedTerrainNormalMetal.swift").read_text(),re.M|re.S)[1]
    land=re.search(r'static let shader="""\n(.*?)^    """',
                   (SRC/"LivePairedLandLightingMetal.swift").read_text(),re.M|re.S)[1]
    shims=re.search(r'shims = r"""(.*?)"""',(HERE/"check-paired-terrain-normal.py").read_text(),re.S)[1]
    shader=(fixed+normal+transition+land).replace('device const float*','const float*').replace('sun.xz','float2(sun.x,sun.z)')
    shim_more=r"""
float2 operator*(float2 a,float b){return {a.x*b,a.y*b};}
float smoothstep(float a,float b,float x){
  const auto t=std::clamp((x-a)/(b-a),0.f,1.f);
  return t*t*(3.f-2.f*t);
}
"""
    runner=r"""
int main() {
  float f[4];
  if(!std::cin.read(reinterpret_cast<char*>(f),sizeof(f))) return 1;
  const auto n=uint(f[3]);const auto grid=float4{f[0],f[1],f[2],f[3],{f[0],f[1]}};
  std::vector<float> a(n*n),b(n*n),m(n*n);
  for(auto *x:{a.data(),b.data(),m.data()})
    if(!std::cin.read(reinterpret_cast<char*>(x),n*n*sizeof(float))) return 2;
  float fraction;
  if(!std::cin.read(reinterpret_cast<char*>(&fraction),sizeof(float))) return 3;
  float p[7];
  while(std::cin.read(reinterpret_cast<char*>(p),sizeof(p))){
    const float2 q={p[0],p[1]};const float3 sun={p[2],p[3],p[4]};
    const auto old=bool(p[5]),cur=bool(p[6]);
    const float y=livePairedHeight(q,grid,b.data(),a.data(),fraction);
    const float values[3]={livePairedTerrainSun(q,sun,grid,b.data(),a.data(),fraction),
      pairedWetTerrainSun(q,sun,grid,m.data()),livePairedLandWeight(y,old,cur,fraction)};
    std::cout.write(reinterpret_cast<const char*>(&values),sizeof(values));
  }
}
"""
    with tempfile.TemporaryDirectory(prefix="tailfin-live-land-") as tmp:
        tmp=Path(tmp);cc=tmp/"land.cpp";exe=tmp/"land"
        cc.write_text(shims+shim_more+shader+runner)
        subprocess.run(["c++","-std=c++20","-O2","-ffp-contract=off",cc,"-o",exe],check=True)
        pts=D["visits"](len(base),origin,spacing)[::3].astype("f4")
        rand=np.random.default_rng(5_226_550)
        e=np.radians(rand.uniform(-2,49,len(pts)));a=np.radians(rand.uniform(0,360,len(pts)))
        solar=np.column_stack((np.sin(a)*np.cos(e),np.sin(e),-np.cos(a)*np.cos(e))).astype("f4")
        dry=(rand.uniform(0,1,(len(pts),2))>.4).astype("f4")
        inputs=np.column_stack((pts,solar,dry)).astype("<f4")
        grid=np.array([*origin,spacing,len(base)],dtype="<f4")
        rows=0; max_transmission=0.; max_weight=0.; shadowed=0
        for f in np.array([0,.09375,.25,.5,.71875,.9375,1],dtype="<f4"):
            b=(old*(1-f)+base*f).astype("<f4")
            stdin=grid.tobytes()+old.tobytes()+base.tobytes()+b.tobytes()+f.tobytes()+inputs.tobytes()
            got=np.frombuffer(subprocess.check_output([exe],input=stdin),"<f4").reshape(-1,3)
            max_transmission=max(max_transmission,np.max(np.abs(got[:,0]-got[:,1])))
            # Independent triangle barycentric elevation at the ray centre.
            q=np.clip((pts-np.array(origin,dtype="f4"))/spacing,0,len(base)-1)
            i,j=np.minimum(np.floor(q),len(base)-2).astype(int).T
            u,v=(q-np.column_stack((i,j))).T
            h0,h1,h2,h3=b[j,i],b[j,i+1],b[j+1,i],b[j+1,i+1]
            h=np.where(u>=v,(1-u)*h0+(u-v)*h1+v*h3,(1-v)*h0+(v-u)*h2+u*h3)
            step=np.clip((h-38)/52,0,1)
            weight=step**2*(3-2*step)*((1-f)*dry[:,0]+f*dry[:,1])
            max_weight=max(max_weight,np.max(np.abs(got[:,2]-weight)))
            assert (got[:,2][h<37.999]==0).all()
            assert (got[:,2][(dry==0).all(axis=1)]==0).all()
            rows+=len(pts);shadowed+=int((got[:,0]<.75).sum())
        assert max_transmission<3e-5 and max_weight<3e-5 and shadowed>0
        return rows,shadowed,max_transmission,max_weight


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("capsule",type=Path)
    a=p.parse_args()
    c=runpy.run_path(str(HERE/"compare-lofoten-motion-v3.py"))["capsule"](a.capsule)
    base=c.height.astype("<f4")
    old=np.ascontiguousarray(base.T*.73+18,dtype="<f4") # explicitly synthetic aligned alternate
    rows,shadowed,x,y=run(base,old,85.9375,(-11000.,-11000.))
    print(f"{rows} live terrain receiver/control cases, {shadowed} strong portable shadows; "
          f"max sunlight {x:.6g}, elevated blend {y:.6g}. One exact held local DEM, one synthetic alternate; no GPU.")
