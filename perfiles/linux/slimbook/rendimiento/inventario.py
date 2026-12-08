#!/usr/bin/env python3
"""Inventario pasivo Linux; JSON por stdout. Sin sudo, red o escrituras."""
import glob
import json
import os
import pathlib
import re
import subprocess

def read(path):
    try:
        return pathlib.Path(path).read_text().strip()
    except OSError:
        return None

def fields(root, names):
    return {name: read(f"{root}/{name}") for name in names.split()}

def run(*args):
    try:
        r = subprocess.run(args, text=True, capture_output=True, timeout=4)
        return r.stdout.strip() if r.returncode == 0 else None
    except (OSError, subprocess.TimeoutExpired):
        return None

def config():
    data = read(f"/boot/config-{os.uname().release}")
    if data is None:
        return None
    p = r"^((?:# )?CONFIG_(?:HZ\w*|PREEMPT\w*|NO_HZ\w*|RCU\w*|SCHED\w*|PSI\w*|X86_AMD_PSTATE|LRU_GEN\w*|ZSWAP\w*|ZRAM\w*|TRANSPARENT_HUGEPAGE\w*|CGROUP\w*|BLK_CGROUP\w*|DRM_AMDGPU\w*|NVME\w*|KVM\w*))\b(.*)$"
    return dict(re.findall(p, data, re.M))

