#!/usr/bin/env python3
"""Execute the frozen-pair macro-normal shader math on CPU, never render pixels.

Optional --height-stdin accepts only the pinned, authorized local paired
Lofoten float32 elevation payload (little endian, row major, 257 x 257).
"""
import argparse
import hashlib
from pathlib import Path
import re
import subprocess
import sys
import tempfile

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
HEIGHT = "3c1bc0d3b14ba4e92328cd8d6da620382dbc9a0a9b93d3b1dea2f611de5574f3"


def unit(v):
    return v / np.linalg.norm(v, axis=-1, keepdims=True)


def reference(xz, heights, origin, cell):
    n = len(heights)
    end = origin + cell * (n - 1)
    # Coordinate math in the TSL shader is float32; retain those sample sites
    # before evaluating barycentric heights independently in float64.

    def sample(world):
        st = np.clip((world - origin) / cell, 0., n - 1.)
        ix, iz = np.minimum(np.floor(st).astype(int), n - 2).T
        x, z = (st - np.column_stack((ix, iz))).T
        a, b, c, d = (heights[iz, ix], heights[iz, ix + 1],
                      heights[iz + 1, ix], heights[iz + 1, ix + 1])
        return np.where(x >= z, (1 - x) * a + (x - z) * b + z * d,
                        (1 - z) * a + (z - x) * c + x * d)

    lo, hi = np.maximum(xz - cell, origin), np.minimum(xz + cell, end)
    x, z = xz.T
    dx = sample(np.column_stack((lo[:, 0], z))) - sample(np.column_stack((hi[:, 0], z)))
    dz = sample(np.column_stack((x, lo[:, 1]))) - sample(np.column_stack((x, hi[:, 1])))
    dx, dz = (np.column_stack((dx, dz)) / np.maximum(cell, hi - lo)).T
    n1 = unit(np.column_stack((dx, np.ones_like(dx), dz)))
    y = np.sqrt(np.maximum(1 - n1[:, 0] ** 2 - n1[:, 2] ** 2, .02))
    return unit(np.column_stack((n1[:, 0], y, n1[:, 2])))


def compile_msl(directory, clang, live):
    source = (ROOT / "native/Sources/TailfinMetal/PairedTerrainNormalMetal.swift").read_text()
    msl = re.search(r'static let source="""\n(.*?)^    #define', source, re.M | re.S)[1]
    # Adapt address-space spelling and provide vector operators only. The
    # arithmetic functions under test are the literal renderer source.
    if live:
        motion = (ROOT / "native/Sources/TailfinMetal/LivePairedTerrainNormalMetal.swift").read_text()
        msl += re.search(r'static let shader="""\n(.*?)^    #undef', motion, re.M | re.S)[1]
    msl = msl.replace("device const float*", "const float*")
    shims = r"""
#include <algorithm>
#include <cmath>
#include <iostream>
#include <vector>
using uint=unsigned;
using std::max;
float mix(float a,float b,float t){return (1.f-t)*a+t*b;}
struct float2 {float x,y;};
struct float3 {float x,y,z;};
struct float4 {float x,y,z,w;float2 xy;};
float2 operator+(float2 a,float2 b){return {a.x+b.x,a.y+b.y};}
float2 operator-(float2 a,float2 b){return {a.x-b.x,a.y-b.y};}
float2 operator+(float2 a,float b){return {a.x+b,a.y+b};}
float2 operator-(float2 a,float b){return {a.x-b,a.y-b};}
float2 operator/(float2 a,float b){return {a.x/b,a.y/b};}
float2 min(float2 a,float2 b){return {std::min(a.x,b.x),std::min(a.y,b.y)};}
float2 min(float2 a,float b){return min(a,float2(b,b));}
float2 max(float2 a,float2 b){return {std::max(a.x,b.x),std::max(a.y,b.y)};}
float2 clamp(float2 a,float l,float h){return {std::clamp(a.x,l,h),std::clamp(a.y,l,h)};}
float2 floor(float2 a){return {std::floor(a.x),std::floor(a.y)};}
float3 normalize(float3 a){
  const float d=std::sqrt(a.x*a.x+a.y*a.y+a.z*a.z);
  return {a.x/d,a.y/d,a.z/d};
}
static_assert(sizeof(float2)==2*sizeof(float) && sizeof(float3)==3*sizeof(float));
"""
    runner = r"""
int main(){
  float g[4];
  if(!std::cin.read(reinterpret_cast<char*>(g),sizeof(g))) return 1;
  uint n=uint(g[3]);
  if(n<2 || n>257) return 2;
  std::vector<float> y(n*n);
  if(!std::cin.read(reinterpret_cast<char*>(y.data()),y.size()*sizeof(float))) return 3;
  float2 p;
  while(std::cin.read(reinterpret_cast<char*>(&p),sizeof(p))){
    const auto r=pairedTerrainMacroNormal(p,float4{g[0],g[1],g[2],g[3],{g[0],g[1]}},y.data());
    std::cout.write(reinterpret_cast<const char*>(&r),sizeof(r));
  }
}
"""
    if live:
        runner = runner.replace("  float2 p;", """  std::vector<float> old(n*n);
  if(!std::cin.read(reinterpret_cast<char*>(old.data()),old.size()*sizeof(float))) return 4;
  float blend;
  if(!std::cin.read(reinterpret_cast<char*>(&blend),sizeof(blend))) return 5;
  float2 p;""").replace("pairedTerrainMacroNormal(p,", "livePairedMacroNormal(p,").replace("y.data());", "y.data(),old.data(),blend);")
    src, exe = directory / "shader.cpp", directory / "probe"
    src.write_text(shims + msl + runner)
    subprocess.run([clang, "-std=c++20", "-O2", "-ffp-contract=off", str(src), "-o", str(exe)], check=True)
    return exe


