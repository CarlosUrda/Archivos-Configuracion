#!/bin/bash
# Crea un perfil XDG aislado. No activa ni altera el perfil instalado.
set -euo pipefail
umask 077
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
[[ $# == 1 && "$1" = /* && ! -e "$1" && ! -L "$1" ]] || { echo "Indica un directorio absoluto nuevo."; exit 2; }
source "$here/bin/git-perfil.sh"
sanear_entorno_aprovisionamiento
bash "$here/bin/preflight.sh" instalacion
# Crea exclusivamente el perfil solicitado; exige que su padre exista.
mkdir -- "$1"
p=$(cd -P -- "$1" && pwd -P)
export npm_config_userconfig="$p/descargas/npm-user.rc" npm_config_globalconfig="$p/descargas/npm-global.rc" npm_config_cache="$p/cache/npm"
export PIP_CONFIG_FILE=/dev/null PIP_CACHE_DIR="$p/cache/pip"

mkdir -p "$p"/{config,data/nvim/lazy,state,cache,descargas}
touch "$npm_config_userconfig" "$npm_config_globalconfig"
cp -a "$here/nvim" "$p/config/"
lazy="$p/data/nvim/lazy"
while read -r repo name oid; do
  [[ "$oid" =~ ^[a-f0-9]{40}$ ]]
  inicializar_repo_perfil "$lazy" "$name" "$repo"
  dir="$lazy/$name"
  verificar_repo_perfil "$dir"
  git_perfil -C "$dir" -c fetch.fsckObjects=true fetch -q --depth=1 origin "$oid"
  test "$(git_perfil -C "$dir" rev-parse FETCH_HEAD)" = "$oid"
  git_perfil -C "$dir" checkout -q --detach FETCH_HEAD
  verificar_repo_perfil "$dir"
  test "$(git_perfil -C "$dir" rev-parse HEAD)" = "$oid"
done < "$here/locks/plugins.lock"
python3 "$here/bin/build-parsers.py" "$here/locks/parsers.lock.json" "$lazy/nvim-treesitter/parser"
tools="$p/data/nvim/tools"
mkdir -p "$tools"/{bin,npm,usr,luals}
python3 -m venv "$tools/python"
"$tools/python/bin/python" -m pip --disable-pip-version-check install --index-url https://pypi.org/simple --require-hashes --only-binary=:all: --no-deps -r "$here/locks/python-hashes.lock"
cp "$here/locks/"package{,-lock}.json "$tools/npm/"
node -e 'const p=require(process.argv[1]).packages; if(!p||Object.entries(p).some(([k,v])=>k&&
    (v.link||!v.integrity||!v.resolved?.startsWith("https://registry.npmjs.org/")))) process.exit(2)' "$tools/npm/package-lock.json"
(cd "$tools/npm"; npm ci --no-audit --no-fund --ignore-scripts --registry https://registry.npmjs.org/)
cd "$p/descargas"
while read -r package version filename; do
  apt-get download "$package=$version"
  test -f "$filename"
done < "$here/locks/deb-versions.tsv"
sha256sum -c "$here/locks/deb.lock"
while read -r _ filename; do dpkg-deb -x "$filename" "$tools/usr"; done < "$here/locks/deb.lock"
while read -r url filename; do curl -q -fsSL --retry 2 --max-time 240 "$url" -o "$filename"; done < "$here/locks/assets-urls.txt"
sha256sum -c "$here/locks/assets.lock"
unzip -p stylua-linux-x86_64.zip stylua > "$tools/bin/stylua"
chmod 755 "$tools/bin/stylua"
unzip -q clangd-linux-23.1.0.zip -d "$tools"
tar -xzf lua-language-server-3.19.2-linux-x64.tar.gz -C "$tools/luals"
gzip -dc taplo-0.10.0-linux-x86_64.gz > "$tools/bin/taplo"
ln -s ../clangd_23.1.0/bin/clangd "$tools/bin/clangd"
ln -s ../luals/bin/lua-language-server "$tools/bin/lua-language-server"
ln -s ../usr/usr/bin/fdfind "$tools/bin/fd"
for f in rg shfmt shellcheck ninja; do ln -s "../usr/usr/bin/$f" "$tools/bin/$f"; done
for f in clang-format cmake ctest; do cp "$here/bin/$f" "$tools/bin/$f"; done
chmod +x "$tools/bin/taplo"
printf 'Perfil aislado en %s\n' "$p"
