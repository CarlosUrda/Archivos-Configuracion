#!/usr/bin/env python3
"""Read CPU sibling and L3 domains for the current process's affinity."""
import argparse,itertools,json,os
from pathlib import Path

def mask(s):
    out=set()
    for part in s.strip().split(','):
        l,sep,r=part.partition('-')
        start,end=int(l),int(r) if sep else int(l)
        if not 0<=start<=end<=65535:raise ValueError('intervalo fuera de rango')
        out.update(range(start,end+1))
    return frozenset(out)

def select(root,cpus):
    info={}
    for c in sorted(cpus):
        p=root/f'cpu{c}'
        try:
            sib=mask((p/'topology/thread_siblings_list').read_text())
            l3=frozenset(mask((x/'shared_cpu_list').read_text()) for x in (p/'cache').glob('index*')
                             if (x/'level').read_text().strip()=='3')
            if len(l3)==1 and c in sib and c in next(iter(l3)):
                info[c]=sib,next(iter(l3))
        except (OSError,ValueError):pass
    ret={'smt':None,'cores_same_l3':None,'cross_l3':None}
    for a,b in itertools.combinations(info,2):
        s,t=info[a];u,v=info[b]
        if (b in s)!=(a in u) or (s&u and s!=u) or (t&v and t!=v):continue
        if s==u and t==v: k='smt'
        elif s!=u and t==v:k='cores_same_l3'
        elif not (t&v or s&u):k='cross_l3'
        else:continue
        if ret[k] is None:ret[k]=[a,b]
    return ret
if __name__=='__main__':
    argparse.ArgumentParser(description=__doc__).parse_args()
    print(json.dumps(select(Path('/sys/devices/system/cpu'),os.sched_getaffinity(0)),indent=2))
