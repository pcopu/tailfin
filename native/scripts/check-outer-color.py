#!/usr/bin/env python3
"""One-factor source and actual native preflight for the exterior dry photos."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

MIP="376c3c3c8f5c5c03ef466d84d417529e1d568ba942f8e4fa03f28139041e29e1"
RING="bc29eeb422b5dcbaeba8b790cc65e02339fe7125d087d5e7ccc16f149b5b1df5"
COLOR="6ac3eef05bc66c745a8948c1da03b1677b35d5463ea688a7e322f68b55fefa28"


def need(ok,reason):
    if not ok:
        raise ValueError(reason)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for field in ("native","plan","world","outer","photo"):
        p.add_argument(field,type=Path)
    a=p.parse_args()
    a.native=a.native.resolve();a.plan=a.plan.resolve();a.world=a.world.resolve()
    a.outer=a.outer.resolve();a.photo=a.photo.resolve()
    source=Path(__file__).resolve().parents[1]/"Sources/TailfinMetal/SceneryOuterRing.swift"
    shader=source.read_text()
    need(re.search(r"if \(sceneryOuterKnown\(uv,flags,s.cellTag\)\) \{\s*"
                   r"const float observedWater=waterMap.sample\(local,uv\).r;[^}]*?"
                   r"if\(observedWater==0.f\) land=detailRGB;",shader) is not None and
         re.search(r"const float3 im=clamp\(rgb\*float3",shader) is not None and
         re.search(r"float3 resolved=rgb;",shader) is not None,
         "Improved outer color leaked into wet/unknown/ocean material inputs")
    with tempfile.TemporaryDirectory() as out:
        work=Path(out)
        def run(name,options,shot="inlet-shore",refuse=False):
            target=work/name
            c=subprocess.run([a.native,"--check-scenery-once",a.plan,shot,a.world,target,*options],
                             capture_output=True,text=True)
            need((c.returncode!=0 if refuse else c.returncode==0) and not target.exists(),
                 "Unexpected admission or filesystem result: "+name+" "+c.stderr)
            return None if refuse else json.loads(c.stdout)
        outer=("--terrain-outer",a.outer)
        photo=("--terrain-outer-photo",a.photo)
        baseline=run("baseline",outer)
        candidate=run("treatment",(*outer,*photo))
        thing=candidate.pop("terrainOuterPhoto",None)
        need(thing is not None and candidate==baseline and not baseline["rendered"],
             "Other selected controls changed between old and new exterior photography")
        need((thing["width"],thing["height"],thing["mipLevels"],thing["mipSHA256"],thing["outerSHA256"],
              thing["baseColorSHA256"])==(1536,1024,11,MIP,RING,COLOR),"Wrong independent exterior photo witness")
        need(baseline["terrainOuter"]["unknownCells"]==2540 and baseline["terrainOuter"]["admittedTriangles"]==148840,
             "Admitted geometry or water classification changed")
        run("alone",photo,refuse=True)
        run("ridge",(*outer,*photo),shot="ridge-light",refuse=True)
        run("unrelated-sky",(*outer,*photo,"--source-daylight-sky","original-browser"),refuse=True)
        link=work/"linked"
        link.symlink_to(a.photo,target_is_directory=True)
        run("linked-reject",(*outer,"--terrain-outer-photo",link),refuse=True)
        bad=work/"mutated"
        bad.mkdir()
        shutil.copyfile(a.photo/"terrain-outer-photo.json",bad/"terrain-outer-photo.json")
        with open(bad/"terrain-outer-photo.rgba8","xb") as f:
            f.write(b"not a sealed atlas")
        run("tampered",(*outer,"--terrain-outer-photo",bad),refuse=True)
        need(hashlib.sha256((a.photo/"terrain-outer-photo.rgba8").read_bytes()).hexdigest()==MIP,
             "Direct local photo changed after comparison")
    print(json.dumps(dict(rendered=False,unchangedScene=True,photoLevels=11,mipSHA256=MIP,negativeCases=5,
                          triangles=148840,unknownCells=2540)))


if __name__=="__main__":
    main()
