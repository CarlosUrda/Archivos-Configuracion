"""Compare pacing over two private protocol fixtures. Requires no live desktop."""
import argparse
import json
from pathlib import Path
import select
import subprocess
import sys
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("build_dir", type=Path)
parser.add_argument("analyzer", type=Path)
args = parser.parse_args()
client = args.build_dir.resolve(strict=True) / "capturar-presentacion"
server = args.build_dir.resolve(strict=True) / "compositor-prueba"
analyzer = args.analyzer.resolve(strict=True)


def run(mode):
    with tempfile.TemporaryDirectory(prefix="wayland-ritmo-") as directory:
        env = {"XDG_RUNTIME_DIR": directory, "LC_ALL": "C.UTF-8"}
        with subprocess.Popen([server, "slow"], env=env, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, text=True) as proc:
            try:
                assert select.select([proc.stdout], [], [], 3)[0]
                assert proc.stdout.readline() == "lista\n"
                env["WAYLAND_DISPLAY"] = "prueba-wayland"
                capture = subprocess.run(
                    [client, "--salida", "PRUEBA-1", "--segundos", "1",
                     "--espera", "1", "--ritmo", mode],
                    env=env, text=True, capture_output=True, timeout=9,
                )
                assert capture.returncode == 0, capture.stderr
                trace = Path(directory) / "captura.jsonl"
                trace.write_text(capture.stdout, encoding="utf-8")
                rows = [json.loads(line) for line in capture.stdout.splitlines()]
                assert rows[3]["kind"] == "discarded" and rows[3]["commit"] == 3
                assert all(row["seq"] == 0 for row in rows[1:] if row["kind"] == "presented")
                assert "PRUEBA-1" not in capture.stdout
                result = subprocess.run([sys.executable, "-B", analyzer, trace],
                                        text=True, capture_output=True, check=True)
                data = json.loads(result.stdout)
                assert data["pacing"] == mode
                assert data["counts"]["discarded_target"] == 1
                assert data["counts"]["presented"] >= 7
                return data
            finally:
                proc.terminate()
                proc.wait(timeout=3)


feedback, frame = run("feedback"), run("frame")
assert feedback["max_pending_feedbacks"] == 1
assert 2 <= frame["max_pending_feedbacks"] <= 3
assert frame["counts"]["presented"] > feedback["counts"]["presented"] * 1.35
assert frame["attributed_submit_intervals"]["p50_ms"] < feedback["attributed_submit_intervals"]["p50_ms"]
for data in (feedback, frame):
    print(data["pacing"], data["counts"]["presented"], data["max_pending_feedbacks"],
          data["attributed_submit_intervals"]["p50_ms"])
