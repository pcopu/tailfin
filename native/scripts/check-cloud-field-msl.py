#!/usr/bin/env python3
"""Portable clang check of the generated MSL expression graph, not an Apple GPU test."""
from pathlib import Path
import json
import math
import re
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
shader = ROOT / "native/Sources/TailfinMetal/CloudFieldMetal.swift"
replay = ROOT / "native/.build/release/TailfinReplay"
generated = subprocess.check_output(["node", "native/scripts/emit-cloud-field.mjs"], cwd=ROOT)
assert generated == shader.read_bytes(), "Generated Swift shader wrapper changed"
packed = subprocess.check_output([replay, "--cloud-texture-bytes"])
expected = json.loads(subprocess.check_output([replay, "--cloud-field"]))
weather = json.loads(subprocess.check_output([replay, "--render-inputs"]))["styles"]
assert len(packed) == 4_849_664 and len(expected) == 1152
expression = re.sub(r"\bfloat([234])\(", r"make_float\1(", generated.decode().split('"""')[1])
shim = r"""
#include <cmath>
#include <cstdio>
#include <vector>
#include <algorithm>
using std::sin; using std::cos; using std::pow;
using std::min; using std::max;
using float2 = float __attribute__((ext_vector_type(2)));
using float3 = float __attribute__((ext_vector_type(3)));
using float4 = float __attribute__((ext_vector_type(4)));
float2 make_float2(float a,float b) { return {a,b}; }
float2 make_float2(float a) { return {a,a}; }
float3 make_float3(float a,float b,float c) { return {a,b,c}; }
float4 make_float4(float a,float b,float c,float d) { return {a,b,c,d}; }
float dot(float2 a,float2 b) { return a.x*b.x+a.y*b.y; }
float dot(float4 a,float4 b) { return a.x*b.x+a.y*b.y+a.z*b.z+a.w*b.w; }
float length(float2 a) { return std::sqrt(dot(a,a)); }
float clamp(float x,float a,float b) { return std::clamp(x,a,b); }
float mix(float a,float b,float t) { return a+(b-a)*t; }
float2 mix(float2 a,float2 b,float2 t) { return a+(b-a)*t; }
float smoothstep(float a,float b,float x) { float t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t); }
enum class coord { normalized }; enum class address { repeat }; enum class filter { linear };
enum class access { sample };
struct sampler { constexpr sampler(coord,address,filter) {} };
float level(float f) { return f; }
struct Axis { int a,b; float t; };
Axis axis(float v,int n) {
    float f=(v-floorf(v))*n-.5f;
    int a=int(floorf(f));
    return {(a+n)%n,(a+n+1)%n,f-a};
}
float4 vmix(float4 a,float4 b,float t) { return a+(b-a)*t; }
template <typename T,access A> struct texture3d {
    const unsigned char *p;
    float4 texel(int x,int y,int z) {
        const auto *q=p+4*((z*96+y)*96+x);
        return float4{float(q[0]),float(q[1]),float(q[2]),float(q[3])}/255.f;
    }
    float4 sample(sampler,float3 v,float) {
        auto x=axis(v.x,96),y=axis(v.y,96),z=axis(v.z,96);
        auto layer=[&](int k) { return vmix(vmix(texel(x.a,y.a,k),texel(x.b,y.a,k),x.t),
                                           vmix(texel(x.a,y.b,k),texel(x.b,y.b,k),x.t),y.t); };
        return vmix(layer(z.a),layer(z.b),z.t);
    }
};
template <typename T,access A> struct texture2d {
    const unsigned char *p;
    float4 texel(int x,int y) {
        const auto *q=p+4*(y*256+x);
        return float4{float(q[0]),float(q[1]),float(q[2]),float(q[3])}/255.f;
    }
    float4 sample(sampler,float2 v,float) {
        auto x=axis(v.x,256),y=axis(v.y,256);
        return vmix(vmix(texel(x.a,y.a),texel(x.b,y.a),x.t),vmix(texel(x.a,y.b),texel(x.b,y.b),x.t),y.t);
    }
};
"""
styles = ",".join("{" + ",".join(str(float(x))+"f" for x in v) + "}" for v in (weather[k] for k in ["sky-clear","clear-alpine","golden-cumulus","overcast-rain","thunderstorm","imc-storm"]))
main = r"""
int main() {
    std::vector<unsigned char> bytes(3801088);
    if(fread(bytes.data(),1,bytes.size(),stdin)!=bytes.size()) return 1;
    texture3d<float,access::sample> base{bytes.data()};
    texture2d<float,access::sample> weather{bytes.data()+3538944};
    const float styles[6][19]={ STYLES };
    for(auto &s:styles) for(int i=0;i<48;i++) {
        const float3 p={float(i*1919-34100),float(1700+i*937%14900),float(i*(-1711)+27800)};
        const CloudFieldUniforms u={{s[0],s[1],s[7],s[6]},
            {1000,-700,s[15],s[18]},{float(0.05+0.88*(i%13)/12),0,0,0}};
        const auto out=originalCloudField(p,u,base,weather);
        const float result[4] = {out.x,out.y,out.z,out.w};
        if(fwrite(result,sizeof(float),4,stdout)!=4) return 2;
    }
}
""".replace("STYLES", styles)
with tempfile.TemporaryDirectory(prefix="tailfin-cloud-field-") as tmp:
    source, executable = Path(tmp)/"field.cpp", Path(tmp)/"field"
    source.write_text(shim+expression+main)
    subprocess.run(["clang++","-std=c++17","-O2","-ffp-contract=off",str(source),"-o",str(executable)],check=True)
    data = subprocess.check_output([executable], input=packed[:3_801_088])
