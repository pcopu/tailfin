"""Bound PNG color provenance. Decode byte values without color-managing the image."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import struct
import zlib

import numpy as np
from PIL import Image

GAMMA = struct.pack(">I", 45455)
CHROMA = struct.pack(">8I", 31270,32900,64000,33000,30000,60000,15000,6000)
PROTOCOL = "tailfin-webgpu-png-srgb-transport-v1"
COLOR = {b"sRGB",b"gAMA",b"cHRM",b"iCCP",b"cICP",b"sBIT",b"mDCv",b"cLLi"}
CRITICAL = {b"IHDR",b"PLTE",b"IDAT",b"IEND"}
UNSUPPORTED = {b"tRNS",b"acTL",b"fcTL",b"fdAT"}
HEX256 = re.compile(r"[0-9a-f]{64}")
SESSION = re.compile(r"[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}")
SOFTWARE = re.compile(r"software|swiftshader|llvmpipe|unknown|warp",re.I)


def require(ok, message):
    if not ok:
        raise ValueError(message)


def local_file(root, name, cap):
    require(isinstance(name,str) and not Path(name).is_absolute(), "Use a relative private swatch path")
    path=root/name
    require(path.is_relative_to(root) and path.resolve()==path and path.is_file()
            and 0<path.stat().st_size<=cap,"Missing, linked or oversized swatch")
    return path


def digest(data):
    return hashlib.sha256(data).hexdigest()


def png(path, size):
    require(path.is_file() and 0<path.stat().st_size<=24_000_000,"Unexpected PNG size")
    data=path.read_bytes()
    require(len(data)<=24_000_000 and data[:8]==b"\x89PNG\r\n\x1a\n", "Expected intact bounded PNG")
    tracked={}
    offset=8
    first=True
    has_image_data=False
    finished_image_data=False
    has_palette=False
    ended=False
    while offset+12<=len(data):
        n,kind=struct.unpack_from(">I4s",data,offset)
        require(re.fullmatch(rb"[A-Za-z]{2}[A-Z][A-Za-z]",kind)
                and (kind[:1].islower() or kind in CRITICAL) and kind not in UNSUPPORTED,
                "Unsupported PNG critical, transparency or animation chunk")
        start,end=offset+8,offset+8+n
        require(end+4<=len(data),"Truncated PNG chunk")
        want=struct.unpack_from(">I",data,end)[0]
        require(zlib.crc32(memoryview(data)[offset+4:end])==want,"Bad PNG chunk checksum")
        if first:
            require(kind==b"IHDR" and n==13,"Missing PNG IHDR")
            w,h,depth,ctype,comp,flt,interlace=struct.unpack_from(">IIBBBBB",data,start)
            require((w,h)==size and depth==8 and ctype in (2,6)
                    and (comp,flt,interlace)==(0,0,0),"Expected unmodified noninterlaced 8-bit RGB(A) PNG")
            first=False
        else:
            require(kind!=b"IHDR","Duplicate PNG IHDR")
        if kind in COLOR:
            require(not has_image_data and not has_palette and kind not in tracked and n<=1_000_000,
                    "Late, duplicate or oversized color declaration")
            tracked[kind]=data[start:end]
        if kind==b"PLTE":
            require(not has_palette and not has_image_data and 3<=n<=768 and n%3==0,
                    "Invalid PNG palette placement or size")
            has_palette=True
        if kind==b"IDAT":
            require(not finished_image_data,"Nonconsecutive PNG image data")
            has_image_data=True
        elif has_image_data:
            finished_image_data=True
        if kind==b"IEND":
            require(n==0 and has_image_data and end+4==len(data),"Unexpected PNG suffix")
            ended=True
            break
        offset=end+4
    require(ended,"Incomplete PNG")
    # Deny unreviewed color profiles/metadata; no implicit conversion through ImageCms.
    require(not set(tracked)-{b"sRGB",b"gAMA",b"cHRM"}, "Unverified ICC, HDR or significant-bits color declaration")
    if b"sRGB" in tracked:
        require(tracked[b"sRGB"] in [bytes([i]) for i in range(4)]
                and tracked.get(b"gAMA",GAMMA)==GAMMA and tracked.get(b"cHRM",CHROMA)==CHROMA,
                "Conflicting sRGB, gamma or chromaticity")
        status="declared-srgb"
    else:
        require(not tracked,"Gamma/chromaticity alone do not establish sRGB")
        status="untagged"
    with Image.open(io.BytesIO(data)) as im:
        require(im.format=="PNG" and im.size==size and im.mode in ("RGB","RGBA") and im.n_frames==1,
                "Unexpected PNG decoder mode")
        require(im.getexif().get(274,1)==1,"Refuse an oriented or resized image")
        a=np.array(im)
    require(a.shape[2]==3 or np.all(a[...,3]==255),"Expected opaque RGB samples")
    return a[...,:3], status, digest(data)


def expected_swatches():
    x=np.arange(256,dtype=np.int32)
    return np.stack((np.stack((x,x,x),-1),np.stack((x,255-x,(73*x+29)%256),-1),
        np.stack(((17*x+55)%256,x,255-x),-1),np.stack((255-x,(151*x+1)%256,x),-1))).astype(np.uint8)


def swatch(path):
    samples,mode,sha=png(path,(256,4))
    errors=np.abs(samples.astype(np.int16)-expected_swatches().astype(np.int16))
    require(np.max(errors)==0,"WebGPU swatches were relabeled, resampled or transformed during PNG export")
    return dict(sha256=sha,metadata=mode,pixels=1024,exactRGBChannels=3072)


def live_transport(log_path, session, scene_context, probe_context, probe, capture):
    require(isinstance(log_path,Path) and log_path.is_file() and log_path.resolve()==log_path
            and 0<log_path.stat().st_size<=4_000_000,
            "Untagged PNG needs its pinned same-session browser capture log")
    log=json.loads(log_path.read_bytes())
    require(log["blocked"]==[] and log["errors"]==[],
            "Untagged PNG capture had a blocked network request or browser runtime error")
    renderers=[]
    for key in ("gpu","gpuAfter"):
        g=log[key]
        renderer=g["auxAttributes"]["glRenderer"]
        require(isinstance(renderer,str) and re.search(r"apple|metal",renderer,re.I) and not SOFTWARE.search(renderer)
                and any(x.get("vendorId")==0x106B for x in g["devices"])
                and g["featureStatus"]["webgpu"].startswith("enabled"),
                "Untagged PNG needs before/after physical Apple hardware WebGPU")
        renderers.append(renderer)
    require(renderers[0]==renderers[1],"The physical browser backend changed during the color witness")
    transport=log["colorTransport"]
    writes=transport["capturePNGSHA256s"]
    require(transport["sessionID"]==session and transport["probePNGSHA256"]==probe
            and transport["context"]==scene_context and transport["probeContext"]==probe_context
            and isinstance(writes,list) and 0<len(writes)<=180 and len(set(writes))==len(writes)
            and all(isinstance(x,str) and HEX256.fullmatch(x) for x in writes) and capture in writes,
            "Color witness and image are not bound to the same recorded CDP capture session")


def rgb(path, size, receipt=None, evidence=None, root=None, log_path=None):
    pixels,status,sha=png(path,size)
    if status=="declared-srgb":
        return pixels,"PNG sRGB declaration with no conflicting metadata"
    require(isinstance(receipt,dict) and isinstance(evidence,dict) and root is not None
            and receipt.get("renderer")=="WebGPU" and receipt.get("gpuCompleted") is True,
            "Untagged PNG: need original WebGPU canvas transport evidence, not a written assertion")
    proof=receipt.get("colorTransport")
    require(isinstance(proof,dict),"Untagged PNG has no same-capture canvas transport receipt")
    require(proof.get("protocol")==PROTOCOL and proof.get("capturePNGSHA256")==sha
            ==receipt.get("pngSHA256") and proof.get("captureDimensions")==list(size)
            and proof.get("rendererOutputColorSpace")=="srgb"
            and proof.get("captureMethod")=="HTMLCanvasElement.toBlob:image/png",
            "Color transport receipt is not bound to this completed drawable")
    observed=proof["context"]
    probe_context=proof["probeContext"]
    session=proof["sessionID"]
    require(isinstance(observed,dict)
            and set(observed)=={"colorSpace","toneMapping","format","alphaMode","viewFormats"}
            and observed["colorSpace"]=="srgb" and observed["toneMapping"]=="standard"
            and observed["format"] in ("bgra8unorm","rgba8unorm")
            and observed["alphaMode"] in ("opaque","premultiplied") and observed["viewFormats"]==[]
            and probe_context==observed and isinstance(session,str) and SESSION.fullmatch(session),
            "Unmatched scene and swatch WebGPU canvas configuration or live session")
    p=local_file(root,evidence["probePNG"],65_536)
    result=swatch(p)
    require(result["sha256"]==proof.get("probePNGSHA256")==evidence["probePNGSHA256"]
            and result["metadata"]=="untagged",
            "Calibration bytes or PNG tagging differ from the same capture path")
    live_transport(log_path,session,observed,probe_context,result["sha256"],sha)
    return pixels,"Bound untagged WebGPU sRGB canvas; all 3072 companion transport swatch codes exact"


def main():
    p=argparse.ArgumentParser(description=__doc__)
    modes=p.add_subparsers(dest="mode",required=True)
    modes.add_parser("swatch").add_argument("path",type=Path)
    g=modes.add_parser("scene-file")
    g.add_argument("path",type=Path)
    a=p.parse_args()
    if a.mode=="swatch":
        result=swatch(a.path)
    else:
        _,status,sha=png(a.path,(2000,1300))
        result=dict(sha256=sha,metadata=status,admitted=status=="declared-srgb")
    print(json.dumps(dict(result,sceneComparison=False)))


if __name__=="__main__":
    try:
        main()
    except (OSError,ValueError,TypeError,KeyError) as exc:
        raise SystemExit("Color not admitted: "+str(exc)) from None
