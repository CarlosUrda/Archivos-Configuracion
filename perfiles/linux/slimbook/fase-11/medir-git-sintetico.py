#!/usr/bin/env python3
"""Metadatos y Git sintéticos, sólo scratch ext4/NVMe: 192×512 bytes propios."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import statistics
import subprocess
import tempfile
import time

def checked_dir(raw):
    p=Path(raw).resolve(strict=True)
    data=subprocess.check_output(
        ["findmnt","--noheadings","--raw","--output","FSTYPE,SOURCE,OPTIONS","--target",str(p)],
        text=True,timeout=2).split()
    if (len(data)!=3 or data[0]!="ext4"
            or not re.fullmatch(r"/dev/nvme\d+n\d+(?:p\d+)?(?:\[.*\])?",data[1])
            or "rw" not in data[2].split(",") or not p.is_dir()):
        raise ValueError("Se requiere directorio de pruebas ext4 sobre NVMe y rw")
    v=os.statvfs(p)
    if v.f_bavail*v.f_frsize < 256*1024**2:
        raise ValueError("Se requieren 256 MiB libres de margen")
    return p

def run(root):
    root=checked_dir(root)
    with tempfile.TemporaryDirectory(prefix="slimbook-pg002-git-",dir=root) as temp:
        dest=Path(temp)
        env={"PATH":"/usr/bin:/bin","HOME":temp,"LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1",
             "GIT_CONFIG_GLOBAL":"/dev/null","GIT_OPTIONAL_LOCKS":"0",
             "GIT_AUTHOR_NAME":"Synthetic","GIT_AUTHOR_EMAIL":"synthetic@example.invalid",
             "GIT_COMMITTER_NAME":"Synthetic","GIT_COMMITTER_EMAIL":"synthetic@example.invalid"}
        def git(*args):
            return subprocess.check_output(["/usr/bin/git","-c","core.hooksPath=/dev/null",*args],
                                           cwd=dest,env=env,timeout=3)
        git("init","-q","--template=")
        sample=dest/"sample"
        hashes=[]
        for i in range(192):
            rel=Path(f"d{i//12:02d}")/f"f{i:03d}.txt"
            path=sample/rel
            path.parent.mkdir(parents=True,exist_ok=True)
            data=hashlib.sha256(str(i).encode("ascii")).hexdigest().encode("ascii")*8
            path.write_bytes(data)
            hashes.append(hashlib.sha256(data).digest())
        git("add","--","sample")
        if len(git("ls-files","-z").split(b"\x00")[:-1]) != 192:
            raise RuntimeError("Índice sintético incompleto")
        tree=git("write-tree").decode("ascii").strip()
        head=git("commit-tree",tree,"-m","Synthetic isolated fixture").decode("ascii").strip()
        git("update-ref","HEAD",head)
        item=sample/"d00"/"f000.txt"
        same=item.read_bytes()
        expected_hash=hashlib.sha256(b"".join(hashes)).hexdigest()
        result={"clean":[],"dirty":[],"metadata_and_hash":[]}
        for rep in range(5):
            for mode in (("clean","dirty") if rep%2==0 else ("dirty","clean")):
                data=same if mode=="clean" else bytes([same[0]^1])+same[1:]
                item.write_bytes(data)
                start=time.monotonic_ns()
                status=git("status","--porcelain=v1","--untracked-files=all")
                result[mode].append(time.monotonic_ns()-start)
                if status != (b"" if mode=="clean" else b" M sample/d00/f000.txt\n"):
                    raise RuntimeError("Detección inesperada por Git")
            item.write_bytes(same)
            start=time.monotonic_ns()
            paths=sorted(sample.glob("*/*.txt"))
            actual=hashlib.sha256(b"".join(hashlib.sha256(p.read_bytes()).digest() for p in paths)).hexdigest()
            result["metadata_and_hash"].append(time.monotonic_ns()-start)
            if actual!=expected_hash or len(paths)!=192:
                raise RuntimeError("Identidad del fixture no comprobada")
        return {"archivos":192,"bytes_utiles_fixture":192*512,"fixture_sha256":expected_hash,
                "fs":"ext4","bus_almacenamiento":"nvme","muestras_ns":result,
                "mediana_ns":{key:statistics.median(v) for key,v in result.items()},
                "verificaciones_correctas":15,"version_git":git("--version").decode("ascii").strip()}

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--scratch",required=True)
    print(json.dumps(run(parser.parse_args().scratch),indent=2))

if __name__=="__main__":
    main()
