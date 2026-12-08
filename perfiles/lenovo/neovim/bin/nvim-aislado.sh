#!/bin/sh
set -eu
[ "$#" -ge 1 ] || { echo "Uso: $0 /ruta/perfil [opciones nvim]"; exit 2; }
d="$1"; shift
export XDG_CONFIG_HOME="$d/config" XDG_DATA_HOME="$d/data" XDG_STATE_HOME="$d/state" XDG_CACHE_HOME="$d/cache"
if [ -n "${NVIM_BIN:-}" ]; then
  case "$NVIM_BIN" in /*) [ -x "$NVIM_BIN" ] || exit 2;; *) echo "NVIM_BIN debe ser absoluto." >&2; exit 2;; esac
fi
exec "${NVIM_BIN:-nvim}" "$@"
