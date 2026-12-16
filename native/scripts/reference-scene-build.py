#!/usr/bin/env python3
"""Offline check of the scenery adapter build, independent of pixel/grader checks."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import tarfile

ORIGINAL="522c6550e0181cd64bef41434d4a724f6037a105"
COMMIT="242b4a4da5878c2732db9b40eceb11e7d46d3243"
BUILD="da4e415d-8cbc-4b71-a99e-8e8fc3abbff6"
LOCK="f99af2357da68735947fedc31313def2ee82c5da660a0ee7b8dc17d18fde5f5a"
ARCHIVE="3f41697594dc88d9fbdb18f380a8d5cc1ab13f86e1a2f24a7d1850f40ebbd165"
PROVENANCE="ad7bd57db10789d4752df21b8b1e85be9c247ebd5a7c753d44f3841969a38e36"
CAPSULE="8fe11358605b5c5dcedbbb870274c625d11d1e96af6c0194c47ac21f304f629c"
SHOT={"inlet-shore","ridge-light","golden-sky","upward-daylight"}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def pinned(path, size, expected):
    path=path.absolute()
    require(path.resolve()==path and path.is_file() and path.stat().st_size==size,
            "Expected a regular file with the exact witnessed size")
    with path.open("rb") as f:
        raw=f.read(size+1)
    require(len(raw)==size and hashlib.sha256(raw).hexdigest()==expected,
            "Reference release hash mismatch: "+path.name)
    return raw


def release(provenance, archive):
    receipt=json.loads(pinned(provenance,8355,PROVENANCE))
    content=pinned(archive,1085296,ARCHIVE)
    require(receipt["original"]==ORIGINAL and receipt["buildMode"]=="paired-lofoten-scenery" and
            receipt["context"]=={"commit":COMMIT,"buildUUID":BUILD} and
            receipt["lockSHA256"]==LOCK and receipt["node"]=="v24.22.1" and receipt["pnpm"]=="12.21.0" and
            receipt["archive"]==dict(path="/tailfin-webgpu-reference.tar.gz",sha256=ARCHIVE,
                                     size=len(content),memberCount=42) and
            all(receipt[k] is False for k in ("aircraft","scenery","privateInputs","renderVerified")),
            "Unsupported comparison artifact")
    # Parse, never extract or execute. The digest above pins uncompressed
    # size and all code (including the no-airframe selection guard).
    with tarfile.open(mode="r:gz",fileobj=io.BytesIO(content)) as tar:
        members=tar.getmembers()
        names={m.name for m in members}
        require(len(members)==len(names)==42 and sum(m.size for m in members)==3749703 and
                {"./index.html","./LICENSE","./bundled-licenses.json"}<=names and
                {m.name for m in members if m.isdir()}=={".","./assets"} and
                all(m.isdir() or (m.isfile() and (m.name in {"./index.html","./LICENSE","./bundled-licenses.json"}
                    or re.fullmatch(r"\./assets/[\w.-]+\.(?:js|mjs|css|wasm)",m.name))) for m in members),
                "Archive layout differs from admitted public code")
    return {"context":receipt["context"],"archive":receipt["archive"]}


def bind(release_info, operator_proof, shot, completion_sha):
    require(shot in SHOT and re.fullmatch("[0-9a-f]{64}",completion_sha) and
            operator_proof==dict(**release_info,shot=shot,capsuleSHA256=CAPSULE,
                                 completionSHA256=completion_sha),
            "Offline completion is not for this shot, reference build and local capsule")


if __name__=="__main__":
    args=argparse.ArgumentParser(description=__doc__)
    args.add_argument("provenance",type=Path)
    args.add_argument("archive",type=Path)
    a=args.parse_args()
    try:
        print(json.dumps(dict(**release(a.provenance,a.archive),scope="release bytes only",
                             renderVerified=False,stockProviderCoverage=False)))
    except (OSError,ValueError,KeyError,TypeError,tarfile.TarError) as exc:
        raise SystemExit("Reference not admitted: "+str(exc)) from None
