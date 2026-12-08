#!/bin/bash
set -euo pipefail
umask 077
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
[[ "$#" = 2 && "$1" = /* && -d "$1/config/nvim" && "$2" = /* && ! -e "$2" ]]
profile="$1"
work="$2"
mkdir -p "$work/zsh"
export ZDOTDIR="$work/zsh"
export NEO_DISTRIBUTION_PROFILE="$profile"
launch="$work/stage-nvim"
cat > "$launch" <<'EOF'
#!/bin/bash
set -euo pipefail
base="${NEO_DISTRIBUTION_PROFILE:?}"
export XDG_CONFIG_HOME="$base/config" XDG_DATA_HOME="$base/data"
export XDG_STATE_HOME="${NEO_TEST_STATE_HOME:-$base/state}" XDG_CACHE_HOME="${NEO_TEST_CACHE_HOME:-$base/cache}"
exec "${NVIM_BIN:-nvim}" "$@"
EOF
chmod 700 "$launch"
bash "$here/bin/preflight.sh" pruebas
bash "$here/pruebas/git-entorno.sh"
python3 -B "$here/pruebas/test-lock-gramaticas.py"
NEOVIM_R2_TS_LOCK="$here/locks/parsers.lock.json" "$launch" --headless -i NONE "+lua dofile([[$here/pruebas/treesitter.lua]])"
bash "$here/pruebas/preparar-fixture.sh" "$work/base"
(cd "$work/base"; "$launch" --headless -i NONE '+lua dofile("verify.lua")')
python3 -B "$here/pruebas/normal_pty.py" "$launch"
bash "$here/pruebas/neo001-a-003/run.sh" "$launch" "$work/seguridad"
bash "$here/pruebas/pytest-config/run.sh" "$profile" "$work/pytest-config"
bash "$here/pruebas/preparar-extra.sh" "$work/extra"
NEO005_FIXTURES="$work/extra" "$launch" --headless -i NONE "+lua dofile([[$here/pruebas/neo005.lua]])"
if bash "$here/bin/preflight.sh" wayland; then
  bash "$here/pruebas/clipboard.sh" "$work" "$launch"
else
  printf '%s\n' 'Portapapeles Wayland no verificado: dependencias opcionales ausentes.'
fi
NVIM_HEALTH="$work/checkhealth.txt" "$launch" --headless -i NONE \
  '+checkhealth' '+lua vim.fn.writefile(vim.api.nvim_buf_get_lines(0,0,-1,false),vim.env.NVIM_HEALTH)' '+qa!'
printf 'Pruebas del paquete finalizadas. checkhealth: %s\n' "$work/checkhealth.txt"
