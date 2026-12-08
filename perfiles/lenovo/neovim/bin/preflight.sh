#!/bin/bash
set -euo pipefail
mode="${1:-instalacion}"
case "$mode" in
  instalacion) cmds=(bash git curl tar gzip unzip cc c++ apt-get dpkg-deb python3 npm node sha256sum);;
  pruebas) cmds=(bash git sed cc make gdb python3 sha256sum flock zsh);;
  wayland) cmds=(bash sway swaymsg wl-copy wl-paste timeout);;
  *) printf 'Modo de preflight desconocido: %s\n' "$mode" >&2; exit 2;;
esac
failed=0
for cmd in "${cmds[@]}"; do
  command -v "$cmd" >/dev/null || { printf 'Falta: %s\n' "$cmd" >&2; failed=1; }
done
if ((failed)); then exit 2; fi
if [[ "$mode" != wayland ]]; then
  [[ "$(uname -m)" == x86_64 ]] || { echo 'Locks de herramientas para Linux x86_64.' >&2; exit 2; }
  python3 -c 'import sys,venv,ensurepip; assert sys.version_info[:2]==(3,12), "Los locks Python requieren Python 3.12"'
fi
if [[ "$mode" == instalacion ]]; then
  [[ -x /usr/bin/git && -x /usr/bin/env ]] || { echo "Falta Git del sistema en /usr/bin/git." >&2; exit 2; }
  node -e 'if (+process.versions.node.split(".")[0] !== 24) process.exit(1)'
elif [[ "$mode" == pruebas ]]; then
  gdb -q -nx -batch -ex 'python import sys; assert sys.version_info.major == 3'
  command -v "${NVIM_BIN:-nvim}" >/dev/null
fi
printf 'Dependencias de %s comprobadas.\n' "$mode"
