#!/bin/bash
set -euo pipefail
umask 077
test "$#" = 1 && [[ "$1" = /* && ! -e "$1" ]] || { echo "Indica un directorio absoluto nuevo."; exit 2; }
p="$1"
for n in uno dos; do
  f="$p/proyecto $n"; mkdir -p "$f"
  case "$n" in uno) main=main.cpp;; dos) main=main.c;; esac
  cat > "$f/CMakeLists.txt" <<EOF
cmake_minimum_required(VERSION 3.20)
project(Fixture_$n LANGUAGES C CXX)
enable_testing()
add_executable(programa ${main})
add_test(NAME fixture_$n COMMAND programa)
EOF
  printf '%s\n' '#include <cstdlib>' 'int main() { return EXIT_SUCCESS; }' > "$f/main.cpp"
  printf '%s\n' '#include <stdlib.h>' 'int main(void) { return EXIT_SUCCESS; }' > "$f/main.c"
  printf '%s\n' 'select a,b from fixture where b>0;' > "$f/consulta.sql"
  printf '%s\n' 'echo "no debe ejecutarse" > marcador.txt' > "$f/sintaxis.zsh"
  printf '%s\n' 'if then' > "$f/error.zsh"
  printf '%s\n' 'local function suma(a,b) return a+b end' 'return suma' > "$f/modulo.lua"
  printf '%s\n' 'FROM scratch' 'LABEL test="fixture"' > "$f/Dockerfile"
done