def collect():
    cpu = "/sys/devices/system/cpu"
    sysctl = {
        "vm": "swappiness dirty_ratio dirty_background_ratio dirty_bytes dirty_background_bytes dirty_expire_centisecs dirty_writeback_centisecs watermark_scale_factor min_free_kbytes overcommit_memory overcommit_ratio compaction_proactiveness page-cluster",
        "kernel": "sched_autogroup_enabled sched_rt_period_us sched_rt_runtime_us perf_event_paranoid nmi_watchdog",
        "net/core": "default_qdisc rmem_default rmem_max wmem_default wmem_max netdev_max_backlog somaxconn",
        "net/ipv4": "tcp_congestion_control tcp_available_congestion_control tcp_rmem tcp_wmem tcp_moderate_rcvbuf tcp_window_scaling tcp_sack tcp_fastopen tcp_mtu_probing tcp_timestamps",
        "net/ipv6/conf/all": "disable_ipv6",
    }
    mem = read("/proc/meminfo") or ""
    nics, disks, gpu, hwmon = [], [], [], []
    for path in sorted(glob.glob("/sys/class/net/*")):
        p = pathlib.Path(path)
        # Excluir VPN, ventanas de red virtuales, MAC, IP e identificadores de conexión.
        if not (p / "device/driver").is_symlink():
            continue
        nics.append({"driver": (p / "device/driver").resolve().name,
                     **fields(path, "speed duplex operstate mtu"),
                     "errors": fields(p / "statistics", "rx_errors tx_errors rx_dropped tx_dropped"),
                     "queue_count": {kind: len(list((p/"queues").glob(f"{kind}-*"))) for kind in ("rx","tx")}})
    for path in sorted(glob.glob("/sys/block/nvme*n*")):
        disks.append({"model": read(f"{path}/device/model"),
                      "queues": len(glob.glob(f"{path}/mq/*")),
                      **fields(f"{path}/queue", "scheduler read_ahead_kb nr_requests rotational write_cache logical_block_size physical_block_size discard_max_bytes"),
                      "power": fields(f"{path}/device/power", "control runtime_status")})
    for path in sorted(glob.glob("/sys/class/drm/card[0-9]*/device")):
        gpu.append(fields(path, "vendor device gpu_busy_percent power_dpm_force_performance_level pp_dpm_sclk pp_dpm_mclk mem_info_vram_total mem_info_gtt_total"))
    for path in sorted(glob.glob("/sys/class/hwmon/hwmon*")):
        hwmon.append({"driver": read(f"{path}/name"), "milli_celsius": [read(f) for f in sorted(glob.glob(f"{path}/temp*_input"))]})
    flags = (read("/proc/cpuinfo") or "").split("\n\n")[0]
    safe_args = re.compile(r"(?:amd_pstate=(?:active|passive|guided|disable)|psi=[01]|preempt=(?:none|voluntary|full|lazy)|nohz_full=[0-9,-]+|isolcpus=[A-Za-z0-9,-]+|rcu_nocbs=[0-9,-]+|amdgpu\.(?:ppfeaturemask|vramlimit|gttsize|runpm)=(?:0x[0-9a-fA-F]+|[-0-9]+)|nvme_core\.(?:hmb|default_ps_max_latency_us)=[0-9]+)")
    args = (read("/proc/cmdline") or "").split()
    return {
        "boot_args_selected": [a for a in args if safe_args.fullmatch(a)],
        "kernel_release": os.uname().release, "kernel_build": os.uname().version,
        "cpu": json.loads(run("lscpu", "-J") or "{}"), "flags": [x.partition(":")[2].strip() for x in flags.splitlines() if x.split(":")[0].strip() in {"flags","microcode"}],
        "siblings_cpu0": fields(f"{cpu}/cpu0/topology", "thread_siblings_list core_siblings_list"),
        "kernel_config": config(),
        "bios": fields("/sys/class/dmi/id", "bios_vendor bios_version bios_date product_name"),
        "mitigations": fields(f"{cpu}/vulnerabilities", "spectre_v1 spectre_v2 retbleed spec_store_bypass meltdown mds gather_data_sampling srso zenbleed tsa"),
        "preemption_runtime": read("/sys/kernel/debug/sched/preempt"),
        "amd_pstate": fields(f"{cpu}/amd_pstate", "status prefcore"),
        "cpufreq": {pathlib.Path(p).name: fields(p, "scaling_driver scaling_governor scaling_available_governors energy_performance_preference energy_performance_available_preferences scaling_min_freq scaling_max_freq amd_pstate_highest_perf boost") for p in sorted(glob.glob(f"{cpu}/cpufreq/policy*"))},
        "cppc_cpu0": fields(f"{cpu}/cpu0/acpi_cppc", "highest_perf nominal_perf lowest_nonlinear_perf lowest_perf"),
        "cpuidle": fields(f"{cpu}/cpuidle", "current_driver current_governor"),
        "cpuidle_cpu0_states": [fields(p, "name latency residency disable") for p in sorted(glob.glob(f"{cpu}/cpu0/cpuidle/state*"))],
        "ac_online": [read(f) for f in sorted(glob.glob("/sys/class/power_supply/*/online"))],
        "sched_ext": fields("/sys/kernel/sched_ext", "state"),
        "mem_kib": dict(re.findall(r"^(MemTotal|MemAvailable|Cached|Dirty|Writeback|SwapTotal|SwapFree|AnonHugePages|HugePages_Total):\s+(\d+)", mem, re.M)),
        "memory_modes": {"thp": read("/sys/kernel/mm/transparent_hugepage/enabled"), "mglru": read("/sys/kernel/mm/lru_gen/enabled"), "zswap": read("/sys/module/zswap/parameters/enabled"), "zram_devices": len(glob.glob("/sys/block/zram*"))},
        "sysctls": {part: fields(f"/proc/sys/{part}", keys) for part,keys in sysctl.items()},
        "psi": fields("/proc/pressure", "cpu memory io"),
        "cgroup": fields("/sys/fs/cgroup", "cgroup.controllers cgroup.subtree_control"),
        "storage": disks, "gpu": gpu, "temperature": hwmon, "interfaces": nics,
        "nvme_apst_latency_limit_us": read("/sys/module/nvme_core/parameters/default_ps_max_latency_us"),
        "trim_unit": run("systemctl", "is-enabled", "fstrim.timer"),
        "boot": run("systemd-analyze", "time"),
    }

if __name__ == "__main__":
    print(json.dumps(collect(), ensure_ascii=False, indent=2))
