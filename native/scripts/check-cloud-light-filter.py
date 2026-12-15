#!/usr/bin/env python3
"""Execute the exact bake-light Metal math through a portable Float32 shim."""
import math
from pathlib import Path
import re
import struct
import subprocess
import tempfile

PIN = "522c6550e0181cd64bef41434d4a724f6037a105"
ROOT = Path(__file__).resolve().parents[2]
upstream = subprocess.check_output(
    ["git", "show", PIN + ":src/atmosphere/cloud-volume.ts"], cwd=ROOT, text=True)
for expression in (
    "Loop(18", "i.lessThan(11)", "step.mulAssign(1.262)", "float(180)", "float(84)",
    "float(0.47), float(0.5)", "tau.mul(-0.66)", "tau.mul(-0.103)",
    "upTau.mul(-0.076)", "tau.mul(-0.022)", "texture3DLevel(field",
):
    assert expression in upstream, expression
shader = (ROOT / "native/Sources/TailfinMetal/CloudCacheMetal.swift").read_text().split('"""')[1]
shader = re.sub(r"kernel void tailfinBakeCloudField.*?(?=// Keep interpolation)", "", shader, flags=re.S)
shader = re.sub(r"\[\[[^\]]+\]\]", "", shader).replace("kernel ", "").replace("constant ", "const ")
shader = re.sub(r"\b(float3|float4|uint3)\(", r"make_\1(", shader)

SHIM = r"""
#include <cmath>
#include <cstdio>
#include <algorithm>
#include <vector>
using std::clamp; using std::floor; using std::max; using std::abs;
using uint=unsigned;
using uint3=uint __attribute__((ext_vector_type(3)));
using float2=float __attribute__((ext_vector_type(2)));
using float3=float __attribute__((ext_vector_type(3)));
using float4=float __attribute__((ext_vector_type(4)));
float3 make_float3(uint3 a){return {float(a.x),float(a.y),float(a.z)};}
float3 make_float3(float a,float b,float c){return {a,b,c};}
float3 make_float3(float2 a,float b){return {a.x,a.y,b};}
float4 make_float4(float a,float b,float c,float d){return {a,b,c,d};}
uint3 make_uint3(uint x,uint y,uint z){return {x,y,z};}
template<typename V> bool any(V v){return v.x||v.y||v.z;}
float mix(float a,float b,float t){return a+(b-a)*t;}
float smoothstep(float a,float b,float x){float t=clamp((x-a)/(b-a),0.f,1.f);return t*t*(3-2*t);}
float4 exp(float4 v){return {std::exp(v.x),std::exp(v.y),std::exp(v.z),std::exp(v.w)};}
enum class access { read,write };
template<typename T,access A> struct texture3d {
 uint s,d; const unsigned char *bytes; float *dest;
 uint get_width(){return s;} uint get_height(){return s;} uint get_depth(){return d;}
 float4 read(uint3 p){return {0,0,0,float(bytes[(p.z*s+p.y)*s+p.x])/255.f};}
 void write(float4 v,uint3 p){for(int i=0;i<4;i++)dest[4*((p.z*s+p.y)*s+p.x)+i]=v[i];}
};
"""
MAIN = r"""
int main() {
 for(uint mode=0;mode<4;mode++){
  constexpr uint s=16,d=8; std::vector<unsigned char> b(s*s*d); std::vector<float> out(4*s*s*d);
  if(fread(b.data(),1,b.size(),stdin)!=b.size()) return 1;
  TailfinCascade c={{0,0,2560,0},{s,d,4300.f+mode*1000.f,.015f+mode*.009f},{.36f,.84f,-.4f,0}};
  texture3d<float,access::read> field{s,d,b.data(),nullptr};
  texture3d<float,access::write> light{s,d,nullptr,out.data()};
  for(uint z=0;z<d;z++)for(uint y=0;y<s;y++)for(uint x=0;x<s;x++)tailfinBakeCloudLight(field,light,c,make_uint3(x,y,z));
  if(fwrite(out.data(),sizeof(float),out.size(),stdout)!=out.size())return 2;
 }
}
"""
side, depth = 16, 8
samples = [[(x*31+y*17+z*89+mode*13)%256 if (x*5+y*9+z*3)%13 < mode+3 else 0
            for z in range(depth) for y in range(side) for x in range(side)] for mode in range(4)]
def clamp(v, lo, hi):
    return max(lo,min(v,hi))
def lerp(a,b,t):
    return a+(b-a)*t
def trilinear(values,p,quantize=False):
    def axis(v,n):
        q=clamp(v,0,1)*n-.5
        lo=math.floor(q)
        return clamp(lo,0,n-1),clamp(lo+1,0,n-1),q-lo
    x,X,tx=axis(p[0],side);y,Y,ty=axis(p[1],side);z,Z,tz=axis(p[2],depth)
    def val(i,j,k): return values[(k*side+j)*side+i]/255
    def layer(k): return lerp(lerp(val(x,y,k),val(X,y,k),tx),lerp(val(x,Y,k),val(X,Y,k),tx),ty)
    a=lerp(layer(z),layer(Z),tz)
    return round(a*255)/255 if quantize else a
def reference(values,mode,p,quantize=False):
    h=4300+mode*1000
    sigma=.015+mode*.009
    ds,distance,sun,sky=84,180,0,0
    for i in range(18):
        t=distance+ds*.5
        x,y,z=p[0]+.36*t/2560,p[1]-.4*t/2560,p[2]+.84*t/h
        q=clamp((max(abs(x-.5),abs(y-.5))-.47)/.03,0,1)
        sun+=trilinear(values,(x,y,z+t*t*.5/6371000/h),quantize)*ds*(1-q*q*(3-2*q))
        if i<11: sky+=trilinear(values,(p[0],p[1],p[2]+t/h),quantize)*ds
        distance+=ds
        ds*=1.262
    return [math.exp(-k*v*sigma) for k,v in ((.66,sun),(.103,sun),(.076,sky),(.022,sun))]
with tempfile.TemporaryDirectory(prefix="tailfin-light-filter-") as tmp:
    src, binary = Path(tmp)/"check.cc",Path(tmp)/"check"
    src.write_text(SHIM+shader+MAIN)
    subprocess.run(["clang++","-std=c++17","-O2","-ffp-contract=off",str(src),"-o",str(binary)],check=True)
    buf=subprocess.check_output([binary],input=b"".join(bytes(s) for s in samples))
actual=struct.unpack("<32768f",buf)
expected=[];simulated=[]
for mode,values in enumerate(samples):
    for z in range(depth):
        for y in range(side):
            for x in range(side):
                p=((x+.5)/side,(y+.5)/side,(z+.5)/depth)
                expected.extend(reference(values,mode,p))
                simulated.extend(reference(values,mode,p,True))
max_delta=max(abs(a-b) for a,b in zip(actual,expected))
max_codes=max(abs(round(a*255)-round(b*255)) for a,b in zip(actual,expected))
quantized_codes=max(abs(round(a*255)-round(b*255)) for a,b in zip(simulated,expected))
assert max_delta<2e-5 and max_codes<=1, (max_delta,max_codes)
print(f"{len(actual)} light-cache channels match Double within {max_delta:.8g} ({max_codes} UNORM codes).")
print(f"Deliberately quantized-alpha counterexample: {quantized_codes} codes. Not a measured Apple filter model.")
