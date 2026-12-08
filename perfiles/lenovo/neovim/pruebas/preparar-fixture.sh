#!/bin/bash
set -euo pipefail
d=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
bash "$d/../bin/preflight.sh" pruebas
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_COUNT=0
[[ "$#" = 1 && "$1" = /* && ! -e "$1" && ! -L "$1" ]]
mkdir -p "$1/evidence"; cp -a "$d/fixture" "$1/"
cp "$d/"{verify.lua,normal_pty.py} "$1/"
cd "$1/fixture"
git init --template= -q
sed -i '/synthetic change/d' main.c
git add .
git -c user.name='Neovim Synthetic' -c user.email=synthetic@example.invalid -c commit.gpgsign=false commit -qm fixture
printf '\n// synthetic change\n' >> main.c
make -s
./main
