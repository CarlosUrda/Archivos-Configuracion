#!/usr/bin/env python3
"""Muestras pasivas de sysfs/procfs. Sin red, privilegios ni estado persistente."""
import argparse, json, os, re, time
from pathlib import Path
SYS=Path('/sys'); PROC=Path('/proc')
NETKEYS=('rx_bytes','tx_bytes','rx_packets','tx_packets','rx_errors','tx_errors','rx_dropped','tx_dropped')
VMKEYS=('pswpin','pswpout','pgmajfault','oom_kill','compact_stall','compact_fail','pgscan_kswapd','pgscan_direct','workingset_refault_file')
TCPKEYS=('RetransSegs','OutSegs','InErrs','InSegs','ActiveOpens','PassiveOpens','EstabResets')
DISKKEYS=('reads','reads_merged','read_sectors','read_ms','writes','writes_merged','written_sectors','write_ms','inflight','io_active_ms','io_weighted_ms')
def read(p):
    try:return p.read_text().strip()
    except OSError:return None
def number(x):
    try:return int(x)
    except (TypeError,ValueError):return None
def selected_pairs(data,keys):
    d=dict(line.split() for line in (data or '').splitlines() if len(line.split())==2)
    return {k:number(d.get(k)) for k in keys}
def snmp(data):
    lines=[x.split()[1:] for x in (data or '').splitlines() if x.startswith('Tcp:')]
    return dict(zip(lines[0],map(number,lines[1]))) if len(lines)==2 and len(lines[0])==len(lines[1]) else {}
def counters(d,prefix=''):
    return {prefix+k:number(read(d/k)) for k in NETKEYS}
def diff(a,b):
    return {k:v-a[k] if isinstance(v,int) and isinstance(a.get(k),int) and v>=a[k] else None for k,v in b.items()}
def cpu_view():
    out={}
    for i,line in enumerate((read(PROC/'stat') or '').splitlines()):
        f=line.split()
        if f and re.fullmatch(r'cpu[0-9]+',f[0]):
            fields=list(map(number,f[1:9]))
            if len(fields)==8 and all(x is not None and x>=0 for x in fields):
                out[f[0]]={'busy_ticks':sum(fields)-fields[3]-fields[4],'iowait_ticks':fields[4],'total_ticks':sum(fields),'fields':fields}
            else:
                out[f[0]]=None  # Observada, sin muestra válida.
    return out
def sample():
    disks={}
    for p in sorted((SYS/'block').glob('nvme*n*')):
        v=(read(p/'stat') or '').split()
        disks[p.name]=dict(zip(DISKKEYS,map(number,v[:len(DISKKEYS)])))
    net={}
    for p in sorted((SYS/'class/net').iterdir()):
        d=p/'device/driver'
        if not d.is_symlink():continue
        net[p.name]={'driver':d.resolve().name,'stats':counters(p/'statistics'),
            'rps_configured':sum(bool((read(q/'rps_cpus') or '').replace('0','').replace(',','')) for q in (p/'queues').glob('rx-*')),
            'xps_configured':sum(bool((read(q/'xps_cpus') or '').replace('0','').replace(',','')) for q in (p/'queues').glob('tx-*')),
            'rx_queues':len(list((p/'queues').glob('rx-*'))),'tx_queues':len(list((p/'queues').glob('tx-*')))}
    pressure={k:read(PROC/'pressure'/k) for k in ('cpu','memory','io')}
    mem={}
    for line in (read(PROC/'meminfo') or '').splitlines():
        p,_,s=line.partition(':')
        if p in ('MemAvailable','MemTotal','SwapTotal','SwapFree','Dirty','Writeback'):mem[p]=number(s.split()[0])
    cg=SYS/'fs/cgroup'
    tcp=snmp(read(PROC/'net/snmp'))
    return {'tcp':{k:tcp.get(k) for k in TCPKEYS},
        'vm':selected_pairs(read(PROC/'vmstat'),VMKEYS),'disks':disks,'net':net,'cpus':cpu_view(),
        'psi':pressure,'meminfo_KiB':mem,
        'cgroup_controllers':read(cg/'cgroup.controllers'),'cgroup_subtree':read(cg/'cgroup.subtree_control')}
def report(a,b,duration):
    disks=[]
    for k,v in b['disks'].items():
        disks.append({'delta':diff(a['disks'].get(k,{}),{kk:w for kk,w in v.items() if kk!='inflight'}),
                      'inflight_at_end':v.get('inflight')})
    net=[]
    for k,v in b['net'].items():
        net.append({**{q:x for q,x in v.items() if q!='stats'},'delta':diff(a['net'].get(k,{}).get('stats',{}),v['stats'])})
    cpus=a['cpus'].keys() | b['cpus'].keys()
    busy=[]
    for cpu in sorted(cpus):
        start=a['cpus'].get(cpu)
        end=b['cpus'].get(cpu)
        if not start or not end:
            continue
        deltas=[y-x for x,y in zip(start['fields'],end['fields'])]
        if len(deltas)!=8 or any(x<0 for x in deltas):
            continue
        total=sum(deltas)
        work=total-deltas[3]-deltas[4]
        if total>0 and 0<=work<=total:
            busy.append(100*work/total)
    return {'elapsed_s':round(duration,3),'cpu_busy_pct_mean':round(sum(busy)/len(busy),2) if busy else None,
            'cpu_busy_pct_max':round(max(busy),2) if busy else None,
            'cpu_coverage':{'valid':len(busy),'observed':len(cpus)},
            'tcp_delta':diff(a['tcp'],b['tcp']),'vm_delta':diff(a['vm'],b['vm']),
            'nvme':disks,'hardware_net':net,'psi':b['psi'],'meminfo_KiB':b['meminfo_KiB'],
            'cgroup_controllers':b['cgroup_controllers'],'cgroup_subtree':b['cgroup_subtree']}
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--segundos',type=float,default=2)
    args=p.parse_args()
    if not .25<=args.segundos<=15:p.error('intervalo fuera de 0,25–15 segundos')
    start=time.monotonic();a=sample();time.sleep(args.segundos);b=sample()
    print(json.dumps(report(a,b,time.monotonic()-start),indent=2))
if __name__=='__main__':main()
