"""One explicitly confirmed LCD sample. Never use without an authorised window."""
import argparse
import os
from pathlib import Path
import re
import select
import socket
import subprocess
import sys
import tempfile
import termios
import time

_MARKER = re.compile(rb"LCD_LISTA ([0-9a-f]{32})\n")


def command(binary, fd):
    return [str(binary), "--lcd-real", "--salida", "eDP-1", "--segundos", "1",
            "--espera", "8", "--ritmo", "feedback", "--lcd-fd", str(fd)]


def bounded_line(fd, deadline, limit):
    value = bytearray()
    while len(value) < limit:
        remaining = deadline - time.monotonic()
        if remaining <= 0 or not select.select([fd], [], [], remaining)[0]:
            return None
        piece = os.read(fd, 1)
        if not piece:
            return None
        value.extend(piece)
        if piece == b"\n":
            return bytes(value)
    return None


def execute(binary, input_fd, stdout, stderr, *, wait_ack=8.0, prompt=None):
    """The executable's own stricter monotonic gate decides actual admission."""
    parent, child = socket.socketpair(socket.AF_UNIX, socket.SOCK_SEQPACKET)
    with parent, child:
        with subprocess.Popen(command(binary, child.fileno()), stdin=subprocess.DEVNULL,
                              stdout=stdout, stderr=subprocess.PIPE,
                              pass_fds=(child.fileno(),), bufsize=0) as proc:
            child.close()
            try:
                line = bounded_line(proc.stderr.fileno(), time.monotonic() + 10, 64)
                if line is not None:
                    stderr.write(line)
                marker = _MARKER.fullmatch(line or b"")
                if marker is not None:
                    end = time.monotonic() + wait_ack
                    if prompt is not None:
                        prompt(input_fd)
                    answer = bounded_line(input_fd, end, 8)
                    if answer == b"LCD\n" and time.monotonic() < end:
                        packet = b"LCD-OK!" + marker[1]
                        if parent.send(packet) != len(packet):
                            raise OSError("acuse incompleto")
                        _, tail = proc.communicate(timeout=12)
                        stderr.write(tail)
                        return proc.returncode
            except (OSError, KeyboardInterrupt, subprocess.TimeoutExpired) as exc:
                stderr.write(f"confirmación abortada: {type(exc).__name__}\n".encode())
            finally:
                if proc.poll() is None:
                    proc.terminate()
                    try:
                        _, tail = proc.communicate(timeout=2)
                    except subprocess.TimeoutExpired:
                        proc.kill()
                        _, tail = proc.communicate()
                    stderr.write(tail)
            stderr.write(f"sin acuse utilizable; rc hijo={proc.returncode}\n".encode())
            return 2


def show_prompt(fd):
    termios.tcflush(fd, termios.TCIFLUSH)
    print("Escribe LCD y pulsa Intro sólo si ves la ventana íntegra en eDP-1.",
          file=sys.stderr, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--capturador", required=True, type=Path)
    args = parser.parse_args()
    if not (sys.stdin.isatty() and sys.stderr.isatty()):
        parser.error("se requiere un terminal interactivo")
    binary = args.capturador.resolve(strict=True)
    if not (binary.is_file() and os.access(binary, os.X_OK)):
        parser.error("capturador no ejecutable")
    runtime = os.environ.get("XDG_RUNTIME_DIR", "")
    if not runtime.startswith("/") or Path(runtime).is_symlink():
        parser.error("directorio de sesión privado no acreditado")
    root = Path(runtime)
    st = root.stat()
    if not root.is_dir() or st.st_uid != os.geteuid() or st.st_mode & 0o077:
        parser.error("directorio de sesión privado no acreditado")
    os.umask(0o077)
    output = Path(tempfile.mkdtemp(prefix="oe-b1-", dir=root))
    print("Ensayo único: 1 s, feedback, LCD eDP-1. No confirmes si está en otra pantalla.",
          file=sys.stderr, flush=True)
    with (output / "captura.jsonl").open("xb") as stdout, (output / "captura.stderr").open("xb") as stderr:
        code = execute(binary, sys.stdin.fileno(), stdout, stderr, prompt=show_prompt)
    print(f"rc={code}; resultados privados: {output}", file=sys.stderr)
    if code != 0:
        print("No consumas captura.jsonl.", file=sys.stderr)
    return code


if __name__ == "__main__":
    sys.exit(main())
