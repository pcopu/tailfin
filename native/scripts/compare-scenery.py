#!/usr/bin/env python3
"""Scoped physical-GPU admission and visibility metrics for aircraft-free scenery stills."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import runpy

import numpy as np

N = runpy.run_path(str(Path(__file__).with_name("compare-lofoten-motion-v3.py")))
S = N["S"]
W,H = N["W"],N["H"]
require,read,pin = N["require"],N["read"],N["pin"]
ORIGINAL,HEIGHT,RGBA,GRID = N["PIN"],N["HEIGHT"],N["COLOR"],N["GRID"]
PLAN = "34883b2b72a88b543cc1bb01433457cafe4e67c5dcf19ff827df56b7b0a73f1f"
UPWARD = "9149fed3e5cb5b24e9385a644838ef6e09de52e6d4e0a32d118f6aca024527f5"
HERO,WIND=N["HERO"],N["WIND"]
GEOMETRY=("ridge-light","inlet-shore","golden-sky")
NO_SPATIAL_FACTORS=("terrainOuter","terrainPhotoRaster","fineTerrain","shoreRaster")
SHADER_FACTORS=frozenset(("daylightSky","terrainAerial","terrainNormals","wetTerrainSun","terrainLandLighting"))
NO_PLANE_CLASSES={2:"clearSky",3:"clouds",4:"pairedLand",5:"pairedWater"}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def near(a,b,eps,field):
    N["close"](a,b,eps,field)


def pin_fields(actual,desired,scope):
    for k,v in desired.items():
        require(actual.get(k)==v,f"Unexpected {scope} {k}")


def plan(root,manifest):
    p=read(root,manifest["plan"],24_576)
    ident=sha(p.read_bytes())
    require(ident in (PLAN,UPWARD),"Exact stored scenery plan required")
    name=manifest["shot"]
    require(name in GEOMETRY if ident==PLAN else name=="upward-daylight","Wrong scenario for this plan")
    j=json.loads(p.read_bytes())
    case=next(x for x in j["shots"] if x["id"]==name)
    return case,ident


def pose(row,case):
    c=case["camera"]
    v=[np.asarray(row[k],dtype="f8") for k in ("eye","forward","up","right")]
    for k,p in zip(("eye","forward","up","right"),v):
        near(p,c[k],.001 if k=="eye" else 1e-5,k)
    require(abs(row["fov"]-c["verticalFOVDeg"])<1e-6,"Wrong locked scene lens")
    dot=np.vstack(v[1:])@np.vstack(v[1:]).T
    require(np.max(np.abs(dot-np.eye(3)))<1e-5 and
            math.dist(np.cross(v[1],v[2]),v[3])<1e-5,"Camera basis is not physical")
    return N["Pose"](*v,row["fov"])


def true_sky(p,case):
    """No geographic claim from sky-color. Only a proven upward view has this scope."""
    angle=math.tan(math.radians(p.fov*.5))
    dx,dy=angle*W/H,angle
    lowest=p.forward[1]-abs(p.right[1])*dx-abs(p.up[1])*dy
    cap=10000
    if case["id"] != "upward-daylight":
        return False,None
    minimum=lowest/math.sqrt(1+dx*dx+dy*dy)
    require(p.eye[1]>cap and minimum>.16,"Would allow unknown terrain pixels as atmosphere")
    return True,dict(eyeHeight=float(p.eye[1]),maxTerrainHeight=cap,minimumRayUp=float(minimum))


def native_scene_receipt(meta,row,image,case,digest):
    name=case["id"]; golden=case["preset"]=="golden"
    pin(image,row["sha256"])
    pin_fields(row,dict(scene="fixed-lofoten-scenery",shot=name,renderer="experimental-hdr",gpuCompleted=True,
             fallback=False,loadedAirframe=False,airframeDraws=0,simulationTimeSeconds=0,zeroDeltaWarmupDraws=8,
             width=W,height=H,nearFarMetres=[.08,160000],ocean=True,classifiedWater=True,planSHA256=digest,
             sun=[14,238] if golden else [24,254],weather="golden-cumulus" if golden else "sky-clear",
             cloudField="original" if golden else "none",cirrusStrength=.28 if golden else 0,
             cloudDensityMultiplier=.0235 if golden else 0),"Metal receipt")
    pin_fields(row["surface"],dict(grid=257,heightSHA256=HEIGHT,rgbaSHA256=RGBA,demZoom=11,colorZoom=11,
               originX=-11000,originZ=-11000,spacing=85.9375),"Metal surface")
    pin_fields(row["raster"],dict(drawableWidth=W,drawableHeight=H,sceneWidth=W,sceneHeight=H,depthWidth=W,
                                depthHeight=H,quality="high"),"actual Metal raster")
    require(row["raster"]["metalDevice"].lower() in meta["hardware"].lower(),"Uncorroborated physical Metal device")
    require(not any(k in row for k in NO_SPATIAL_FACTORS),"Native changed exact shared terrain or imagery data")
    present={k for k in SHADER_FACTORS if k in row}
    selected=meta.get("shaderFactors")
    require(isinstance(selected,list) and all(isinstance(k,str) for k in selected) and
            len(set(selected))==len(selected) and set(selected)==present and
            all(row[k].get("transform")=="original-browser" for k in present),
            "Need actual explicitly declared independent Metal shader choices")
    if name=="upward-daylight": require(present=={"daylightSky"},"Unexpected upward treatment")
    require(row.get("terrainLandLighting") is None or name=="ridge-light","Unmatched land treatment")
    require(row.get("daylightSky",{}).get("transform")=="original-browser",
            "The original daylight front end must actually be encoded for comparison")
    require(row["outputTransfer"]["transform"]=="original-browser" and
            math.isfinite(row["outputTransfer"]["exposure"]) and
            row["bloomMipSizes"]==[[1000,650],[500,325],[250,162],[125,81],[62,40]],
            "Missing actual original ACES and bloom stage evidence")
    if golden:
        pin_fields(row["cloudTemporal"],dict(sample=9,rawSize=[1280,832],resolveSize=[W,H]),"Metal cloud history")
        pin_fields(row["cloudPhase"],dict(requestedStep=.45,timePerStep=.1,settleSteps=6,weatherTextureSpan=64000),
                   "Metal original phase")
        near(row["cloudPhase"]["wind"],WIND,1e-6,"Metal settled wind")
        near(row["cloudPhase"]["hero"],HERO,1e-6,"Metal hero position")
    else:
        require("cloudTemporal" not in row and "cloudPhase" not in row,"Clear unexpectedly rendered cloud volume")
    check,details=true_sky(pose(row,case),case)
    if check:
        sky=row.get("skyEnvelope")
        require(sky and sky.get("startHeightMetres")==details["eyeHeight"] and
                sky.get("maximumTerrainHeightMetres")==details["maxTerrainHeight"] and
                abs(sky.get("minimumCornerRayUpComponent",0)-details["minimumRayUp"])<1e-6 and
                sky.get("requiresVisibleCloudLabels") is True,"Actual Mac did not bind the upward terrain exclusion")


def native_proof(root,meta,row,image,log,case,digest):
    native_scene_receipt(meta,row,image,case,digest)
    witness=[json.loads(x) for x in log.read_text().splitlines() if x.startswith("{")]
    require(any(p.get("gate")=="apple-build" and p.get("status")=="pass" and p.get("revision")==meta["revision"] for p in witness) and
            any(p.get("gate")=="same-drawable-evidence" and p.get("status")=="pass" and p.get("sha256")==row["sha256"]
            for p in witness),"Need current exact same-drawable and native build evidence")


def browser_proof(root,meta,row,image,log,case,digest,native):
    name=case["id"];golden=case["preset"]=="golden"
    pin(image,row["pngSHA256"])
    pin_fields(row,dict(mode="controlled-matched-local-scenery",shot=name,source=ORIGINAL,planSHA256=digest,
             renderer="WebGPU",gpuCompleted=True,stockProviderCoverage=False,terrainBeyondAdmittedPair=False,
             aircraftColorDraws=0,aircraftDepthDraws=0,aircraftShadowDraws=0,time=0,warmups=8,
             rasterDimensions=[W,H],hdrScene=[W,H],depth=[W,H],nearFarMetres=[.08,160000],
             heightSHA256=HEIGHT,rgbaSHA256=RGBA,gridSHA256=GRID,outputColorSpace="srgb",toneMapping="ACESFilmic",
             sun=[14,238] if golden else [24,254],weather="golden-cumulus" if golden else "sky-clear"),"original WebGPU receipt")
    require(meta["revision"]==ORIGINAL and math.isfinite(row["exposure"]) and
            abs(row["exposure"]-native["outputTransfer"]["exposure"])<1e-6,"Reference revision/exposure not matched")
    el,az=np.radians(row["sun"])
    near(row["sunDirection"],[np.cos(el)*np.sin(az),np.sin(el),-np.cos(el)*np.cos(az)],1e-6,"WebGPU observed sun")
    if golden:
        require(row["cloudOn"] is True and abs(row["effectiveCloudCoverage"]-.7092)<1e-6,"Wrong stock coverage")
        pin_fields(row["cloudTemporal"],dict(temporalSample=9,cloudRaw=[1280,832],cloudResolved=[W,H]),"WebGPU cloud history")
        near(row["windMetres"],WIND,1e-5,"WebGPU settled wind")
        near(row["heroMetres"],HERO,1e-5,"WebGPU hero position")
    else: require(row["cloudTemporal"] is None and row["cloudOn"] is False,"Clear unexpectedly rendered stock cloud volume")
    browser=json.loads(log.read_bytes())
    N["original_gpu"](browser)
    complete=read(root,meta["completion"],65536)
    pin(complete,meta["completionSHA256"])
    pin_fields(json.loads(complete.read_bytes()),dict(status="original-controlled-WebGPU-scenery",shot=name,
               pngSHA256=row["pngSHA256"],revision=ORIGINAL,logsSHA256=meta["logsSHA256"],
               untouchedPixels=True,stockProviderCoverage=False),"completed isolated browser run")
    require(browser["gpu"]["auxAttributes"]["glRenderer"]==meta["hardware"],"Wrong browser physical GPU attestation")
    upward,details=true_sky(pose(row,case),case)
    if upward:
        sky=row.get("skyEnvelope")
        require(sky and sky.get("startHeightMetres")==details["eyeHeight"] and
                sky.get("maximumTerrainHeightMetres")==details["maxTerrainHeight"] and
                abs(sky.get("minimumCornerRayUpComponent",0)-details["minimumRayUp"])<1e-6 and
                sky.get("requiresVisibleCloudLabels") is True,"Actual WebGPU did not bind the upward terrain exclusion")


def no_lower_sky(known,case,p):
    # The three lower views intentionally make no independently certifiable
    # above-terrain/background claim. Do not count holes as clear sky.
    sky,details=true_sky(p,case)
    if sky:
        require(not known.any(),"Upward rays unexpectedly touched the supplied terrain")
    return sky,details


def visible_classes(a,b,left,right,known,upward):
    expected=set(NO_PLANE_CLASSES)|{0}
    require(set(np.unique(left))<=expected and set(np.unique(right))<=expected,"No aircraft labels are valid here")
    require(not upward or not np.any((left>=4)|(right>=4)), "Upward component labels falsely mark land or water")
    profile={}
    for j,name in NO_PLANE_CLASSES.items():
        policy=(np.ones_like(known) if upward and j==2 else np.zeros_like(known) if (j==2 or (upward and j>=4)) else
                np.ones_like(known) if upward else known)
        m=(left==j)&(right==j)&policy
        x=np.abs(S["LINEAR"][a[m]]-S["LINEAR"][b[m]])
        profile[name]=dict(commonObserved=int(m.sum()),nativeExcluded=int(((left==j)&~policy).sum()),
                 originalExcluded=int(((right==j)&~policy).sum()),visibleClassDisagreement=int(((left==j)^(right==j)).sum()),
                 meanLinearAbs=float(np.mean(x)) if x.size else None,
                 p95LinearAbs=float(np.percentile(x,95)) if x.size else None)
    return profile


def main():
    a=argparse.ArgumentParser(description=__doc__)
    a.add_argument("manifest",type=Path)
    a.add_argument("--measure-independent-labels",action="store_true")
    args=a.parse_args()
    manifest=N["standalone_file"](args.manifest,65536);root=manifest.parent
    m=json.loads(manifest.read_bytes())
    require(m.get("version")==1 and m.get("scope")=="paired-no-aircraft-scenery-v1","Wrong manifest type")
    case,ident=plan(root,m)
    n,o=m["native"],m["browser"]
    nf,nr,ni,ncolor,nlog=S["dimensions"](root,n)
    bf,br,bi,bcolor,blog=S["dimensions"](root,o)
    native_proof(root,n,nr,nf,nlog,case,ident)
    browser_proof(root,o,br,bf,blog,case,ident,nr)
    require(nr["sha256"]!=br["pngSHA256"],"One file cannot prove two independent renderers")
    p,q=pose(nr,case),pose(br,case)
    pair=N["capsule"](read(root,m["tfpair"],3_129_209))
    gm=N["projected_support"](pair,p); gs=N["projected_support"](pair,q);support=N["erode"](gm&gs)
    upward,env=no_lower_sky(support,case,p)
    require(upward==true_sky(q,case)[0] and (not upward or not (gm|gs).any()),"Terrain/ray disagreement")
    result=dict(scope="one frozen landscape, matched local substitute data only",status="no automatic parity decision",
        shot=case["id"],nativeColor=ncolor,originalColor=bcolor,pairedPixelCenters=int(support.sum()),
        terrainCertifiableSkyPixels=(W*H if upward else 0),atmosphereEnvelope=env,
        actualGpuObservation=True,visualReviewRequired=True,stockProviderCoverage=False,nativeShaderFactors=n['shaderFactors'])
    if args.measure_independent_labels:
        labels=m["labels"]
        require(labels["method"] in ("renderer-components","separate-blinded-annotation"),
                "Need independent observed component masks")
        pin(read(root,labels["evidence"],262144),labels["evidenceSHA256"])
        left=S["labels"](root,labels["native"],nr["sha256"])
        right=S["labels"](root,labels["browser"],br["pngSHA256"])
        result.update(componentMetrics=visible_classes(ni,bi,left,right,support,upward))
    print(json.dumps(result,indent=2,allow_nan=False))


if __name__=="__main__":
    try:
        main()
    except (OSError,ValueError,KeyError,TypeError) as e:
        raise SystemExit("Scenery comparison not admitted: "+str(e)) from None
