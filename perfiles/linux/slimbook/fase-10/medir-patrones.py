#!/usr/bin/env python3
"""Micropruebas de C y Python. Sin datos reales, dos CPU/trabajadores como máximo."""
import argparse
import concurrent.futures as cf
import json
import multiprocessing as mp
import os
from pathlib import Path
import pickle
import shutil
import statistics
import subprocess
import sys
import tempfile
import time

C_CASES = ("shared", "batched", "private", "packed", "aligned", "rows", "cols")
CPU_CASES = ("serial", "threads", "processes")
IPC_CASES = ("per-item", "batches")

def read(path):
    return Path(path).read_text().strip()

def cpu_mask(value):
    """Normaliza las listas sysfs (p. ej. 0-1,8,9) como conjuntos."""
    cpus = set()
    for part in value.split(","):
        left, sep, right = part.partition("-")
        start, end = int(left), int(right if sep else left)
        if not 0 <= start <= end <= 65535:
            raise ValueError("Intervalo de CPU inválido")
        cpus.update(range(start, end + 1))
    return frozenset(cpus)

def choose_pair(sysfs=Path("/sys/devices/system/cpu")):
    topo = {}
    for cpu in sorted(os.sched_getaffinity(0)):
        root = sysfs / f"cpu{cpu}"
        try:
            siblings = cpu_mask(read(root / "topology/thread_siblings_list"))
            l3 = set()
            for index in (root / "cache").glob("index[0-9]*"):
                if int(read(index / "level")) != 3:
                    continue
                domain = cpu_mask(read(index / "shared_cpu_list"))
                line = int(read(index / "coherency_line_size"))
                l3.add((domain, line))
            if len(l3) != 1:
                continue
            domain, line = next(iter(l3))
            if line == 64 and cpu in siblings and siblings <= domain:
                topo[cpu] = siblings, domain
        except (OSError, ValueError):
            # Una CPU sin evidencia completa no permite acreditar un par.
            continue
    for a, (siblings_a, domain_a) in topo.items():
        for b, (siblings_b, domain_b) in topo.items():
            if a < b and domain_a == domain_b and not siblings_a & siblings_b:
                return a, b
    raise RuntimeError("No hay dos núcleos físicos accesibles con L3 común acreditado y línea de 64 bytes")

def scalar(job):
    start,n = job
    x=start
    total=0
    for _ in range(n):
        x=(1664525*x+1013904223)&0xffffffff
        total+=x>>24
    return total

def sum_batch(values):
    return sum(values)

def ping(value):
    return value

def measured(fn):
    start=time.monotonic_ns()
    v=fn()
    return time.monotonic_ns()-start,v

def record(out, name, ns, value, expected):
    if value != expected:
        raise RuntimeError(f"Suma errónea: {name}")
    out.setdefault(name,[]).append(ns)

def run(reps):
    a,b=choose_pair()
    cc=shutil.which("cc")
    if not cc:
        raise RuntimeError("No se encontró cc")
    c={}
    with tempfile.TemporaryDirectory(prefix="pg002-") as directory:
        exe=Path(directory)/"patrones"
        subprocess.run([cc,"-std=c11","-O2","-Wall","-Wextra","-Werror","-pthread",
                        str(Path(__file__).with_name("patrones.c")),"-o",str(exe)],
                       check=True,timeout=10)
        values={}
        for i in range(reps):
            order=C_CASES if i%2==0 else C_CASES[::-1]
            for m in order:
                row=json.loads(subprocess.check_output([exe,m,str(a),str(b)],text=True,timeout=2))
                group="localidad" if m in ("rows","cols") else "contadores"
                expected=values.setdefault(group,row["expected"])
                if row["expected"]!=expected:
                    raise RuntimeError("Los casos C no trabajan sobre los mismos datos")
                record(c,m,row["ns"],row["sum"],expected)
    cpu,ipc={},{}
    jobs=((31,220000),(91,220000))
    expected=sum(map(scalar,jobs))
    items=tuple((x*31337+123)&0xffff for x in range(256))
    batches=tuple(items[i:i+32] for i in range(0,len(items),32))
    old=os.sched_getaffinity(0)
    os.sched_setaffinity(0,{a,b})
    try:
        # spawn hace visible el coste de arranque y evita heredar memoria del padre.
        with cf.ThreadPoolExecutor(2) as threads, cf.ProcessPoolExecutor(2,mp_context=mp.get_context("spawn")) as procs:
            start=time.monotonic_ns()
            if list(procs.map(ping,range(2))) != [0,1]:
                raise RuntimeError("Error de arranque del pool")
            start_pool_ns=time.monotonic_ns()-start
            operations={
                "serial":lambda:sum(map(scalar,jobs)),
                "threads":lambda:sum(threads.map(scalar,jobs)),
                "processes":lambda:sum(procs.map(scalar,jobs)),
                "per-item":lambda:sum(procs.map(ping,items,chunksize=1)),
                "batches":lambda:sum(procs.map(sum_batch,batches,chunksize=1)),
            }
            for i in range(reps):
                for name in (CPU_CASES+IPC_CASES if i%2==0 else (CPU_CASES+IPC_CASES)[::-1]):
                    ns,value=measured(operations[name])
                    record(cpu if name in CPU_CASES else ipc,name,ns,value,
                           expected if name in CPU_CASES else sum(items))
    finally:
        os.sched_setaffinity(0,old)
    def table(d):
        return {k:{"muestras_ns":v,"mediana_ns":statistics.median(v),
                   "min_ns":min(v),"max_ns":max(v)} for k,v in sorted(d.items())}
    return {"muestras":reps,"kernel":os.uname().release,"python":sys.version.split()[0],
            "gil":getattr(sys,"_is_gil_enabled",lambda:None)(),
            "compilador":subprocess.check_output([cc,"--version"],text=True,timeout=2).splitlines()[0],
            "afinidad":{"fisicos_distintos":True,"l3_compartido":True,"trabajadores_max":2},
            "c":table(c),"python_cpu":table(cpu),"python_ipc":table(ipc),
            "primer_envio_pool_ns":start_pool_ns,
            "ipc_pickle_payload_bytes_sin_envoltura":{
                "por_elemento":sum(len(pickle.dumps(x)) for x in items),
                "lotes":sum(len(pickle.dumps(x)) for x in batches),
            },
            "sumas":{"c":values,"python_cpu":expected,"python_ipc":sum(items)}}

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repeticiones",type=int,choices=(2,3,5),default=3)
    print(json.dumps(run(parser.parse_args().repeticiones),indent=2))

if __name__=="__main__":
    main()
