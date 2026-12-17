#!/usr/bin/env python3
"""Validate exact high-ridge source bytes and native recipe without a GPU draw."""
import argparse
import json
from pathlib import Path
import runpy
import subprocess
import tempfile

N=runpy.run_path(str(Path(__file__).with_name("compare-scenery.py")))


def refuse(action):
    try:
        action()
    except (ValueError,KeyError,OSError):
        return
    raise AssertionError("unexpected mismatched high-ridge evidence")


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for key in ("app","plan","world","photo"):
        p.add_argument(key,type=Path)
    a=p.parse_args()
    photo=a.photo/"terrain-photo.rgba8"
    N["ridge_photo_input"](photo)
    fine=["--terrain-fine-geometry","local-z11"]
    raster=["--terrain-photo-raster",str(a.photo)]
    daylight=["--source-daylight-sky","original-browser"]
    with tempfile.TemporaryDirectory(prefix="tailfin-matched-ridge-") as t:
        result=Path(t)/"must-not-exist"
        def native(*args,case="ridge-light",pass_=True):
            cmd=[str(a.app),"--check-scenery-once",str(a.plan),case,str(a.world),str(result),*args]
            proc=subprocess.run(cmd,capture_output=True,text=True,timeout=25)
            assert (proc.returncode==0)==pass_ and not result.exists(),proc.stderr
            return json.loads(proc.stdout) if pass_ else None
        control=native(*fine,*daylight)
        hold=native(*fine,*raster)
        sharp=native(*fine,*raster,*daylight)
        material=["--ridge-photo-land-material","original-browser"]
        detailed=native(*fine,*raster,*daylight,*material)
        color_control=native(*fine,*raster,*daylight,"--ridge-photo-land-material","coarse-control")
        assert detailed["ridgePhotoLand"]=="original-browser" and detailed["terrainLandLighting"] is True
        assert {**color_control,"ridgePhotoLand":"original-browser"}==detailed
        assert {k:v for k,v in detailed.items() if k!="ridgePhotoLand"}=={**sharp,"terrainLandLighting":True}
        for cases in ((*fine,*daylight,*material),(*raster,*daylight,*material),(*fine,*raster,*material),
                      (*fine,*raster,*daylight,*material,"--terrain-aerial","original-browser"),
                      (*fine,*raster,*daylight,*material,"--terrain-land-light","original-browser"),
                      (*fine,*raster,*daylight,"--ridge-photo-land-material","try")):
            native(*cases,pass_=False)
        native(*fine,*raster,*daylight,*material,case="golden-sky",pass_=False)
        water=["--ridge-water-receiver","original-browser"]
        wet=native(*fine,*raster,*daylight,*water)
        witness=dict(transform="original-browser",scope="finite-refined-clear-ridge-wet-interiors",sampleGrid=257,
                     geometryChanged=False,classificationChanged=False,landChanged=False,
                     aerialChanged=False,minimumFullWet=.9999)
        assert wet=={**sharp,"ridgeWaterReceiver":witness}
        for settings in ((*fine,*daylight,*water),(*raster,*daylight,*water),(*fine,*raster,*water),
                         (*fine,*raster,*daylight,*water,*material),
                         (*fine,*raster,*daylight,*water,"--terrain-aerial","original-browser"),
                         (*fine,*raster,*daylight,"--ridge-water-receiver","wet")):
            native(*settings,pass_=False)
        native(*fine,*raster,*daylight,*water,case="golden-sky",pass_=False)
        native(*fine,*raster,*daylight,*water,case="inlet-shore",pass_=False)
        old=sharp["photo"]
        assert sharp["rendered"] is False and old==hold["photo"] and sharp["fineTerrain"]==control["fineTerrain"]
        assert {**control,"photo":old}==sharp
        native(*fine,*raster,*daylight,case="inlet-shore",pass_=False)
        native(*fine,*raster,*daylight,"--terrain-normals","original-browser",pass_=False)
        n={"terrainPhotoRaster":old}
        b={"ridgePhoto":{"mipSHA256":N["PHOTO_SHA"],"sourceSHA256":N["PHOTO_SOURCE"],"side":2048,
          "levels":12,"scope":"same-admitted-finite-land-albedo-only",
          "coarseClassificationChanged":False,"gpuBound":True,"format":"rgba8unorm-srgb"}}
        for witness,verify in ((n,N["native_photo_witness"]),(b,N["browser_photo_witness"])):
            verify({},"ridge-light",True,False)
            verify(witness,"ridge-light",True,True)
            refuse(lambda:verify(witness,"inlet-shore",True,True))
            refuse(lambda:verify(witness,"ridge-light",False,True))
            refuse(lambda:verify(witness,"ridge-light",True,False))
            refuse(lambda:verify({},"ridge-light",True,True))
        b["ridgePhoto"]["format"]="rgba8unorm"
        refuse(lambda:N["browser_photo_witness"](b,"ridge-light",True,True))
        truncated=Path(t)/"wrong.rgba8"
        truncated.write_bytes(photo.read_bytes()[:-1])
        refuse(lambda:N["ridge_photo_input"](truncated))
    print(json.dumps(dict(rendered=False,photoBytes=N["PHOTO_BYTES"],levels=12,
      sameGeometryAndPose=True,ridgeMaterialOnly=True,ridgeWaterOnly=True,nativeRefusals=17,receiptRefusals=9,payloadRefusals=1)))


if __name__=="__main__":
    main()
