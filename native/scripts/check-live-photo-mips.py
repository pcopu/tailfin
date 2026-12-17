#!/usr/bin/env python3
"""Compare the exact source's normalized-neighbor mip arithmetic, not GPU pixels."""
import argparse
import hashlib
from pathlib import Path
import re
import struct
import subprocess
import tempfile
import time

import numpy as np

HERE = Path(__file__).resolve().parent
SRC = HERE.parent / "Sources/TailfinMetal"
PIN = "522c6550e0181cd64bef41434d4a724f6037a105"
PACK = "8fe11358605b5c5dcedbbb870274c625d11d1e96af6c0194c47ac21f304f629c"
PHOTO = "411348b978c945674fd68d236e3bbe1f23c3c3250fdae6ca80acbb1817e028ff"


def read_pair(path):
    assert path.is_file() and not path.is_symlink() and path.stat().st_size == 3129209
    data = path.read_bytes()
    assert hashlib.sha256(data).hexdigest() == PACK and data[:8] == b"TFPAIR1\0"
    n = struct.unpack_from("<I", data, 8)[0]
    start = 12 + n + 257 * 257 * 4
    result = data[start:start + 257 * 257 * 4]
    assert hashlib.sha256(result).hexdigest() == PHOTO
    return np.frombuffer(result, np.uint8).reshape(257, 257, 4)


def reference(rgba):
    rgb = rgba[..., :3].copy()
    out = []
    while True:
        n = rgb.shape[0]
        out.append(np.concatenate((rgb, np.full((n, n, 1), 255, dtype=np.uint8)), axis=2))
        if n == 1:
            return out
        m = n // 2
        # The destination pixel-center mapped through the original fullscreen
        # pass is sampled bilinearly in the previous single-level view.
        v = (np.arange(m, dtype=np.float64)+0.5) / m
        p = v * n - .5
        idx = np.floor(p).astype(int)
        weights = p - idx
        a = np.take(rgb, idx, axis=0)
        b = np.take(rgb, idx+1, axis=0)
        a0, a1 = np.take(a, idx, axis=1), np.take(a, idx+1, axis=1)
        b0, b1 = np.take(b, idx, axis=1), np.take(b, idx+1, axis=1)

        def decode(x):
            v = x.astype(np.float64)/255
            return np.where(v<=.04045, v/12.92, ((v+.055)/1.055)**2.4)
        u, v = weights[None, :, None], weights[:, None, None]
        linear = (1-v)*(decode(a0)*(1-u)+decode(a1)*u)+v*(decode(b0)*(1-u)+decode(b1)*u)
        encoded = np.where(linear<=.0031308, 12.92*linear, 1.055*linear**(1/2.4)-.055)
        rgb = np.floor(encoded*255+.5).astype(np.uint8)


