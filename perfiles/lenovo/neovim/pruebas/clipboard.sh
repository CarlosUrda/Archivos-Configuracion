#!/bin/bash
set -euo pipefail
w="$1"
launch="$2"
bash "$(dirname "$0")/../bin/preflight.sh" wayland
rt="$(mktemp -d "$w/wayland.XXXXXX")"
chmod 700 "$rt"
trap 'if [[ -n "${swaypid:-}" ]]; then kill "$swaypid" 2>/dev/null || true; fi' EXIT
printf 'output * resolution 640x480\ninput * xkb_layout us\n' > "$rt/rc"
XDG_RUNTIME_DIR="$rt" WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 WLR_HEADLESS_OUTPUTS=1 sway --config "$rt/rc" > "$rt/log" 2>&1 &
swaypid=$!
sock=''
for i in {1..30}; do
  for candidate in "$rt"/wayland-*; do if test -S "$candidate"; then sock="$candidate"; break; fi; done
  test -n "$sock" && break
  sleep .1
done
if test -z "$sock"; then tail -20 "$rt/log"; exit 1; fi
export XDG_RUNTIME_DIR="$rt" WAYLAND_DISPLAY="${sock##*/}"
unset DISPLAY SWAYSOCK
cat > "$rt/clip.lua" <<'LUA'
assert(vim.fn.has("clipboard")==1)
vim.fn.setreg("+", "neovim-synthetic-wayland")
assert(vim.fn.getreg("+")=="neovim-synthetic-wayland")
assert(vim.wait(3000,function()
  local r=vim.system({"wl-paste","-n"}, {text=true}):wait(500)
  return r.code==0 and r.stdout=="neovim-synthetic-wayland"
end,50))
vim.cmd("qa!")
LUA
NVIM_CLIP_TEST="$rt/clip.lua" "$launch" --headless -i NONE '+lua local ok,e=pcall(dofile, vim.env.NVIM_CLIP_TEST); if not ok then print(e); vim.cmd("cquit") end'
printf 'PASS portapapeles: proveedor Neovim y wl-paste nativos en un Sway virtual aislado\n'
