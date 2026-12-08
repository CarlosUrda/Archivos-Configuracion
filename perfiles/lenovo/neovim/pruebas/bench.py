import json,os,pathlib,statistics,subprocess,sys,time
w=pathlib.Path.cwd()
def startup(command,env):
    out=[]
    for j in range(7):
        a=time.monotonic_ns()
        x=subprocess.run(['/usr/bin/time','-f','RSS_KIB=%M',*command,'--headless','-i','NONE','+qa!'],
          env=env,capture_output=True,text=True,timeout=8)
        out.append({'ms':round((time.monotonic_ns()-a)/1e6,2),'rss_peak_kib':int(x.stderr.rsplit('RSS_KIB=',1)[1].strip()),'rc':x.returncode,'boot_error': 'Error in' in x.stderr or 'E5113' in x.stderr})
    return {'samples':out,'median_ms':statistics.median(d['ms'] for d in out),'median_rss_peak_kib': statistics.median(d['rss_peak_kib'] for d in out)}
def measure(command,env,file,setup):
    log=w/'evidence'/'bench-session.log'
    with log.open('wb') as l:
      proc=subprocess.Popen([*command,'--headless','-i','NONE',*file,setup],env=env,stdout=l,stderr=l)
      try:
        until=time.monotonic()+12
        while time.monotonic()<until and b'READY_BENCH' not in log.read_bytes():
          if proc.poll() is not None: raise RuntimeError(log.read_text())
          time.sleep(.075)
        ready=b'READY_BENCH' in log.read_bytes()
        def rss(pid):
          try:
            status=pathlib.Path(f'/proc/{pid}/status').read_text()
            return int(next(line.split()[1] for line in status.splitlines() if line.startswith('VmRSS:')))
          except (OSError,StopIteration): return 0
        def tree(pid):
          try: cp=pathlib.Path(f'/proc/{pid}/task/{pid}/children').read_text().split()
          except OSError: cp=[]
          return rss(pid)+sum(tree(int(child)) for child in cp)
        return {'ready':ready,'nvim_rss_kib':rss(proc.pid),'tree_rss_kib':tree(proc.pid)}
      finally:
        if proc.poll() is None: proc.terminate()
        proc.wait(timeout=6)
legacy=dict(os.environ,XDG_STATE_HOME=str(w/'legacy-state'),XDG_CACHE_HOME=str(w/'legacy-cache'))
stage=dict(os.environ)
command=[str(w/'stage-nvim')]
out={'legacy_startup':startup(['nvim'],legacy),'new_startup':startup(command,stage)}
for k,cmd,env in [('legacy',['nvim'],legacy),('new',command,stage)]:
  out[k+'_idle']=measure(cmd,env,[],'+lua vim.defer_fn(function() print("READY_BENCH") end,650)')
  out[k+'_C']=measure(cmd,env,['fixture/main.c'],"+lua vim.defer_fn(function() print('READY_BENCH',#vim.lsp.get_clients({bufnr=0})) end,1600)")
print(json.dumps(out,indent=2))