def check_source():
    orig = subprocess.check_output(
        ["git","show",f"{PIN}:src/world/terrain/terrain-imagery.ts"],cwd=HERE.parent.parent,text=True)
    for expression in ("dFdx(uv).mul(0.84)", "dFdy(uv).mul(0.84)", "max(abs(dx), abs(dy)).mul(1.15)",
                       "vec2(1.2 / texSize)", "vec2(6 / texSize)", "texture(tex, at).grad(dx, dy).rgb"):
        assert expression in orig
    msl = (SRC/"TerrainImageTapsMetal.swift").read_text()
    sampler = msl.split("static let pairedMipSource=")[1].split("static let pairedMipDisabled")[0]
    for e in ("max_anisotropy(16)", "gradient2d(dx,dy)", "float2 dx=dfdx(uv)*.84f,dy=dfdy(uv)*.84f",
              "1.2f/size,6.f/size","mix(previous.sample","TerrainImageTaps terrainPairedMipTaps"):
        assert e in sampler
    assert re.search(r"mix\(previous.sample\(mipFootprint,q,gradient2d\(dx,dy\)\).rgb,now.sample\(mipFootprint,q,gradient2d\(dx,dy\)\).rgb,blend\)",sampler)
    host = (SRC/"main.swift").read_text()
    bound = host.split("if livePhotoMips,palette != nil {",1)[1].split("if scenery?.normals==true",1)[0]
    for e in ("surface.heights === samples", "surface.photography", "oldSurface?.photography",
              "prior.mipmapLevelCount==texture.mipmapLevelCount",
              "encoder.setFragmentTexture(texture,index:25)", "encoder.setFragmentTexture(prior,index:26)"):
        assert e in bound
    assert "current.sample(pairImage,photoUV,level(0.f)).a" in host
    assert "currentPhotoMip,previousPhotoMip,p.surface.y" in host
    assert sum("sourcePhotography:" in line and "SurfaceMetal(" in line for line in host.splitlines()) == 6
    assert "const float3 photo=p.surface.x" not in sampler and "coastalOptics" not in sampler
    surface = (SRC/"SurfaceMetal.swift").read_text()
    assert "d.storageMode = .shared;d.usage = .shaderRead" in surface
    assert "mipmapped:false" in surface and "mipmapped:true" in surface
    assert "heights:heights,color:color,photography:photography" in surface


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("capsule",type=Path)
    pair = read_pair(p.parse_args().capsule)
    check_source()
    rng = np.random.default_rng(522655)
    stages = [(n, rng.integers(0,256,(n,n,4),dtype=np.uint8), True) for n in (2,3,7,16,31,129)]
    stages += [(257,pair,False)]
    code = """
import Foundation
let n=Int(CommandLine.arguments[1])!
let rgba=[UInt8](FileHandle.standardInput.readDataToEndOfFile())
guard let result=PairedPhotographyFootprint.levels(side:n,rgba:rgba,allowSynthetic:CommandLine.arguments[2]=="synthetic")
else {exit(5)}
for level in result { FileHandle.standardOutput.write(Data(level.rgba)) }
"""
    with tempfile.TemporaryDirectory(prefix="tailfin-photo-mips-") as task:
        path=Path(task); driver=path/"main.swift"; driver.write_text(code); exe=path/"mips"
        subprocess.run(["swiftc","-O",str(SRC/"PairedPhotographyFootprint.swift"),str(driver),"-o",str(exe)],check=True)
        total=0; max_delta=0
        for n,image,synthetic in stages:
            before=image.tobytes()
            start=time.monotonic()
            got=subprocess.check_output([str(exe),str(n),"synthetic" if synthetic else "production"],input=before)
            elapsed=time.monotonic()-start
            want=reference(image)
            assert len(got)==sum(a.nbytes for a in want)
            at=0
            for a in want:
                actual=np.frombuffer(got[at:at+a.nbytes],np.uint8).reshape(a.shape)
                max_delta=max(max_delta,int(np.abs(actual.astype(np.int32)-a).max()))
                assert (actual[...,3]==255).all()
                total += actual.shape[0]**2
                at += a.nbytes
            assert image.tobytes()==before
            if not synthetic:
                assert np.array_equal(np.frombuffer(got[:len(before)],np.uint8).reshape(pair.shape)[...,:3],pair[...,:3])
                print(f"Held 257² RGB levels {','.join(str(a.shape[0]) for a in want)}, {len(got)} bytes, optimized source production {elapsed*1000:.1f} ms including process start.")
        for n,b,kind in ((4,bytes(64),"production"),(129,bytes(64),"production"),(258,bytes(64),"synthetic")):
            refused=subprocess.run([str(exe),str(n),kind],input=b,capture_output=True)
            assert refused.returncode==5 and not refused.stdout
        assert max_delta<=1
        print(f"{total} synthetic and held-source mip texels checked, max {max_delta} RGB8 code, 3 invalid inputs refused. Raw alpha unchanged by construction. No GPU.")
if __name__=="__main__":
    main()
