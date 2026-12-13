#!/usr/bin/env python3
"""Microprueba no destructiva, datos sintéticos, cliente único, sin sudo."""
import argparse
import json
import os
import pathlib
import resource
import sqlite3
import statistics
import tempfile
import time

def series(xs):
    ys = sorted(xs)
    return dict(n=len(ys), mediana_ms=round(statistics.median(ys), 3),
                p95_ms=round(ys[(len(ys)*95 + 99)//100 - 1], 3),
                max_ms=round(ys[-1], 3))

def run(root):
    with tempfile.TemporaryDirectory(prefix="slimbook-base-", dir=root) as directory:
        path = pathlib.Path(directory)
        usage = os.statvfs(path)
        if usage.f_bavail * usage.f_frsize < 256*1024**2:
            raise OSError("Se necesitan al menos 256 MiB disponibles")
        result = {"python": os.sys.version.split()[0], "sqlite": sqlite3.sqlite_version}
        # Medir retraso al despertar, no latencia gráfica ni del kernel en aislamiento.
        delays = []
        start = time.monotonic_ns()
        for i in range(1,151):
            target = start + i*10_000_000
            time.sleep(max(0,(target-time.monotonic_ns())/1e9))
            delays.append((time.monotonic_ns()-target)/1e6)
        result["despertar_cliente_ms"] = series(delays)
        txn, checks = [], []
        payload = os.urandom(2048)
        for it in range(5):
            with sqlite3.connect(path / f"synthetic{it}.db", isolation_level=None) as conn:
                mode = conn.execute("PRAGMA journal_mode=WAL").fetchone()
                if mode != ("wal",):
                    raise RuntimeError(f"No se pudo habilitar SQLite WAL: {mode!r}")
                conn.execute("PRAGMA synchronous=FULL")
                conn.execute("CREATE TABLE sample (id INTEGER PRIMARY KEY, payload BLOB)")
                for i in range(64):
                    start = time.monotonic_ns()
                    conn.execute("INSERT INTO sample(payload) VALUES (?)", (payload,))
                    txn.append((time.monotonic_ns()-start)/1e6)
                checks.append(conn.execute("PRAGMA integrity_check").fetchone()[0] == "ok" and
                              conn.execute("SELECT COUNT(*) FROM sample").fetchone()[0] == 64)
        result["sqlite_commit_wal_full_ms"] = series(txn)
        result["integridad_ok"] = all(checks)
        result["cpu_segundos"] = round(time.process_time(), 4)
        result["pico_rss_kib"] = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
        return result

if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--directorio", type=pathlib.Path, required=True,
                     help="Directorio de pruebas de un volumen local; no usar producción")
    args = cli.parse_args()
    result = run(args.directorio)
    print(json.dumps(result, indent=2))
    raise SystemExit(0 if result["integridad_ok"] else 1)
