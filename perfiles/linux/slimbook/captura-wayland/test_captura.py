"""Private socket integration tests. Never connects to an actual user session."""
import argparse
import json
import os
from pathlib import Path
import select
import subprocess
import sys
import tempfile
import time

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("build_dir", type=Path)
parser.add_argument("analyzer", type=Path)
args = parser.parse_args()
client = args.build_dir.resolve() / "capturar-presentacion"
server = args.build_dir.resolve() / "compositor-prueba"
analyzer = args.analyzer.resolve(strict=True)


def call(env, output, timeout=9):
    return subprocess.run([client, "--salida", output, "--segundos", "1",
                           "--espera", "1", "--frecuencia-fija-verificada"],
                          env=env, text=True, capture_output=True, timeout=timeout)


def run(private, hang=False):
    # No inherited session handles or implicit socket names enter the test.
    env = {"XDG_RUNTIME_DIR": str(private), "LC_ALL": "C.UTF-8"}
    bad = call(env, "PRUEBA-1")
    assert bad.returncode == 2 and not bad.stdout
    print("OK sin sesión: rechazo, sin salida")
    with subprocess.Popen([server] + (["hang"] if hang else []), env=env,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) as proc:
        try:
            readable, _, _ = select.select([proc.stdout], [], [], 3)
            assert readable and proc.stdout.readline() == "lista\n"
            env["WAYLAND_DISPLAY"] = "prueba-wayland"
            if not hang:
                wrong = call(env, "PRUEBA-2")
                assert wrong.returncode == 2 and not wrong.stdout
                print("OK conector incorrecto: rechazo, sin salida")
            start = time.monotonic()
            result = call(env, "PRUEBA-1")
            if hang:
                assert result.returncode == 2 and not result.stdout
                assert time.monotonic() - start < 8
                print("OK feedback inconcluso: timeout, sin salida parcial")
                return
            assert result.returncode == 0, result.stderr
            trace = private / "captura.jsonl"
            trace.write_text(result.stdout, encoding="utf-8")
            assert "PRUEBA-1" not in result.stdout
            report = subprocess.run([sys.executable, "-B", analyzer, trace],
                                    text=True, capture_output=True, check=True)
            data = json.loads(report.stdout)
            assert data["counts"]["presented"] >= 20
            assert data["counts"]["discarded_target"] == 1
            assert data["counts"]["rows"] == data["counts"]["presented"] + 1
            assert data["interval_count"] == data["counts"]["presented"] - 2
            assert data["nominal_millihz"] == 165_000
            assert data["submit_to_present"]["p95_ms"] > 0
            print(f"OK compositor aislado → C → JSONL → analizador: {data['counts']}")
        finally:
            proc.terminate()
            proc.wait(timeout=3)


with tempfile.TemporaryDirectory(prefix="wayland-prueba-") as directory:
    run(Path(directory))
with tempfile.TemporaryDirectory(prefix="wayland-prueba-") as directory:
    run(Path(directory), hang=True)


def target_mode(private, variant, expect_success):
    env = {"XDG_RUNTIME_DIR": str(private), "LC_ALL": "C.UTF-8"}
    with subprocess.Popen([server, variant], env=env, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, text=True) as proc:
        try:
            readable, _, _ = select.select([proc.stdout], [], [], 3)
            assert readable and proc.stdout.readline() == "lista\n"
            env["WAYLAND_DISPLAY"] = "prueba-wayland"
            changed = call(env, "PRUEBA-1")
            readable, _, _ = select.select([proc.stdout], [], [], 3)
            assert readable and proc.stdout.readline() == "evento-objetivo\n", variant
            if expect_success:
                assert changed.returncode == 0, (variant, changed.stderr)
                trace = [json.loads(row) for row in changed.stdout.splitlines()]
                assert trace[0]["nominal_millihz"] == 165_000
                assert len(trace) > 20
            else:
                assert changed.returncode == 2 and not changed.stdout, variant
            print(f"OK lote wl_output {variant}: rc={changed.returncode}, stdout={bool(changed.stdout)}")
        finally:
            proc.terminate()
            proc.wait(timeout=3)


for variant, expect_success in (("resolution", False), ("refresh", False), ("scale", False),
                                ("repeat", True), ("atomic", True), ("incomplete", False)):
    with tempfile.TemporaryDirectory(prefix="wayland-modo-") as directory:
        target_mode(Path(directory), variant, expect_success)