def probe(exe, h, origin, spacing, points, old=None, blend=1.):
    xz = np.asarray(points, dtype="<f4")
    grid = np.array([*origin, spacing, len(h)], dtype="<f4")
    fixed = grid.tobytes() + h.tobytes()
    if old is not None:
        fixed += old.tobytes() + np.array([blend], dtype="<f4").tobytes()
    run = subprocess.run([exe], input=fixed + xz.tobytes(), capture_output=True, check=True)
    got = np.frombuffer(run.stdout, dtype="<f4").reshape(-1, 3)
    fraction = float(np.float32(blend))
    heights = h.astype(float) if old is None else ((1-fraction)*old + fraction*h).astype(float)
    want = reference(xz, heights, np.asarray(origin, dtype=np.float32), spacing)
    error = np.max(np.abs(got - want))
    assert got.shape == want.shape and np.all(np.isfinite(got)) and np.all(got[:, 1] >= .14)
    assert error < 1.7e-5, error
    return error


def visits(n, origin, spacing):
    fixed = np.linspace(0, n - 1, 129, dtype=np.float64)
    edge = [0., .125, .9999, 1., n - 2., n - 2 + .0001, n - 1.125, n - 1.]
    edge_probes = np.concatenate([np.stack(np.meshgrid(edge, fixed), -1).reshape(-1, 2),
                                  np.stack(np.meshgrid(fixed, edge), -1).reshape(-1, 2)])
    rng = np.random.default_rng(5226550)
    return np.concatenate([edge_probes, rng.uniform(0, n - 1, (32768, 2))]) * spacing + origin


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--clang", default="clang++")
    cli.add_argument("--height-stdin", action="store_true")
    cli.add_argument("--live", action="store_true", help="check pre-aligned previous/current terrain transitions")
    args = cli.parse_args()
    x, z = np.meshgrid(np.arange(33), np.arange(33))
    # Analytic plane, nonplanar diagonal, negative shelf and steep Y-floor cases.
    fields = [np.zeros_like(x), (x - 16) * 31 + z * 53,
              (x - 16) * (14 - z) * 71, np.where((x + z) % 3 == 0, -45, 700)]
    cases = [(np.array(h, dtype="<f4"), (-803., -284.), 21.25) for h in fields]
    if args.height_stdin:
        raw = sys.stdin.buffer.read(257**2 * 4 + 1)
        if len(raw) != 257**2 * 4 or hashlib.sha256(raw).hexdigest() != HEIGHT:
            cli.error("expected the exact private Lofoten DEM payload")
        cases.append((np.frombuffer(raw, dtype="<f4").reshape(257, 257), (-11000., -11000.), 85.9375))
    with tempfile.TemporaryDirectory(prefix="tailfin-macro-normal-") as tmp:
        exe = compile_msl(Path(tmp), args.clang, args.live)
        error, rows = 0., 0
        for h, origin, spacing in cases:
            points = visits(len(h), origin, spacing)
            if args.live:
                # Vary both gradient axes, slope cancellation, edges, and
                # extended finite shadow slopes. Real pinned DEM is optional;
                # the alternate is explicitly synthetic, not new coverage.
                old = np.ascontiguousarray(h.T * -0.52 + 319, dtype="<f4")
                for f in (0., .0003, .25, .5, .79, .9997, 1.):
                    error = max(error, probe(exe, h, origin, spacing, points, old, f))
                    rows += len(points)
            else:
                error = max(error, probe(exe, h, origin, spacing, points))
                rows += len(points)
        mode = "live-transition" if args.live else "fixed"
        print(f"{rows} {mode} exact-source normals verified, max component error {error:.7g}; elevation only, no GPU render.")


if __name__ == "__main__":
    main()
