#!/bin/bash
set -euo pipefail
d=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
[[ $# == 2 && "$1" == /* && "$2" == /* && ! -e "$2" ]]
mkdir -p "$2"
export NEO_LAUNCH="$1"
export NEO_FIXTURE="$2/fixture"
export NEO_TEST_STATE_HOME="$2/state"
export NEO_TEST_CACHE_HOME="$2/cache"
export ZDOTDIR="$2/zsh-isolated"
mkdir -p "$ZDOTDIR"
"$d/setup.sh" "$NEO_FIXTURE"
for p in a b; do
  "$NEO_LAUNCH" --headless -i NONE "$NEO_FIXTURE/$p/code.py"     '+lua local ok,e=pcall(vim.cmd.DevTrustProject); if not ok then print(e); vim.cmd.cquit() end'     '+qa!' >"$2/trust-$p.log" 2>&1 &
  if [[ $p == a ]]; then pa=$!; else pb=$!; fi
done
wait "$pa"; wait "$pb"
timeout 120 "$NEO_LAUNCH" --headless -i NONE "+lua local ok,e=pcall(dofile,[[$d/guard.lua]]);if not ok then print(e);vim.cmd.cquit() end"
test ! -e "$NEO_FIXTURE/control/textconv.marker"
test ! -e "$NEO_FIXTURE/control/clean.marker"
