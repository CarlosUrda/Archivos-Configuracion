#!/usr/bin/env python3
"""Analyse one synthetic Wayland presentation JSONL trial, without OS changes."""
import argparse
import json
import math
import re
import sys

MAX_ROWS = 20_000
MAX_LINE = 4096
MAX_INT = (1 << 64) - 1
PERIOD_NUMERATOR_NS_MILLIHZ = 10**12
FLAGS = {"vsync", "hw_clock", "hw_completion", "zero_copy", "fixed_rate", "variable_rate"}


def unique(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"campo duplicado: {key}")
        result[key] = value
    return result


def line_object(line):
    row = json.loads(line.decode("utf-8"), object_pairs_hook=unique)
    if type(row) is not dict:
        raise ValueError("se esperaba un objeto JSON")
    return row


def check_keys(row, expected):
    if set(row) != set(expected.split()):
        raise ValueError("campos incorrectos")


def integer(v, key, low=0, high=MAX_INT):
    if type(v) is not int or not low <= v <= high:
        raise ValueError(f"entero fuera de dominio: {key}")
    return v


def token(v, key):
    if not isinstance(v, str) or re.fullmatch(r"[a-zA-Z0-9_-]{1,24}", v) is None:
        raise ValueError(f"identificador no portable: {key}")
    return v


def percentiles(ns):
    if not ns:
        return None
    data = sorted(ns)
    return {f"p{p}_ms": round(data[math.ceil(p * len(data) / 100) - 1] / 1e6, 6)
            for p in (50, 95, 99)}


def nominal_refresh_matches(refresh_ns, nominal_millihz):
    """Allow ±0.5 mHz in the header and at most one ns in the feedback."""
    if refresh_ns == 0:
        return False
    # Match the overlap of [T-1,T+1] and the periods of [f-.5,f+.5].
    # Doubled integer products avoid floating-point rounding at the edges.
    return ((refresh_ns - 1) * (2 * nominal_millihz - 1)
            <= 2 * PERIOD_NUMERATOR_NS_MILLIHZ
            <= (refresh_ns + 1) * (2 * nominal_millihz + 1))


