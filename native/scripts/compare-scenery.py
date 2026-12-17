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
NO_SPATIAL_FACTORS=("terrainOuter","terrainOuterPhoto","terrainOuterSeam")
PHOTO_SHA="17c0f4b8a3f64e3b456c6d3897d703ec87258ec1488af1d4caf3489df81c2ed4"
PHOTO_SOURCE="8580342fce9ca6e84c1f505224281e44f105f42016913b34bec471686bba122d"
PHOTO_BYTES=22_369_620
SHORE_SHA="b3e055442457b1bfc7bf4fdda25380562b80344ea82c1e835c27f1e1b2f56a9c"
SHORE_SOURCE="42d9ffc16cc738b5215b41dd64af9ce8ba16b631dc58acdfe43c77395a73e48c"
SHORE_SIDE,SHORE_BYTES=1024,2_097_152
SHORE_SCOPE="finite-known-dry-wet-shore-vote"
FINE_SHA="46364c32245bd0ec406055d8b679a44473c4751ec23c466e34f64668ad530a21"
FINE_SIDE,FINE_TRIANGLES=769,355_716
FINE_VERTICES=FINE_SIDE**2
FINE_BYTES=16*FINE_VERTICES+12*FINE_TRIANGLES
SHADER_FACTORS=frozenset(("daylightSky","terrainAerial","terrainNormals","wetTerrainSun","terrainLandLighting","pairedWaterOptics","inletTransition","heldSurface","goldenLight","ridgeWaterReceiver"))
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


