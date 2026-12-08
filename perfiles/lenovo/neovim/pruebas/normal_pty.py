import os,pty,select,signal,sys,time
def run(argv):
    pid, fd=pty.fork()
    if pid==0:
        os.environ['TERM']='xterm-256color'
        os.execvpe(argv[0],argv,os.environ)
    log=b''; sent=False
    def close():
        nonlocal sent
        if not sent:
            os.write(fd,b'\x1b:qa!\r'); sent=True
    deadline=time.monotonic()+12
    while time.monotonic()<deadline:
        if select.select([fd],[],[],0.1)[0]:
            try:
                line=os.read(fd,65536)
                if line: log+=line
            except OSError:
                break
        if b'NEOVIM_PTY_OK' in log: close()
    ch,status = os.waitpid(pid,os.WNOHANG)
    if not ch:
        os.kill(pid,signal.SIGTERM)
        _,status=os.waitpid(pid,0)
    assert os.waitstatus_to_exitcode(status)==0 and b'NEOVIM_PTY_OK' in log and b'E5113' not in log and b'Error detected' not in log, log[-5000:]
argv=sys.argv[1:] + ['-i','NONE','+lua vim.defer_fn(function() assert(vim.g.colors_name=="tokyonight-night"); print("NEOVIM_PTY_OK") end,300)']
run(argv)
print('PASS interfaz real en pseudo-terminal, tema, salida normal (sin --headless)')