actual = struct.unpack("<1152f", data)
delta = max(abs(a-b) for a,b in zip(actual,expected))
assert all(math.isfinite(x) for x in actual) and delta < 5e-5, delta
print(f"{len(actual)} generated Metal-expression components checked by portable clang; max delta {delta:.8g}. Not Apple MSL/GPU.")

# Check both preprocessed fragment contracts without a Metal compiler.
render = (ROOT / "native/Sources/TailfinMetal/main.swift").read_text().split('private static let renderBody = """')[1].split('"""')[0]
shadows = (ROOT / "native/Sources/TailfinMetal/CloudSurfaceShadowMetal.swift").read_text()
disabled = shadows.split('static let disabled="""')[1].split('"""')[0]
for opt_in in (False, True):
    pre = ("#define TAILFIN_ORIGINAL_CLOUD_FIELD 1\n"+generated.decode().split('"""')[1]+"\n" if opt_in else "")+disabled+"\n"+render
    code = subprocess.check_output(["clang++", "-E", "-P", "-x", "c++", "-"],input=pre,text=True)
    assert "CLOUD_" not in code
    # Aircraft materials use these same slot numbers independently. Validate
    # each cloud-consuming fragment by name, not a whole-file token total.
    for fragment in ("skyFragment", "landscape"):
        inputs = code.split("fragment half4 " + fragment + "(", 1)[1].split("{", 1)[0]
        assert inputs.count("noise [[texture(0)]]") == inputs.count("[[texture(0)]]") == 1
        for slot, name in enumerate(("originalBase", "originalWeather", "rankTexture", "detailTexture"), 1):
            token = f"[[texture({slot})]]"
            assert inputs.count(token) == inputs.count(f"{name} {token}") == int(opt_in)
    assert code.count("originalCloudField(") == (2 if opt_in else 0)
    assert ("float billow=float(noise.sample(" in code) != opt_in
    assert ("tailfinMoisture(q," in code) == opt_in
    print("Preprocessed", "original" if opt_in else "development", "shader binding contract.")

cache = (ROOT / "native/Sources/TailfinMetal/CloudCacheMetal.swift").read_text().split('"""')[1]
assert cache.count("[[thread_position_in_grid]]") == 2
assert cache.count("access::write") == 2
assert "originalCloudField(tailfinVoxelPosition(tailfinVoxelCenter(i,c),c)" in cache
# Baking light reads eight texels explicitly. Clamp both indices at the edges;
# requiring a sampler here would silently reintroduce hardware UNORM filtering.
assert "texture3d<float,access::read> field [[texture(0)]]" in cache
assert "clamp(coordinate,0.0f,1.0f)*float(size)-0.5f" in cache
assert "clamp(int(lower),0,last)" in cache and "clamp(int(lower)+1,0,last)" in cache
assert cache.count("field.read(") == 8 and "field.sample(" not in cache
assert cache.count("tailfinCloudAlpha(field,") == 2
assert "sampleIndex<18" in cache and "sampleIndex<11" in cache
print("Cloud field/light cache staging contracts inspected; no GPU dispatch.")
