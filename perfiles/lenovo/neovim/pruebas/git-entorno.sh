#!/bin/bash
set -euo pipefail
umask 077
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
source "$here/bin/git-perfil.sh"
root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT
root=$(cd -P -- "$root" && pwd -P)
outside="$root/fuera del destino"
target="$root/perfil"
mkdir -- "$outside" "$target" "$root/plantilla"
git_perfil -C "$outside" init --object-format=sha1 --template= -q
printf 'fuera del destino\n' > "$outside/sentinela"
git_perfil -C "$outside" add sentinela
printf 'plantilla no autorizada\n' > "$root/plantilla/canario"
printf '[user]\nname = Entorno sintético\n' > "$root/git-config"
before=$(cd "$outside" && find . -type f -print0 | sort -z | xargs -0 sha256sum)

# Invoke only the hardened code. Never run the obsolete sequence with
# these settings. The target and sentinels are disposable and offline.
(
  export GIT_DIR="$outside/.git" GIT_WORK_TREE="$outside" GIT_COMMON_DIR="$outside/.git"
  export GIT_INDEX_FILE="$outside/.git/index" GIT_OBJECT_DIRECTORY="$outside/.git/objects"
  export GIT_ALTERNATE_OBJECT_DIRECTORIES="$outside/.git/objects" GIT_NAMESPACE=fixture
  export GIT_CONFIG="$root/git-config" GIT_CONFIG_GLOBAL="$root/git-config" GIT_CONFIG_SYSTEM="$root/git-config"
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=init.defaultBranch GIT_CONFIG_VALUE_0=incorrecta
  export GIT_CONFIG_PARAMETERS="'init.defaultBranch'='noadmitida'"
  export GIT_TEMPLATE_DIR="$root/plantilla" GIT_DEFAULT_HASH=sha256 GIT_CEILING_DIRECTORIES="$root"
  inicializar_repo_perfil "$target" uno Ejemplo/Uno
  verificar_repo_perfil "$target/uno"
  test "$(git_perfil -C "$target/uno" remote get-url origin)" = https://github.com/Ejemplo/Uno.git
  test ! -e "$target/uno/.git/canario"
  export PIP_EXTRA_INDEX_URL=https://example.invalid NODE_OPTIONS=--version PYTHONPATH="$outside"
  export npm_config_registry=https://example.invalid
  sanear_entorno_aprovisionamiento
  for key in GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY \
    GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_CONFIG GIT_TEMPLATE_DIR \
    PIP_EXTRA_INDEX_URL NODE_OPTIONS PYTHONPATH npm_config_registry; do
    test ! -v "$key"
  done
  inicializar_repo_perfil "$target" dos Ejemplo/Dos
  verificar_repo_perfil "$target/dos"
  test "$(git_perfil -C "$target/dos" remote get-url origin)" = https://github.com/Ejemplo/Dos.git
  printf '%s\n' 'PASS: selectores, índice, objetos, plantilla y configuración Git heredados no alcanzan los repositorios nuevos'
)
test "$(cd "$outside" && find . -type f -print0 | sort -z | xargs -0 sha256sum)" = "$before"
printf '%s\n' 'PASS: configuración, índice y sentinela del repositorio separado intactos'
test "$(git_perfil -C "$outside" remote)" = ''
own_config=$(sha256sum "$target/uno/.git/config")
if inicializar_repo_perfil "$target" uno Ejemplo/Tercero 2>/dev/null; then exit 1; fi
if inicializar_repo_perfil "$target" '..' Ejemplo/Tercero; then exit 1; fi
test "$(sha256sum "$target/uno/.git/config")" = "$own_config"
printf '%s\n' 'PASS: se rechaza reutilizar un destino o escapar del directorio del perfil'
