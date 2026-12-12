#!/usr/bin/env python3
"""Sonda pasiva: CPUFreq, argumentos acotados, GRUB y decisión de auto-cpufreq."""
import collections
import glob
import json
import os
import pathlib
import re
import subprocess

SAFE = re.compile(r"(?:amd_pstate=(?:disable|active|guided|passive)|intel_pstate=(?:disable|passive|active)|audit=[01]|split_lock_detect=(?:off|warn|fatal)|psi=[01])")
SAFE_STATE = re.compile(r"(recordfail|boot_success|boot_indeterminate)=([01])")

def txt(name):
    try:
        return pathlib.Path(name).read_text()
    except (OSError, UnicodeError):
        return None

def matching_args(text):
    """Match complete words only; quotes in an unrelated value stay in its word."""
    if text is None or not text.strip():
        return None
    words = []
    word = []
    quote = None
    escaped = False
    for ch in text:
        if escaped:
            word.append(ch)
            escaped = False
        elif ch == "\\" and quote != "'":
            word.append(ch)
            escaped = True
        elif quote:
            word.append(ch)
            if ch == quote:
                quote = None
        elif ch in ("'", '"'):
            word.append(ch)
            quote = ch
        elif ch.isspace():
            if word:
                words.append("".join(word))
                word.clear()
        else:
            word.append(ch)
    if quote or escaped:
        return None
    if word:
        words.append("".join(word))
    return [word for word in words if SAFE.fullmatch(word)]


def compiled(config, key):
    """No entry is not equivalent to an explicitly disabled symbol."""
    if config is None:
        return None
    enabled = re.findall(rf"^{key}=([^\r\n]*)$", config, re.M)
    disabled = re.findall(rf"^# {key} is not set$", config, re.M)
    if len(enabled) + len(disabled) != 1:
        return None
    if disabled or enabled == ["n"]:
        return False
    return True if enabled in (["y"], ["m"]) else None


def build_arguments(config):
    if config is None:
        return None
    raw = re.findall(r"^CONFIG_CMDLINE=([^\r\n]*)$", config, re.M)
    if len(raw) != 1:
        return None
    # Remove only the Kconfig string's wrapper and its escaping, not inner quotes.
    wrapped = re.fullmatch(r'"((?:[^"\\]|\\["\\])*)"', raw[0])
    if not wrapped:
        return None
    payload = re.sub(r'\\(["\\])', r'\1', wrapped[1])
    return matching_args(payload) if payload.strip() else []


def grub_arguments(source):
    if source is None or not source.strip():
        return None
    words = []
    for line in source.splitlines():
        if re.match(r"\s*linux(?:efi)?\s+", line):
            args = matching_args(line)
            if args is None:
                return None
            words.extend(args)
    return list(dict.fromkeys(words))

def boot_state(source):
    if source is None or not source.startswith("# GRUB Environment Block\n"):
        return None
    return dict(SAFE_STATE.fullmatch(line).groups() for line in source.splitlines()
                if SAFE_STATE.fullmatch(line))

def timer_branches(source):
    if source is None:
        return None
    m = re.search(r'if \[ "\$\{recordfail\}" = 1 \] ; then\s*set timeout=(\d+)\s*else\s*if .*?\n\s*set timeout_style=(\w+)\s*set timeout=(\d+)', source)
    return dict(zip(("recordfail_seconds","normal_style","normal_seconds"), m.groups())) if m else None

def cpufreq():
    count = collections.Counter()
    for path in sorted(glob.glob("/sys/devices/system/cpu/cpufreq/policy*")):
        row = tuple((txt(f"{path}/{f}") or "").strip() or None for f in
                    ("scaling_driver","scaling_governor","scaling_min_freq","scaling_max_freq",
                     "cpuinfo_max_freq","bios_limit"))
        count[row] += 1
    keys = "driver governor min_khz max_khz cpuinfo_max_khz bios_limit_khz".split()
    return [dict(zip(keys, row), policies=n) for row,n in count.items()]

def daemon_log():
    try:
        with open("/run/auto-cpufreq.stats", "rb") as f:
            f.seek(max(0, os.fstat(f.fileno()).st_size - 32768))
            tail = f.read(32768).decode("utf-8", errors="replace")
    except OSError:
        return None
    decisions = re.findall(r"^Setting turbo boost: (on|off)$", tail, re.M)
    limits = re.findall(r"^Maximum CPU frequency request (\d+) MHz returned success, but the effective state could not be verified \(current: (\d+) MHz\)$", tail, re.M)
    return dict(turbo_decisions=dict(collections.Counter(decisions)), last_request_mhz=limits[-1] if limits else None)

def service_state(unit):
    try:
        proc = subprocess.run(["systemctl","show",unit,"-p","ActiveState","-p","SubState","-p","Result"],
                              timeout=3, capture_output=True, check=True, text=True)
    except (OSError, subprocess.SubprocessError):
        return None
    return dict(line.split("=", 1) for line in proc.stdout.splitlines() if "=" in line)

def main():
    release = os.uname().release
    config = txt(f"/boot/config-{release}")
    grub = txt("/boot/grub/grub.cfg")
    active = txt("/proc/cmdline")
    limits = {"build_arguments": build_arguments(config),
              "grub_arguments": grub_arguments(grub),
              "effective_arguments": matching_args(active),
              "amd_pstate_compiled": compiled(config, "CONFIG_X86_AMD_PSTATE"),
              "cmdline_override": compiled(config, "CONFIG_CMDLINE_OVERRIDE")}
    print(json.dumps({"kernel":release, "arguments":limits, "cpufreq":cpufreq(),
                      "boost":(txt("/sys/devices/system/cpu/cpufreq/boost") or "").strip() or None,
                      "daemon":daemon_log(), "grub_timers":timer_branches(grub),
                      "grubenv_current":boot_state(txt("/boot/grub/grubenv")),
                      "services":{u: service_state(u) for u in
                         ("auto-cpufreq.service","cpufrequtils.service","grub-common.service")}},
                     indent=2))

if __name__ == "__main__":
    main()
