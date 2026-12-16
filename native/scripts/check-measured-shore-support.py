#!/usr/bin/env python3
"""Verify exact survey input and conservative known-only projected terrain; never scores images."""
import argparse
import json
from pathlib import Path
import runpy
import tempfile

import numpy as np

N = runpy.run_path(str(Path(__file__).with_name("compare-scenery.py")))


def refuse(do):
    try:
        do()
    except (ValueError, KeyError, OSError):
        return
    raise AssertionError("unexpected measured-coverage admission")


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ("mask","capsule","plan"):
        parser.add_argument(name,type=Path)
    a=parser.parse_args()
    certified=N["shore_cells"](a.mask)
    data=np.frombuffer(a.mask.read_bytes(),"u1").reshape(1024,1024,2)
    # Explicit independent interval walk. Each endpoint can consult two
    # measured texels, so divide into four source intervals and include both.
    brute=np.empty((256,256),bool)
    for i,j in np.ndindex(brute.shape):
        k,l=4*i,4*j
        brute[i,j]=(data[max(0,k-1):min(1024,k+5),max(0,l-1):min(1024,l+5),1]==255).all()
    assert np.array_equal(brute,certified)
    assert 0<certified.sum()<65536
    observed_plan=N["N"]["standalone_file"](a.plan,24_576)
    plan,ident=N["plan"](observed_plan.parent,{"plan":observed_plan.name,"shot":"inlet-shore"})
    assert ident==N["PLAN"]
    camera=plan["camera"]
    pose=N["pose"]({**camera,"fov":camera["verticalFOVDeg"]},plan)
    pair=N["N"]["capsule"](a.capsule)
    prior=N["N"]["projected_support"](pair,pose)
    admitted,union=N["shore_support"](pair,pose,certified)
    assert np.array_equal(prior,union)
    assert not (admitted & ~prior).any()
    original=N["N"]["erode"](prior)
    eroded=N["N"]["erode"](admitted)
    assert 0<eroded.sum()<original.sum()
    native={"shoreSurvey":{"maskSHA256":N["SHORE_SHA"],"scope":N["SHORE_SCOPE"],
      "transform":"original-browser","unknownPolicy":"keep-original-local-response"},
      "shoreRaster":{"known":968367,"unknown":80209,"positiveWater":736237,"geometryChanged":False,"imageryChanged":False,
      "descriptor":{"maskSHA256":N["SHORE_SHA"],"sourceSHA256":N["SHORE_SOURCE"],"heightSHA256":N["HEIGHT"],
        "rgbaSHA256":N["RGBA"],"width":1024,"height":1024,"scope":"positive-known-local-scl-456"}}}
    browser={"shoreSurvey":{"sha256":N["SHORE_SHA"],"scope":N["SHORE_SCOPE"],"unknownPolicy":"retain-previous-controlled-response",
      "width":1024,"height":1024,"known":968367,"unknown":80209,"positiveWater":736237}}
    for witness,verify in ((native,N["native_shore_witness"]),(browser,N["browser_shore_witness"])):
        verify({},"inlet-shore",False)
        verify(witness,"inlet-shore",True)
        refuse(lambda:verify(witness,"ridge-light",True))
        refuse(lambda:verify(witness,"inlet-shore",False))
        refuse(lambda:verify({},"inlet-shore",True))
    with tempfile.TemporaryDirectory(prefix="tailfin-measured-support-") as t:
        raw=bytearray(a.mask.read_bytes())
        raw[-1]^=1
        p=Path(t)/"wrong.rg8"
        p.write_bytes(raw)
        refuse(lambda:N["shore_cells"](p))
    print(json.dumps(dict(rendered=False,verifiedTerrainCells=int(certified.sum()),
        totalTerrainCells=int(certified.size),priorPixelCenters=int(original.sum()),
        surveyPixelCenters=int(eroded.sum()),excludedUnknownOrBorder=int(original.sum()-eroded.sum()),
        receiptRefusals=6,inputRefusals=1)))


if __name__=="__main__":
    main()
