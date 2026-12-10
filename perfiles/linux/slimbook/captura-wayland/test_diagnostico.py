"""Run only against a fresh private Wayland socket; never uses a desktop session."""
import os
from pathlib import Path
import re
import select
import subprocess
import sys
import tempfile

build = Path(sys.argv[1]).resolve(strict=True)
cases = [
    ('empty',1,'colocacion','membership_empty',0),
    ('other',1,'colocacion','membership_other',2),
    ('multi',1,'colocacion','membership_multiple',3),
    ('first-frame',1,'colocacion','initial_frame_pending',1),
    ('placement-batch',1,'colocacion','mode_batch_incomplete',1),
    ('all-discard',1,'emision','no_attributable_presentation',1),
    ('progress',4,'captura','progress_timeout',1),
    ('hang',1,'drenaje','drain_timeout',1),
    ('hang',4,'captura','feedback_timeout',1),
    ('bad-flags',1,'captura','flags_unknown',1),
    ('bad-both',1,'captura','timestamp_invalid',1),
    ('close-first',1,'captura','surface_closed',1),
    ('close-last',1,'captura','timestamp_invalid',1),
    ('close-only',1,'captura','surface_closed',1),
]
for variant, seconds, phase, cause, mask in cases:
    with tempfile.TemporaryDirectory(prefix='oe-b1-diag-') as td:
        env = {'XDG_RUNTIME_DIR':td, 'LC_ALL':'C.UTF-8'}
        with subprocess.Popen([build/'compositor-prueba',variant],env=env,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) as server:
            try:
                assert select.select([server.stdout],[],[],3)[0]
                assert server.stdout.readline()=='lista\n'
                assert Path(td,'prueba-wayland').is_socket()
                env['WAYLAND_DISPLAY']='prueba-wayland'
                p=subprocess.run([build/'capturar-presentacion','--salida','PRUEBA-1','--espera','1','--segundos',str(seconds)],
                                 env=env,capture_output=True,text=True,timeout=10)
                lines=[x for x in p.stderr.splitlines() if x.startswith('diagnostico=')]
                assert p.returncode==2 and not p.stdout and len(lines)==1, (variant,p.returncode,p.stderr)
                pattern=rf'diagnostico=1 fase={phase} causa={cause} objetivo_mask=0x0001 actual_mask=0x{mask:04x} filas=\d+ pendientes=\d+ pico=\d+ fase_ms=\d+; descarta stdout'
                assert re.fullmatch(pattern,lines[0]), (variant,p.stderr)
                assert 'PRUEBA-1' not in p.stderr and 'PRUEBA-2' not in p.stderr
                print('OK',variant,seconds,cause)
            finally:
                server.terminate()
                server.wait(timeout=3)
