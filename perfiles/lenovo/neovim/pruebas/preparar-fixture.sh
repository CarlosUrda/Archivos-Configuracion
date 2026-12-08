#!/bin/bash
set -euo pipefail
d=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
bash "$d/../bin/preflight.sh" pruebas
source "$d/../bin/git-perfil.sh"
sanear_entorno_aprovisionamiento
[[ "$#" = 1 && "$1" = /* && ! -e "$1" && ! -L "$1" ]]
mkdir -p "$1/evidence"; cp -a "$d/fixture" "$1/"
cp "$d/"{verify.lua,normal_pty.py} "$1/"
cd "$1/fixture"
git_perfil init --object-format=sha1 --template= -q
sed -i '/synthetic change/d' main.c
git_perfil add .
git_perfil -c user.name='Neovim Synthetic' -c user.email=synthetic@example.invalid -c commit.gpgsign=false commit -qm fixture
printf '\n// synthetic change\n' >> main.c
make -s
./main
