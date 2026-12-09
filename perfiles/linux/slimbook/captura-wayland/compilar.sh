#!/bin/sh
# SPDX-License-Identifier: MIT
set -eu
[ "$#" -eq 1 ] || { echo "Uso: sh compilar.sh RAIZ_PRIVADA_EXTRAIDA" >&2; exit 2; }
sys=$(cd "$1" && pwd -P)
src=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
xml=$sys/usr/share/wayland-protocols/stable
scanner=$sys/usr/bin/wayland-scanner
test -x "$scanner"
version=$("$scanner" --version 2>&1)
[ "$version" = "wayland-scanner 1.24.0" ] || { echo "wayland-scanner no coincide con 1.24.0" >&2; exit 2; }
(cd "$xml"; sha256sum -c "$src/PROTOCOLOS.sha256")
umask 077
out=$(mktemp -d "$src/compilacion.XXXXXXXX")
for proto in xdg-shell presentation-time; do
    "$scanner" client-header "$xml/$proto/$proto.xml" "$out/$proto-client-protocol.h"
    "$scanner" server-header "$xml/$proto/$proto.xml" "$out/$proto-server-protocol.h"
    "$scanner" private-code "$xml/$proto/$proto.xml" "$out/$proto-protocol.c"
done
build() {
    cc -std=c17 -O2 -Wall -Wextra -Wformat=2 -Wshadow -Werror \
       -I"$sys/usr/include" -I"$out" "$src/$1.c" "$out/"*-protocol.c "-l:libwayland-$2.so.0" \
       -o "$out/$1"
}
build capturar-presentacion client
build compositor-prueba server
printf 'CAPTURA_DIR=%s\n' "$out"