def analyze(stream):
    def records():
        for number in range(1, MAX_ROWS + 2):
            line = stream.readline(MAX_LINE + 1)
            if not line:
                return
            if len(line) > MAX_LINE:
                raise ValueError(f"línea demasiado larga: {number}")
            yield line_object(line)
        if stream.read(1):
            raise ValueError("demasiadas filas")

    rows = records()
    meta = next(rows, None)
    if meta is None:
        raise ValueError("falta cabecera")
    base = "schema output nominal_millihz fixed_refresh submit_clock_matches"
    tagged = "pacing" in meta or "max_pending_feedbacks" in meta
    check_keys(meta, base + (" pacing max_pending_feedbacks" if tagged else ""))
    if tagged:
        pacing = meta["pacing"]
        if pacing not in ("feedback", "frame"):
            raise ValueError("ritmo de emisión desconocido")
        peak = integer(meta["max_pending_feedbacks"], "max_pending_feedbacks",
                       1, 1 if pacing == "feedback" else 3)
    integer(meta["schema"], "schema", 1, 1)
    output = token(meta["output"], "output")
    nominal = integer(meta["nominal_millihz"], "nominal_millihz", 10_000, 1_000_000)
    if type(meta["fixed_refresh"]) is not bool or type(meta["submit_clock_matches"]) is not bool:
        raise ValueError("se esperaban booleanos en cabecera")
    nominal_verified = meta["fixed_refresh"]
    counters = dict(rows=0, presented=0, discarded=0, discarded_target=0, otra_salida=0, ambiguas=0, sin_salida=0)
    intervals, latency, send_intervals = [], [], []
    previous_target_submit = None
    previous_submission = previous_presented = last_epoch = None
    for row in rows:
        kind = row.get("kind")
        if kind == "presented":
            check_keys(row, "commit kind outputs output_epoch submit_ns presented_ns refresh_ns seq flags")
        elif kind == "discarded":
            check_keys(row, "commit kind outputs output_epoch submit_ns")
        else:
            raise ValueError("tipo de resultado desconocido")
        counters["rows"] += 1
        if integer(row["commit"], "commit", 1) != counters["rows"]:
            raise ValueError("faltan commits o están repetidos/desordenados")
        submit = integer(row["submit_ns"], "submit_ns")
        epoch = integer(row["output_epoch"], "output_epoch")
        if previous_submission is not None and submit < previous_submission:
            raise ValueError("orden temporal de envío incorrecto")
        if last_epoch is not None and epoch < last_epoch:
            raise ValueError("época de salida decreciente")
        if epoch != last_epoch:
            previous_presented = previous_target_submit = None
        previous_submission, last_epoch = submit, epoch
        outputs = row["outputs"]
        if not isinstance(outputs, list) or len(outputs) > 16:
            raise ValueError("outputs debe contener hasta 16 alias")
        valid = [token(item, "outputs") for item in outputs]
        if len(set(valid)) != len(valid):
            raise ValueError("salida duplicada")
        target = valid == [output]
        if tagged:
            if target and previous_target_submit is not None:
                send_intervals.append(submit - previous_target_submit)
            previous_target_submit = submit if target else None
        if kind == "discarded":
            counters["discarded"] += 1
            counters["discarded_target"] += int(target)
            previous_presented = None
            continue
        flags = row["flags"]
        if (not isinstance(flags, list) or len(flags) > len(FLAGS)
                or any(not isinstance(item, str) or item not in FLAGS for item in flags)
                or len(set(flags)) != len(flags)
                or {"fixed_rate", "variable_rate"} <= set(flags)):
            raise ValueError("flags de presentación inválidos")
        presented = integer(row["presented_ns"], "presented_ns")
        refresh = integer(row["refresh_ns"], "refresh_ns", 0, (1 << 32) - 1)
        integer(row["seq"], "seq")
        if meta["submit_clock_matches"] and presented < submit:
            raise ValueError("presentación anterior al envío en el mismo reloj")
        if not target:
            counters["sin_salida" if not valid else "ambiguas" if len(valid) > 1 else "otra_salida"] += 1
            previous_presented = None
            continue
        counters["presented"] += 1
        if "variable_rate" in flags and meta["fixed_refresh"]:
            raise ValueError("feedback VRR contradice la hipótesis de frecuencia fija")
        nominal_verified = nominal_verified and nominal_refresh_matches(refresh, nominal)
        if previous_presented is not None:
            if presented < previous_presented:
                raise ValueError("presentaciones desordenadas dentro de un segmento")
            intervals.append(presented - previous_presented)
        previous_presented = presented
        if meta["submit_clock_matches"]:
            latency.append(presented - submit)
    if tagged and peak > counters["rows"]:
        raise ValueError("pico de feedbacks superior al número de commits resueltos")
    if not counters["presented"]:
        raise ValueError("sin presentaciones atribuibles a la salida")
    report = {"schema": 1, "output": output, "nominal_millihz": nominal,
            "counts": counters, "interval_count": len(intervals),
            "intervals": percentiles(intervals),
            "submit_to_present": percentiles(latency),
            "nominal_late_intervals_proxy": (sum(2 * ns * nominal > 3 * PERIOD_NUMERATOR_NS_MILLIHZ for ns in intervals)
                                             if intervals and nominal_verified else None)}
    if tagged:
        report.update(pacing=pacing, max_pending_feedbacks=peak,
                      attributed_submit_interval_count=len(send_intervals),
                      attributed_submit_intervals=percentiles(send_intervals))
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("jsonl", help="registro sintético con el esquema documentado")
    args = parser.parse_args()
    try:
        with open(args.jsonl, "rb") as stream:
            report = analyze(stream)
        print(json.dumps(report, ensure_ascii=False, sort_keys=True))
    except (OSError, ValueError, RecursionError) as error:
        print(f"presentacion: {error}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
