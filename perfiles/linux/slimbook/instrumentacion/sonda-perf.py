#!/usr/bin/env python3
"""Consulta capacidades de perf con /usr/bin/true; no genera carga ni cambia el host."""
import argparse
import json
import os
import pathlib
import re
import shutil
import subprocess

PERF_FIELDS = {
    "CONFIG_ZEN_INTERACTIVE", "CONFIG_SCHED_ALT", "CONFIG_SCHED_PDS",
    "CONFIG_SCHED_BMQ", "CONFIG_SCHED_CLASS_EXT", "CONFIG_HZ",
    "CONFIG_NO_HZ_IDLE", "CONFIG_NO_HZ_FULL", "CONFIG_PREEMPT",
    "CONFIG_PREEMPT_LAZY", "CONFIG_PREEMPT_DYNAMIC", "CONFIG_PSI",
    "CONFIG_PSI_DEFAULT_DISABLED", "CONFIG_PERF_EVENTS", "CONFIG_CGROUP_PERF",
    "CONFIG_X86_MSR", "CONFIG_X86_AMD_PSTATE", "CONFIG_X86_AMD_PSTATE_DEFAULT_MODE",
}

def read(path):
    try:
        return pathlib.Path(path).read_text().strip()
    except OSError:
        return None

def cfg(data):
    if data is None:
        return None
    d = dict.fromkeys(sorted(PERF_FIELDS))
    for line in data.splitlines():
        enabled = re.fullmatch(r"(CONFIG_[A-Z0-9_]+)=(y|m|n|\d+)", line)
        disabled = re.fullmatch(r"# (CONFIG_[A-Z0-9_]+) is not set", line)
        if enabled and enabled[1] in d:
            d[enabled[1]] = enabled[2]
        elif disabled and disabled[1] in d:
            d[disabled[1]] = "n"
    return d

def parse_perf(data):
    rows = []
    for line in data.splitlines():
        p = line.split(";")
        if len(p) < 5 or not re.fullmatch(r"[a-z0-9_/:-]+", p[2]):
            continue
        value = p[0].strip()
        if re.fullmatch(r"(?:\d+(?:\.\d+)?|<not counted>|<not supported>)", value):
            rows.append(dict(event=p[2], value=value, unit=p[1],
                             counter_runtime_ns=p[3], counter_running_percent=p[4]))
        else:
            # La fila cuenta para la cardinalidad, pero no se publica su valor arbitrario.
            rows.append(dict(event=p[2], value=None, unit="",
                             counter_runtime_ns="", counter_running_percent=""))
    return rows

def classify(error):
    s = error.lower()
    if "invalid event" in s and "per-thread mode" in s:
        return "not_per_thread"
    if "invalid argument" in s:
        return "invalid_argument"
    if any(x in s for x in ("limited", "permission denied", "not permitted", "no permission")):
        return "permission_or_policy"
    return "failed_other"

def probe(perf, events, scope=()):
    if not perf or not os.access("/usr/bin/true", os.X_OK):
        return {"result":"missing_tool"}
    # Solo variables de entorno de formato; no se ejecuta shell ni código recibido.
    argv = [perf, "stat", "--no-big-num", "-x", ";", *scope, "-e", events, "--", "/usr/bin/true"]
    try:
        result = subprocess.run(argv, capture_output=True, check=False,
                                timeout=3, text=True, env={**os.environ,"LC_ALL":"C"})
    except subprocess.TimeoutExpired:
        return {"result":"timeout"}
    except OSError:
        return {"result":"exec_failed"}
    rows = parse_perf(result.stderr)
    def canonical(event):
        # perf puede añadir el modificador u por política al nombre de un alias PMU.
        return event[:-1] if event.endswith("/u") else event
    requested = events.split(",")
    valid_rows = []
    for row in rows:
        runtime = row["counter_runtime_ns"].strip()
        percent = row["counter_running_percent"].strip()
        valid = (row["value"] is not None and not row["value"].startswith("<")
                 and re.fullmatch(r"[0-9]+", runtime) is not None
                 and any(c != "0" for c in runtime)
                 and re.fullmatch(r"[0-9]+(?:\.[0-9]+)?", percent) is not None
                 and 0 < float(percent) <= 100)
        row["valid_measurement"] = valid
        if valid:
            valid_rows.append(row)
    observed = [canonical(row["event"]) for row in rows]
    usable = (len(observed) == len(requested) == len(set(requested))
              and set(observed) == set(requested))
    usable = usable and len(valid_rows) == len(rows)
    state = "counted" if result.returncode == 0 and usable else (
        "uncounted_or_unsupported" if result.returncode == 0 else classify(result.stderr))
    coverage = min(float(row["counter_running_percent"]) for row in valid_rows) if state == "counted" else None
    return {"result":state, "returncode":result.returncode, "rows":rows,
            "minimum_running_percent":coverage}


def package_configs():
    rows = {}
    for p in sorted(pathlib.Path("/boot").glob("config-*")):
        if re.fullmatch(r"config-[0-9A-Za-z._+-]+", p.name):
            rows[p.name[7:]] = cfg(read(p))
    return rows

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--msr-system-wide", action="store_true",
                        help="también comprueba MSR sobre un CPU durante un true; no identifica procesos")
    args = parser.parse_args()
    perf = shutil.which("perf")
    scope = min(os.sched_getaffinity(0))
    alias_dir = pathlib.Path("/sys/bus/event_source/devices/msr/events")
    aliases = [a for a in ("aperf","mperf","tsc","irperf") if (alias_dir/a).exists()]
    msr = {}
    for a in aliases:
        if a == "irperf":
            continue
        msr[a] = {"per_thread":probe(perf,f"msr/{a}/")}
        if args.msr_system_wide:
            msr[a]["one_cpu"] = probe(perf,f"msr/{a}/",("-a","-C",str(scope)))
    flags_line = next((x for x in (read("/proc/cpuinfo") or "").splitlines()
                       if x.partition(":")[0].strip() == "flags"), "")
    flags = set(flags_line.partition(":")[2].split())
    print(json.dumps({
        "kernel":os.uname().release, "configs":package_configs(),
        "perf_event_paranoid":read("/proc/sys/kernel/perf_event_paranoid"),
        "available_cpu_events": {
            event:(pathlib.Path("/sys/bus/event_source/devices/cpu/events") / event).exists()
            for event in ("cpu-cycles","instructions","cache-references","cache-misses")},
        "cpu_flags_aperfmperf_constant_nonstop":sorted(flags & {"aperfmperf","constant_tsc","nonstop_tsc"}),
        "msr_pmu_aliases":aliases, "msr_device_visible":any(pathlib.Path("/dev/cpu").glob("*/msr")),
        "hardware_userspace":probe(perf,"cycles:u,instructions:u,cache-references:u,cache-misses:u"),
        "scheduler_userspace":probe(perf,"task-clock:u,context-switches:u,cpu-migrations:u"),
        "scheduler_kernel":probe(perf,"context-switches:k,cpu-migrations:k"),
        "msr":msr,
    }, indent=2))

if __name__ == "__main__":
    main()
