import os,sys,time,subprocess,collections,statistics,json,random
from pathlib import Path
if len(sys.argv) != 2:
    raise SystemExit('Uso: python3 -I -B medir-coherencia.py /ruta/al/binario/coherencia')
exe=Path(sys.argv[1]).resolve(strict=True)
top=Path('/sys/devices/system/cpu')
seen={}
for c in sorted(os.sched_getaffinity(0)):
 p=top/f'cpu{c}'
 sib=(p/'topology/thread_siblings_list').read_text().strip()
 l3,= {(x/'shared_cpu_list').read_text().strip() for x in (p/'cache').glob('index*') if (x/'level').read_text().strip()=='3'}
 seen.setdefault(l3,{}).setdefault(sib,[]).append(c)
g=[list(v.values()) for _,v in sorted(seen.items())]
assert len(g)==2 and all(len(i)==4 and all(len(j)==2 for j in i) for i in g)
p={i:[] for i in ('smt','mismo L3','distinto L3')}
for n in (0,2):
 for dom in g:
  p['smt'].append(dom[n])
  p['mismo L3'].append([dom[n][0],dom[n+1][0]])
 p['distinto L3'].extend([[g[0][n][0],g[1][n+1][0]],[g[1][n][0],g[0][n+1][0]]])
sensors=[f for f in Path('/sys/class/hwmon').glob('*/temp1_input') if (f.parent/'name').read_text().strip()=='k10temp']
def temp():return max(int(f.read_text())/1000 for f in sensors)
def ac():return any(f.read_text().strip()=='1' for f in Path('/sys/class/power_supply').glob('*/online'))
def load():return float(Path('/proc/loadavg').read_text().split()[0])
assert ac() and load()<2
t0=time.monotonic(); tinit=temp(); tmax=tinit
rows=[]; rng=random.Random(38491)
def check():
 global tmax
 tmax=max(tmax,temp())
 assert ac() and load()<2.5 and tmax<70 and tmax-tinit<6 and time.monotonic()-t0<10
def run(args):return json.loads(subprocess.check_output([str(x) for x in args],timeout=1))
for rep in range(5):
 cases=[(loc,idx,mode,a,b) for loc,ps in p.items() for idx,(a,b) in enumerate(ps) for mode in ('token','shared','padded')]
 rng.shuffle(cases)
 for loc,idx,mode,a,b in cases:
  check()
  if rep%2:a,b=b,a
  j=run([exe,mode,a,b,16000])
  assert j['pasos']==32000
  rows.append([rep,loc,idx,mode,j['ventana_ns']/j['pasos']])
check()
print(json.dumps(dict(pairs=p,rows=rows,wall=time.monotonic()-t0,temperature=[tinit,tmax],kernel=os.uname().release,seed=38491),ensure_ascii=False,indent=2))
