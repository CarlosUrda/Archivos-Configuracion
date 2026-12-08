# Biblioteca Bash del instalador. No se usa para operar repositorios del usuario.
sanear_entorno_aprovisionamiento() {
  local name
  while IFS= read -r name; do
    case "${name^^}" in
      GIT_*|PIP_*|NPM_CONFIG_*|PYTHONPATH|PYTHONHOME|PYTHONUSERBASE|PYTHONSTARTUP|NODE_OPTIONS|NODE_PATH|APT_CONFIG|DPKG_ADMINDIR|DPKG_DATADIR|DPKG_ROOT|TAR_OPTIONS|GZIP|UNZIP|UNZIPOPT|GCC_EXEC_PREFIX|COMPILER_PATH|CPATH|C_INCLUDE_PATH|CPLUS_INCLUDE_PATH|LIBRARY_PATH)
        unset -v "$name"
        ;;
    esac
  done < <(compgen -e)
  # Also keep neutral defaults for tools that could transitively invoke Git.
  export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  export GIT_TERMINAL_PROMPT=0 PYTHONNOUSERSITE=1
}

git_perfil() {
  # Lista positiva: ningún selector GIT_* indicado por el llamante llega a Git.
  # Los plugins fijados solo se descargan por HTTPS; no se usan credenciales.
  /usr/bin/env -i PATH=/usr/bin:/bin LC_ALL=C HOME=/nonexistent     GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null     GIT_TERMINAL_PROMPT=0 GIT_OPTIONAL_LOCKS=0     /usr/bin/git -c core.hooksPath=/dev/null -c credential.helper=     -c protocol.allow=never -c protocol.https.allow=always -c http.sslVerify=true "$@"
}

verificar_repo_perfil() {
  local dir="$1" gd="$1/.git"
  [[ -d "$dir" && ! -L "$dir" && -d "$gd" && ! -L "$gd" && -f "$gd/config" && ! -L "$gd/config" ]] &&
    [[ "$(git_perfil -C "$dir" rev-parse --show-toplevel)" = "$dir" ]] &&
    [[ "$(git_perfil -C "$dir" rev-parse --absolute-git-dir)" = "$gd" ]] &&
    [[ "$(git_perfil -C "$dir" rev-parse --path-format=absolute --git-common-dir)" = "$gd" ]] &&
    [[ "$(git_perfil -C "$dir" rev-parse --show-object-format=storage)" = sha1 ]]
}

inicializar_repo_perfil() {
  local parent="$1" name="$2" repo="$3" dir
  [[ "$parent" = /* && -d "$parent" && "$(cd -P -- "$parent" && pwd -P)" = "$parent" ]] || return 2
  [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ && "$repo" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || return 2
  dir="$parent/$name"
  # mkdir atómico: nunca se reusa ni se adopta un destino preexistente.
  mkdir -- "$dir" || return
  git_perfil -C "$dir" init --object-format=sha1 --template= -q || return
  verificar_repo_perfil "$dir" || { printf 'Repositorio recién creado no coincide con su destino.\n' >&2; return 2; }
  git_perfil -C "$dir" remote add origin "https://github.com/$repo.git"
}
