#!/usr/bin/env python3
"""Inventory the exact pinned original's raw npm tarballs without installing or using the network."""
import argparse
import base64
from collections import Counter
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess

import yaml

PIN="522c6550e0181cd64bef41434d4a724f6037a105"
LOCK_SHA="f99af2357da68735947fedc31313def2ee82c5da660a0ee7b8dc17d18fde5f5a"
TOOL="pnpm@12.21.0"
PLATFORM={
    "linux-x64-glibc":dict(os="linux",cpu="x64",libc="glibc"),
    "darwin-arm64":dict(os="darwin",cpu="arm64",libc=None),
}
MAX_ARCHIVE=256*1024*1024


def require(ok,message):
    if not ok:
        raise ValueError(message)


def sha512_sri(value):
    require(isinstance(value,str) and value.startswith("sha512-"),"Expected exact SHA-512 integrity")
    digest=base64.b64decode(value.removeprefix("sha512-"),validate=True)
    require(len(digest)==64 and value=="sha512-"+base64.b64encode(digest).decode("ascii"),"Malformed SHA-512 integrity")
    return digest


def fits(cfg,target):
    for dim,current in target.items():
        options=cfg.get(dim,[])
        require(isinstance(options,list) and all(isinstance(v,str) for v in options),"Malformed platform list")
        positives={x for x in options if not x.startswith("!")}
        excludes={x[1:] for x in options if x.startswith("!")}
        if current in excludes or positives and current not in positives:
            return False
    return True


def load(locked,platform):
    require(hashlib.sha256(locked).hexdigest()==LOCK_SHA,"Refuse unpinned original lockfile")
    docs=list(yaml.safe_load_all(locked))
    require(len(docs)==2 and [len(x["packages"]) for x in docs]==[16,328],"Wrong split tool/app lockfile")
    require(docs[0]["importers"]["."]["packageManagerDependencies"]["pnpm"]==
            {"specifier":"12.21.0","version":"12.21.0"},"Wrong package manager version")
    require(all(x["lockfileVersion"]=="9.0" for x in docs),"Unexpected lockfile version")
    result=[]
    tarballs=set()
    for phase,doc in zip(("tool","app"),docs):
        for label,cfg in sorted(doc["packages"].items()):
            require(re.fullmatch(r"(?:@[a-z0-9_.-]+/)?[a-z0-9_.-]+@[0-9][0-9A-Za-z.+-]+",label),
                    "Refuse upstream reference not pinned by an ordinary npm package version")
            require(set(cfg["resolution"])=={"integrity"},"Non-registry dependency location not approved")
            if not fits(cfg,PLATFORM[platform]):
                continue
            sri=cfg["resolution"]["integrity"]
            raw=sha512_sri(sri)
            filename=raw.hex()+".tgz"
            require(filename not in tarballs,"Ambiguous duplicate archive identity")
            tarballs.add(filename)
            result.append(dict(package=label,phase=phase,integrity=sri,archive=filename))
    expected_app=225 if platform=="linux-x64-glibc" else 226
    require(Counter(x["phase"] for x in result)=={"tool":2,"app":expected_app},"Unexpected platform closure")
    require(any(x["phase"]=="tool" and x["package"]==TOOL for x in result) and
            all(any(x["phase"]=="app" and x["package"]==name for x in result)
                for name in ["three@0.187.0","vite@8.4.1","typescript@5.9.3"]),
            "Wrong original renderer/build dependency versions")
    return result


def archive_status(root,row):
    path=root/row["archive"]
    try:
        info=path.lstat()
    except FileNotFoundError:
        return "missing"
    if not stat.S_ISREG(info.st_mode) or path.resolve()!=path or not 0<info.st_size<=MAX_ARCHIVE:
        return "invalid"
    sha=hashlib.sha512()
    try:
        fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
        with os.fdopen(fd,"rb") as f:
            before=os.fstat(f.fileno())
            if (before.st_dev,before.st_ino,before.st_size)!=(info.st_dev,info.st_ino,info.st_size):
                return "invalid"
            remaining=before.st_size
            while remaining:
                data=f.read(min(1024*1024,remaining))
                if not data:
                    return "invalid"
                remaining-=len(data)
                sha.update(data)
            after=os.fstat(f.fileno())
            if f.read(1) or (before.st_size,before.st_mtime_ns)!=(after.st_size,after.st_mtime_ns):
                return "invalid"
    except OSError:
        return "invalid"
    return "verified" if sha.digest()==sha512_sri(row["integrity"]) else "invalid"


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--platform",choices=sorted(PLATFORM),default="linux-x64-glibc")
    p.add_argument("--archives",type=Path,help="read-only, content-addressed raw .tgz evidence, not a pnpm store")
    p.add_argument("--include-exact-files",action="store_true",help="show all pinned names, hash IDs and optional checks")
    a=p.parse_args()
    git=subprocess.run(["git","show",f"{PIN}:pnpm-lock.yaml"],capture_output=True,check=True)
    result=load(git.stdout,a.platform)
    verified=None
    if a.archives is not None:
        root=a.archives.absolute()
        require(root.is_dir() and not root.is_symlink() and root==root.resolve(),"Use a regular absolute staging directory")
        verified=Counter()
        for row in result:
            row["archiveStatus"]=archive_status(root,row)
            verified[row["archiveStatus"]]+=1
    app_count=sum(x["phase"]=="app" for x in result)
    report=dict(source=PIN,lockSHA256=LOCK_SHA,platform=a.platform,packageManager=TOOL,
                toolArchives=len(result)-app_count,appArchives=app_count,archiveStatus=verified,
                rawArchivesComplete=(verified is not None and verified["verified"]==len(result)),
                pnpmStoreVerified=False,browserBundleBuilt=False,webGPURun=False,networkRequests=0)
    if a.include_exact_files:
        report["entries"]=result
    print(json.dumps(report,indent=2))


if __name__=="__main__":
    main()
