"""Generate an artificial trial with no host-dependent data."""
import json


def cabecera(**overrides):
    return {"schema": 1, "output": "LCD", "nominal_millihz": 165_000,
            "fixed_refresh": True, "submit_clock_matches": True} | overrides


def presentado(commit, ms, **overrides):
    return {"commit": commit, "kind": "presented", "outputs": ["LCD"],
            "output_epoch": 0, "submit_ns": (ms - 2) * 1_000_000,
            "presented_ns": ms * 1_000_000, "refresh_ns": 6_060_606,
            "seq": 0, "flags": ["vsync", "hw_clock", "hw_completion"]} | overrides


def descartado(commit, ms):
    return {"commit": commit, "kind": "discarded", "outputs": ["LCD"],
            "output_epoch": 0, "submit_ns": ms * 1_000_000}


def rows():
    return [cabecera(), presentado(1, 100), presentado(2, 106),
            presentado(3, 118), descartado(4, 120), presentado(5, 130),
            presentado(6, 136, outputs=["LCD", "EXT"]), presentado(7, 142),
            presentado(8, 148, output_epoch=1), presentado(9, 154, output_epoch=1)]


def encode(values):
    return "".join(json.dumps(value, separators=(",", ":"), sort_keys=True) + "\n"
                   for value in values).encode()


if __name__ == "__main__":
    import sys
    sys.stdout.buffer.write(encode(rows()))