def refined_input(path):
    pin(path,FINE_SHA)
    raw=path.read_bytes()
    require(len(raw)==FINE_BYTES,"Wrong refined little-endian input size")
    height=np.frombuffer(raw,dtype="<f4",count=FINE_VERTICES*4).reshape(FINE_SIDE,FINE_SIDE,4)
    indices=np.frombuffer(raw,dtype="<u4",offset=FINE_VERTICES*16).reshape(-1,3)
    require(np.all(np.isfinite(height)) and indices.shape==(FINE_TRIANGLES,3) and
            int(indices.max())<FINE_VERTICES,"Invalid refined sites or triangles")
    # The rasterized site uses the uploaded physical y, not the original DEM
    # sample or atlas alpha. Browser reverses only triangle winding.
    i=np.arange(FINE_SIDE)
    f=(i//3).astype("f4")+(i%3).astype("f4")/np.float32(3)
    axis=np.float32(-11000)+f*np.float32(85.9375)
    x,z=np.meshgrid(axis,axis)
    return x,height[...,1].astype("f8"),z,indices


def refined_support(geometry,p):
    x,y,z,indices=geometry
    curved=y-((x.astype("f8")-p.eye[0])**2+(z.astype("f8")-p.eye[2])**2)/12742000
    points=p.project_components(np.stack((x,curved,z),axis=-1)).reshape(-1,3)
    v,u,d=points.T
    plane=np.stack((d-.08,160_000-d,d-v,d+v,d-u,d+u),axis=-1)
    masks=plane>=0
    active=indices[np.all(np.any(masks[indices],axis=1),axis=1)]
    output=np.zeros((H,W),dtype=bool)
    for triangle in active:
        values=plane[triangle]
        poly=list(zip(points[triangle],values))
        for k in np.flatnonzero(np.any(values<0,axis=0)):
            clipped=[]
            prev,pv=poly[-1]
            for vertex,vv in poly:
                if (pv[k]>=0)!=(vv[k]>=0):
                    mix=pv[k]/(pv[k]-vv[k])
                    clipped.append((prev+mix*(vertex-prev),pv+mix*(vv-pv)))
                if vv[k]>=0:
                    clipped.append((vertex,vv))
                prev,pv=vertex,vv
            poly=clipped
            if not poly:
                break
        if len(poly)<3:
            continue
        q=np.asarray([vertex for vertex,_ in poly])
        pixels=q[:,:2]/q[:,2:]*[W/2,-H/2]+[W/2,H/2]
        for k in range(1,len(poly)-1):
            N["draw_triangle"](output,pixels[[0,k,k+1]])
    return output


def native_refined_witness(row,name,fine):
    require(fine==("fineTerrain" in row),"Native refined witness must exactly match the selected shared input")
    if not fine:
        return
    require(name=="ridge-light","Refined input only admits the locked ridge")
    pin_fields(row["fineTerrain"],dict(scope="interior-elevated-z11-source-geometry",demZoom=11,
               baseHeightSHA256=HEIGHT,renderedGeometrySHA256=FINE_SHA,triangles=FINE_TRIANGLES,
               sampleGrid=FINE_SIDE,unchangedCoarseKnots=257**2,supportedExtentChanged=False,
               imageryChanged=False,waterMaskChanged=False),"native exact refined geometry")


def browser_refined_witness(row,fine):
    require(fine==("fineRidge" in row),"Original refined witness must exactly match the selected shared input")
    if fine:
        pin_fields(row["fineRidge"],dict(sha256=FINE_SHA,vertices=FINE_VERTICES,triangles=FINE_TRIANGLES),
                   "original exact refined geometry")


def shore_cells(path):
    path=N["standalone_file"](path,SHORE_BYTES)
    pin(path,SHORE_SHA)
    data=path.read_bytes()
    require(len(data)==SHORE_BYTES,"Wrong measured shore length")
    texels=np.frombuffer(data,"u1").reshape(SHORE_SIDE,SHORE_SIDE,2)
    dry_or_wet=texels[...,1]==255
    require(int(dry_or_wet.sum())==968367 and np.all(texels[~dry_or_wet]==0) and
            int((texels[...,0]>0).sum())==736237,"Wrong measured shore census")
    # Each 85.9375 m geometry cell spans exactly four source intervals.
    # Include both outer bilinear taps and all positions between them.
    integral=np.pad((~dry_or_wet).astype("i4"),((1,0),(1,0))).cumsum(0).cumsum(1)
    lo=np.maximum(0,4*np.arange(256)-1)
    hi=np.minimum(SHORE_SIDE,4*np.arange(256)+5)
    missing=integral[hi[:,None],hi[None,:]]-integral[hi[:,None],lo[None,:]] \
            -integral[lo[:,None],hi[None,:]]+integral[lo[:,None],lo[None,:]]
    return missing==0


def shore_support(pair,pose,certified):
    project=N["projected_support"]
    known=project(pair,pose,include_cells=certified)
    unknown=project(pair,pose,include_cells=~certified)
    # This deliberately drops even possibly occluded unknown triangles.
    # It never treats an unmeasured front surface as measured background.
    return known & ~unknown, known | unknown


def native_shore_witness(row,name,shore):
    require(shore==("shoreSurvey" in row) and shore==("shoreRaster" in row),
            "Need both actual measured native outputs, or neither")
    if shore:
        require(name=="inlet-shore","Measured shoreline may only qualify the held inlet")
        raster=row["shoreRaster"]
        pin_fields(raster,dict(known=968367,unknown=80209,positiveWater=736237,geometryChanged=False,imageryChanged=False),
                   "measured native shore")
        pin_fields(raster["descriptor"],dict(maskSHA256=SHORE_SHA,sourceSHA256=SHORE_SOURCE,
                   heightSHA256=HEIGHT,rgbaSHA256=RGBA,width=SHORE_SIDE,height=SHORE_SIDE,
                   scope="positive-known-local-scl-456"),"measured native shore manifest")
        pin_fields(row["shoreSurvey"],dict(maskSHA256=SHORE_SHA,scope=SHORE_SCOPE,transform="original-browser",
                   unknownPolicy="keep-original-local-response"),"measured native wet/dry vote")


def browser_shore_witness(row,name,shore):
    require(shore==("shoreSurvey" in row),"Need actual matching original shore input")
    if shore:
        require(name=="inlet-shore","Unexpected original shore view")
        pin_fields(row["shoreSurvey"],dict(sha256=SHORE_SHA,width=SHORE_SIDE,height=SHORE_SIDE,
                   scope=SHORE_SCOPE,unknownPolicy="retain-previous-controlled-response",
                   known=968367,unknown=80209,positiveWater=736237),"measured original shore")


def ridge_photo_input(path):
    path=N["standalone_file"](path,PHOTO_BYTES)
    pin(path,PHOTO_SHA)
    data=path.read_bytes()
    require(len(data)==PHOTO_BYTES and np.all(np.frombuffer(data,"u1")[3::4]==255),
            "Wrong opaque authored ridge mip chain")


def native_photo_witness(row,name,fine,photo):
    require(photo==("terrainPhotoRaster" in row),"Unexpected native photo source for this comparison")
    if photo:
        require(fine and name=="ridge-light","The sealed reference photo requires its exact refined ridge")
        pin_fields(row["terrainPhotoRaster"],dict(version=1,width=2048,height=2048,
                     heightSHA256=HEIGHT,rgbaSHA256=RGBA,sourceSHA256=PHOTO_SOURCE,mipSHA256=PHOTO_SHA),"native authored ridge photo")


def browser_photo_witness(row,name,fine,photo):
    require(photo==("ridgePhoto" in row),"Unexpected original photo source for this comparison")
    if photo:
        require(fine and name=="ridge-light","Original photo must be on the exact refined ridge")
        pin_fields(row["ridgePhoto"],dict(mipSHA256=PHOTO_SHA,sourceSHA256=PHOTO_SOURCE,
                   side=2048,levels=12,scope="same-admitted-finite-land-albedo-only",
                   coarseClassificationChanged=False,gpuBound=True,format="rgba8unorm-srgb"),
                   "original live ridge photo")


def is_ridge_photo_material(row):
    return row.get("terrainLandLighting",{}).get("scope")=="finite-refined-photographic-land"


def native_scene_receipt(meta,row,image,case,digest,fine=False,shore=False,photo=False):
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
    native_refined_witness(row,name,fine)
    native_shore_witness(row,name,shore)
    native_photo_witness(row,name,fine,photo)
    present={k for k in SHADER_FACTORS if k in row}
    selected=meta.get("shaderFactors")
    require(isinstance(selected,list) and all(isinstance(k,str) for k in selected) and
            len(set(selected))==len(selected) and set(selected)==present and
            all(row[k].get("transform")=="original-browser" for k in present),
            "Need actual explicitly declared independent Metal shader choices")
    ridge_water="ridgeWaterReceiver" in present
    if ridge_water:
        require(name=="ridge-light" and fine and photo and present=={"daylightSky","ridgeWaterReceiver"},
                "The isolated Ridge water arm needs original daylight and no other native factors")
        require(row["ridgeWaterReceiver"]==dict(transform="original-browser",
            scope="finite-refined-clear-ridge-wet-interiors",sampleGrid=257,geometryChanged=False,
            classificationChanged=False,landChanged=False,aerialChanged=False,minimumFullWet=.9999),
            "Unexpected isolated clear water transfer")
    ridge_material=photo and is_ridge_photo_material(row)
    if photo and ridge_material:
        require(name=="ridge-light" and fine and present=={"daylightSky","terrainLandLighting"},
                "Unexpected refined photo land material composition")
        land=row["terrainLandLighting"]
        pin_fields(land,dict(scope="finite-refined-photographic-land",sampleGrid=257,minimumHeightMetres=38,
            geometryChanged=False),"refined photo land projection")
        require(land.get("albedoInput") in ("paired-257-control","paired-authored-2048-land-tint-only"),
                "Unexpected authored terrain pigment selection")
    else:
        require(not is_ridge_photo_material(row),"Refined photo land needs the exact actual authored texture")
        if name=="upward-daylight" or shore or photo:
            require(ridge_water or present=={"daylightSky"},"Unexpected matched-reference treatment")
    inlet_water={"pairedWaterOptics","daylightSky"}
    inlet_composition=inlet_water | {"terrainAerial","terrainLandLighting"}
    transition=row.get("inletTransition",{})
    mapped=False
    continuous=False
    held="heldSurface" in present
    has_light="goldenLight" in present
    if has_light:
        arm=row["goldenLight"].get("arm")
        require(held and name=="golden-sky" and arm in ("direct","reflection","both")
                and row["goldenLight"]==dict(transform="original-browser",scope="finite-golden-cloud-receiver",
                    arm=arm,directSun=arm!="reflection",reflectedClouds=arm!="direct",
                    nearGrid=[256,256,56],farGrid=[208,208,32],geometryChanged=False),
                "Unproven Golden direct or reflected cloud receiver")
    if held:
        require(name in ("ridge-light","golden-sky") and not (fine or shore or photo)
                and present==inlet_composition | {"heldSurface"} | ({"goldenLight"} if has_light else set()),
                "Unexpected cross-camera receiver recipe")
        require(row["heldSurface"]==dict(transform="original-browser",scope="finite-held-surface-transition",
                sampleGrid=257,geometryChanged=False,arm="receiver",continuousLand=True,gridVote=True,
                sourceReceiver=True),"Unmatched held receiver")
        require(row["terrainLandLighting"]==dict(transform="original-browser",scope="finite-continuous-paired-land",
                sampleGrid=257,albedoInput="paired-257",geometryChanged=False),"Unmatched receiver land")
        require(row["pairedWaterOptics"]==dict(transform="original-browser",scope="finite-held-adapter-optics",
                bankMetres=0,trustInside=1,geometryChanged=False,classificationChanged=True),
                "Unmatched receiver water")
    if "inletTransition" in present:
        arm=transition.get("arm")
        require(name=="inlet-shore" and present==inlet_composition | {"inletTransition"}
                and arm in ("continuous-land","grid-vote","composed","receiver") and not (fine or shore or photo),
                "Unexpected inlet transition treatment")
        mapped=arm!="continuous-land"
        continuous=arm!="grid-vote"
        require(transition==dict(transform="original-browser",scope="finite-inlet-shore-transition",
                sampleGrid=257,geometryChanged=False,arm=arm,continuousLand=continuous,
                gridVote=mapped,sourceReceiver=arm=="receiver"),"Contradictory transition witness")
        inlet_composition=inlet_composition | {"inletTransition"}
    if "pairedWaterOptics" in present and not held:
        require(name=="inlet-shore" and present in (inlet_water,inlet_composition) and
                not (fine or shore or photo),"Unexpected water optics recipe")
        require(row["pairedWaterOptics"]==dict(transform="original-browser",scope="finite-inlet-adapter-optics",
                bankMetres=0,trustInside=1,geometryChanged=False,classificationChanged=mapped),
                "Unexpected paired adapter water optics evidence")
    if "terrainLandLighting" in present and name!="ridge-light" and not held:
        require(name=="inlet-shore" and present in ({"daylightSky","terrainLandLighting"},inlet_composition)
                and not (fine or shore or photo),"Unmatched land treatment")
        land=dict(transform="original-browser",scope="finite-continuous-paired-land" if continuous
                  else "finite-elevated-paired-land",sampleGrid=257,albedoInput="paired-257",geometryChanged=False)
        if not continuous: land["minimumHeightMetres"]=38
        require(row["terrainLandLighting"]==land,"Unexpected paired inlet light")
    if "terrainAerial" in present:
        pin_fields(row["terrainAerial"],dict(stage="resolved-paired-surface",sampleGrid=257),"aerial treatment")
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


def native_proof(root,meta,row,image,log,case,digest,fine=False,shore=False,photo=False):
    native_scene_receipt(meta,row,image,case,digest,fine,shore,photo)
    witness=[json.loads(x) for x in log.read_text().splitlines() if x.startswith("{")]
    require(any(p.get("gate")=="apple-build" and p.get("status")=="pass" and p.get("revision")==meta["revision"] for p in witness) and
            any(p.get("gate")=="same-drawable-evidence" and p.get("status")=="pass" and p.get("sha256")==row["sha256"]
            for p in witness),"Need current exact same-drawable and native build evidence")


def browser_proof(root,meta,row,image,log,case,digest,native,shore=False,photo=False):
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
    fine="fineTerrain" in native
    browser_refined_witness(row,fine)
    browser_shore_witness(row,name,shore)
    browser_photo_witness(row,name,fine,photo)
    browser=json.loads(log.read_bytes())
    N["original_gpu"](browser)
    complete=read(root,meta["completion"],65536)
    pin(complete,meta["completionSHA256"])
    completion=json.loads(complete.read_bytes())
    require((completion.get("fineGeometrySHA256")==FINE_SHA if fine else "fineGeometrySHA256" not in completion),
            "Original completed run did not agree with selected geometry")
    require((completion.get("measuredShoreSHA256")==SHORE_SHA if shore else "measuredShoreSHA256" not in completion),
            "Original completed run did not agree with selected shore data")
    require((completion.get("ridgePhotoSHA256")==PHOTO_SHA if photo else "ridgePhotoSHA256" not in completion),
            "Original completion did not agree with the authored ridge photo")
    pin_fields(completion,dict(status="original-controlled-WebGPU-scenery",shot=name,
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


def verified_build(root,meta,case):
    if "prebuilt" not in meta:
        return None
    adapter=runpy.run_path(str(Path(__file__).with_name("reference-scene-build.py")))
    paths=meta["prebuilt"]
    release=adapter["release"](read(root,paths["provenance"],16384),read(root,paths["archive"],2*1024*1024))
    proof=json.loads(read(root,paths["proof"],4096).read_bytes())
    adapter["bind"](release,proof,case["id"],meta["completionSHA256"])
    return release


def repeat_signature(row,log):
    # Session ID and captured bytes may vary. Physical backend, transfer
    # configuration and every other input/output descriptor must not.
    event=json.loads(log.read_bytes())
    before,after=event["gpu"],event["gpuAfter"]
    require(before["devices"]==after["devices"] and before["devices"] and
            before["featureStatus"]["webgpu"]==after["featureStatus"]["webgpu"],
            "Physical device or WebGPU status changed during a reference")
    scene=dict(row)
    transport=dict(scene.pop("colorTransport"))
    session=transport.pop("sessionID")
    png=scene.pop("pngSHA256")
    require(transport.pop("capturePNGSHA256")==png and
            event["colorTransport"]["capturePNGSHA256s"]==[png] and
            event["colorTransport"]["sessionID"]==session,
            "Need one matched SDR shutter per independent browser session")
    return (event["version"],before["devices"],before["featureStatus"]["webgpu"],scene,transport),session


def browser_envelope(root,main,first,log,pixels,records,build,case,digest,native):
    require(isinstance(records,list) and len(records)==2 and build is not None,
            "Calibration requires the fixed browser build and exactly two extra browser sessions")
    reference,session=repeat_signature(first,log)
    ids={session}
    low,high=pixels.copy(),pixels.copy()
    logs=[main["logsSHA256"]]
    completed=[main["completionSHA256"]]
    pngs=[first["pngSHA256"]]
    for record in records:
        require(verified_build(root,record,case)==build and record["hardware"]==main["hardware"],
                "Different reference build or physical renderer")
        path,row,rgb,_,evidence=S["dimensions"](root,record)
        browser_proof(root,record,row,path,evidence,case,digest,native)
        signature,session=repeat_signature(row,evidence)
        require(reference==signature,"Different browser version, backend, settings or scenario in repeat")
        require(session not in ids and record["logsSHA256"] not in logs and
                record["completionSHA256"] not in completed,"Replayed reference capture")
        ids.add(session)
        logs.append(record["logsSHA256"])
        completed.append(record["completionSHA256"])
        pngs.append(row["pngSHA256"])
        np.minimum(low,rgb,out=low)
        np.maximum(high,rgb,out=high)
    # This is an observed range, not a statistical confidence interval.
    # Add at most one 8-bit code per side as a separate rounding report.
    return (low,high),dict(originalSessions=len(ids),logsSHA256=logs,pngSHA256=pngs,
              completionSHA256=completed,method="per-pixel per-channel observed range",
              roundingSensitivityCodes=1,stockProviderCoverage=False,automaticPass=False)


def outside_band(pixels,span,mask):
    lo,hi=(x[mask].astype(np.int16) for x in span)
    observed=pixels[mask].astype(np.int16)
    error=np.maximum(lo-observed,observed-hi)
    spread=hi-lo
    count=int(observed.shape[0])
    def fraction(condition):
        return float(np.mean(np.any(condition,axis=1))) if count else None
    return dict(samplePixels=count,referenceVaryingFraction=fraction(spread>0),
                maxChannelSpreadCodes=int(np.max(spread)) if count else None,
                p95ChannelSpreadCodes=float(np.percentile(spread,95)) if count else None,
                fractionOutsideObserved=fraction(error>0),fractionOutsidePlusOneCode=fraction(error>1))


def visible_classes(a,b,left,right,known,upward,span=None):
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
                 originalExcluded=int(((right==j)&~policy).sum()),visibleClassDisagreement=int((policy & (left!=0) & (right!=0) & ((left==j)^(right==j))).sum()),
                 nativeOnlyLabeled=int((policy & (left==j) & (right==0)).sum()),
                 originalOnlyLabeled=int((policy & (right==j) & (left==0)).sum()),
                 meanLinearAbs=float(np.mean(x)) if x.size else None,
                 p50LinearAbs=float(np.percentile(x,50)) if x.size else None,
                 p95LinearAbs=float(np.percentile(x,95)) if x.size else None,
                 referenceBand=outside_band(a,span,m) if span is not None else None)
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
    build=verified_build(root,o,case)
    if "pairedWaterOptics" in nr or "ridgeWaterReceiver" in nr or (case["id"]=="inlet-shore" and "terrainLandLighting" in nr) or is_ridge_photo_material(nr):
        require(build is not None,"The scoped native material experiment requires the verified WebGPU reference build")
    fine,shore,photo="fineGeometry" in m,"measuredShore" in m,"ridgePhoto" in m
    require(not (fine and shore) and (not photo or (fine and case["id"]=="ridge-light")),
            "Do not mix shore, other views and refined ridge photography")
    refined=refined_input(read(root,m["fineGeometry"],FINE_BYTES)) if fine else None
    certified=shore_cells(read(root,m["measuredShore"],SHORE_BYTES)) if shore else None
    if photo:
        ridge_photo_input(read(root,m["ridgePhoto"],PHOTO_BYTES))
    native_proof(root,n,nr,nf,nlog,case,ident,fine,shore,photo)
    browser_proof(root,o,br,bf,blog,case,ident,nr,shore,photo)
    require(nr["sha256"]!=br["pngSHA256"],"One file cannot prove two independent renderers")
    p,q=pose(nr,case),pose(br,case)
    pair=N["capsule"](read(root,m["tfpair"],3_129_209))
    held_pair_pixels=None
    if certified is not None:
        gm,allm=shore_support(pair,p,certified);gs,alls=shore_support(pair,q,certified)
        held_pair_pixels=int(N["erode"](allm&alls).sum())
    elif refined is None:
        gm=N["projected_support"](pair,p); gs=N["projected_support"](pair,q)
    else:
        gm=refined_support(refined,p);gs=refined_support(refined,q)
    support=N["erode"](gm&gs)
    upward,env=no_lower_sky(support,case,p)
    require(upward==true_sky(q,case)[0] and (not upward or not (gm|gs).any()),"Terrain/ray disagreement")
    result=dict(scope="one frozen landscape, matched local substitute data only",status="no automatic parity decision",
        shot=case["id"],nativeColor=ncolor,originalColor=bcolor,pairedPixelCenters=int(support.sum()),
        terrainCertifiableSkyPixels=(W*H if upward else 0),atmosphereEnvelope=env,
        actualGpuObservation=True,visualReviewRequired=True,stockProviderCoverage=False,nativeShaderFactors=n['shaderFactors'])
    if build is not None:
        result["referenceBuild"]=build
    if fine:
        result.update(fineGeometrySHA256=FINE_SHA,fineTriangles=FINE_TRIANGLES)
    if photo:
        result.update(ridgePhotoSHA256=PHOTO_SHA,ridgePhotoMipLevels=12,
                      geometryAndPhotoInputsMatched=True)
        if is_ridge_photo_material(nr):
            result["ridgeLandPigment"]=nr["terrainLandLighting"]["albedoInput"]
        if "ridgeWaterReceiver" in nr:
            result["ridgeWaterReceiver"]=nr["ridgeWaterReceiver"]
    if shore:
        result.update(measuredShoreSHA256=SHORE_SHA,completeSurveyCells=int(certified.sum()),
                      priorPairedPixelCenters=held_pair_pixels,excludedUncertainShoreCenters=held_pair_pixels-int(support.sum()))
    span=None
    if "browserRepeats" in m:
        require(args.measure_independent_labels and not (fine or shore or photo),
                "Repeat envelopes require independent labels on the original coarse pair")
        span,result["calibration"]=browser_envelope(root,o,br,blog,bi,m["browserRepeats"],build,case,ident,nr)
    else:
        result["calibration"]=None
    if args.measure_independent_labels:
        labels=m["labels"]
        require(labels["method"] in ("renderer-components","separate-blinded-annotation"),
                "Need independent observed component masks")
        pin(read(root,labels["evidence"],262144),labels["evidenceSHA256"])
        left=S["labels"](root,labels["native"],nr["sha256"])
        right=S["labels"](root,labels["browser"],br["pngSHA256"])
        result.update(componentMetrics=visible_classes(ni,bi,left,right,support,upward,span))
    print(json.dumps(result,indent=2,allow_nan=False))


if __name__=="__main__":
    try:
        main()
    except (OSError,ValueError,KeyError,TypeError) as e:
        raise SystemExit("Scenery comparison not admitted: "+str(e)) from None
