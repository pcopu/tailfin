#!/usr/bin/env python3
"""Compile stripped MSL expressions with Clang's portable vector semantics.
Not an Apple MSL compile: Metal resource methods and attributes are shims.
"""
from pathlib import Path
import re
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = root / "Sources/TailfinMetal"
modules = ["CloudFieldMetal", "CloudCacheMetal", "CloudMoistureMetal", "CloudRawMetal",
           "CloudTemporalMetal", "CloudCompositeMetal", "SceneDistanceMetal"]
metal = "\n".join((source / (s + ".swift")).read_text().split('"""')[1] for s in modules)
metal = re.sub(r"\s*\[\[[^\]]+\]\]", "", metal)
metal = re.sub(r"\bkernel\s+", "", metal)
metal = re.sub(r"\b(constant|thread)\s+", "", metal)
metal = re.sub(r"\b(float[234]|uint[23])\(", r"make_\1(", metal)
metal = metal.replace("constexpr float2 taps[]={{12,16},{36,32},{84,58}};",
                      "const float2 taps[]={make_float2(12,16),make_float2(36,32),make_float2(84,58)};")
shim = r"""
#include <algorithm>
#include <cmath>
#include <cstdint>
using uint=unsigned;
using float2=float __attribute__((ext_vector_type(2)));
using float3=float __attribute__((ext_vector_type(3)));
using float4=float __attribute__((ext_vector_type(4)));
using uint2=uint __attribute__((ext_vector_type(2)));
using uint3=uint __attribute__((ext_vector_type(3)));
float2 make_float2(float a,float b){return {a,b};}
float2 make_float2(float a){return {a,a};}
float2 make_float2(uint2 a){return {(float)a.x,(float)a.y};}
float3 make_float3(float a,float b,float c){return {a,b,c};}
float3 make_float3(float a){return {a,a,a};}
float3 make_float3(float2 a,float b){return {a.x,a.y,b};}
float3 make_float3(uint3 a){return {(float)a.x,(float)a.y,(float)a.z};}
float4 make_float4(float a,float b,float c,float d){return {a,b,c,d};}
float4 make_float4(float a){return {a,a,a,a};}
float4 make_float4(float3 a,float b){return {a.x,a.y,a.z,b};}
uint2 make_uint2(uint a,uint b){return {a,b};}
uint3 make_uint3(uint a,uint b,uint c){return {a,b,c};}
struct float4x4 {};
float4 operator*(float4x4,float4 a){return a;}
using std::min;using std::max;using std::sin;using std::cos;using std::pow;using std::log2;
using std::abs;using std::sqrt;using std::exp;using std::floor;
template<typename V> V swizzleUnary(V a,float(*f)(float)){
    V r={}; for(uint i=0;i<__builtin_vectorelements(a);++i)r[i]=f(a[i]);return r;
}
float4 max(float4 a,float4 b){ return {max(a.x,b.x),max(a.y,b.y),max(a.z,b.z),max(a.w,b.w)}; }
float3 max(float3 a,float3 b){ return {max(a.x,b.x),max(a.y,b.y),max(a.z,b.z)}; }
float2 min(float2 a,float2 b){ return {min(a.x,b.x),min(a.y,b.y)}; }
float clamp(float x,float a,float b){return std::clamp(x,a,b);}
template<typename V> V mix(V a,V b,V t){return a+(b-a)*t;}
float smoothstep(float a,float b,float x){const float t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t);}
float dot(float2 a,float2 b){return a.x*b.x+a.y*b.y;}
float dot(float3 a,float3 b){return a.x*b.x+a.y*b.y+a.z*b.z;}
float dot(float4 a,float4 b){return a.x*b.x+a.y*b.y+a.z*b.z+a.w*b.w;}
float length(float2 a){return sqrt(dot(a,a));}
float3 normalize(float3 q){return q/sqrt(dot(q,q));}
float fract(float a){return a-floor(a);}
float4 fract(float4 a){return {fract(a.x),fract(a.y),fract(a.z),fract(a.w)};}
float2 floor(float2 a){return {floor(a.x),floor(a.y)};}
float3 abs(float3 a){return {abs(a.x),abs(a.y),abs(a.z)};}
float3 sqrt(float3 a){return {sqrt(a.x),sqrt(a.y),sqrt(a.z)};}
float3 exp(float3 a){return {exp(a.x),exp(a.y),exp(a.z)};}
float4 exp(float4 a){return {exp(a.x),exp(a.y),exp(a.z),exp(a.w)};}
template<typename T> bool any(T a){bool r=false;for(uint i=0;i<__builtin_vectorelements(a);++i)r|=a[i]!=0;return r;}
template<typename T> bool all(T a){bool r=true;for(uint i=0;i<__builtin_vectorelements(a);++i)r&=a[i]!=0;return r;}
enum class coord { normalized }; enum class address { repeat,clamp_to_edge }; enum class filter { linear,nearest };
enum class access { sample,read,write };
struct sampler { constexpr sampler(coord,address,filter) {} };
float level(float f){return f;}
template<typename T,access A> struct texture2d {
    uint get_width(){return 8;} uint get_height(){return 8;}
    float4 sample(sampler,float2,float){return {0,0,0,1};}
    float4 read(uint2){return {0,0,0,1};}
    void write(float4,uint2){}
};
template<typename T,access A> struct depth2d {
    float sample(sampler,float2,float){return 0.0f;}
};
template<typename T,access A> struct texture3d {
    uint get_width(){return 8;} uint get_height(){return 8;} uint get_depth(){return 4;}
    float4 sample(sampler,float3,float){return {0,0,0,1};}
    float4 read(uint3){static_assert(A==access::read, "cloud field must be readable");return {0,0,0,1};}
    void write(float4,uint3){}
};
"""
# Avoid relying on unsupported GCC in Linux environments.
with tempfile.TemporaryDirectory(prefix="tailfin-metal-types-") as temp:
    p = Path(temp) / "stages.cc"
    p.write_text(shim + metal)
    subprocess.run(["clang++","-std=c++17","-Werror","-fsyntax-only",str(p)],check=True)
print("Portable Clang type-checked all seven graphics stages (not Apple MSL).")

def names_metal(module, name):
    body = re.search(fr"struct {name}\s*\{{([^}}]+)\}}", (source / (module + ".swift")).read_text()).group(1)
    body = re.sub(r"//[^\n]*", "", body)
    return [(v.strip(), kind) for kind,group in re.findall(r"(float4x4|float4)\s+([^;]+);",body) for v in group.split(",")]

def names_swift(name):
    body = re.search(fr"struct {name}\s*\{{([^}}]+)\}}", (source / "CloudPipelineSmoke.swift").read_text()).group(1)
    kinds = {"SIMD4<Float>":"float4","simd_float4x4":"float4x4"}
    return [(v.strip(), kinds[kind]) for group,kind in re.findall(r"var ([^:\n]+):(SIMD4<Float>|simd_float4x4)",body) for v in group.split(",")]

assert names_metal("CloudRawMetal","TailfinRawUniforms")==names_swift("RawUniforms")
assert names_metal("CloudTemporalMetal","TailfinResolveInputs")==names_swift("ResolveUniforms")
print("Both raw/resolve Metal uniform layouts match Swift field names, sequence and scalar widths.")
