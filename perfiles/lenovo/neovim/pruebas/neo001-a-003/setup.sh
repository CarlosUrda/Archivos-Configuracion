#!/bin/bash
set -euo pipefail
d=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
source "$d/../../bin/git-perfil.sh"
sanear_entorno_aprovisionamiento
[[ $# == 1 && "$1" == /* && ! -e "$1" ]]
r=$1
mkdir -p "$r"/{a,b,control}
g() { git_perfil -C "$1" "${@:2}"; }
for p in a b; do
  p="$r/$p"
  g "$p" init --object-format=sha1 --template= -q
  printf 'print(1)\n' >"$p/code.py"
  printf 'x=  2\n' >"$p/format.py"
  printf 'print(undefined)\n' >"$p/lint.py"
  printf '%s\n' '[tool.ruff]' 'line-length = 80' >"$p/pyproject.toml"
  printf 'all:\n\tpwd > build.marker\n' >"$p/Makefile"
  printf '%s\n' 'from pathlib import Path' 'def test_local():' '    Path("pytest.marker").write_text(str(Path.cwd()))' >"$p/test_fixture.py"
  g "$p" add .
  g "$p" -c user.name='Neovim Synthetic' -c user.email=synthetic@example.invalid -c commit.gpgsign=false commit -qm fixture
done
g "$r/a" worktree add -q -b second "$r/a-linked"
mkdir -p "$r/a/nested" "$r/a/folder"
printf '[tool.ruff]\n' >"$r/a/nested/pyproject.toml"
printf 'print(2)\n' >"$r/a/nested/code.py"
printf 'from pathlib import Path\nPath("dap.marker").write_text(str(Path.cwd()))\n' >"$r/a/dap.py"
printf 'from pathlib import Path\ndef test_should_not_collect(): Path("bad-nested.marker").touch()\n' >"$r/a/nested/test_nested.py"
ln -s "$r/b/code.py" "$r/a/outside.py"
ln -s "$r/b" "$r/a/outside-dir"
ln -s "$r/a/code.py" "$r/a/inside.py"
ln -s "$r/a" "$r/alias-a"
ln -s "$r/not-existing" "$r/a/stranded"
printf 'ALL=bad\n' >"$r/control/bad-makefile"
mv "$r/b/Makefile" "$r/b/original.Makefile"
ln -s "$r/control/bad-makefile" "$r/b/Makefile"
cat > "$r/control/canary-textconv" <<MARK
#!/bin/sh
touch "$r/control/textconv.marker"
cat -- "\$1"
MARK
cat > "$r/control/canary-clean" <<MARK
#!/bin/sh
touch "$r/control/clean.marker"
cat
MARK
chmod +x "$r/control"/canary-*
for p in "$r/a" "$r/b" "$r/a-linked"; do
  g "$p" config diff.canary.textconv "$r/control/canary-textconv"
  g "$p" config filter.canary.clean "$r/control/canary-clean"
  printf 'code.py diff=canary filter=canary\n' >"$p/.gitattributes"
  printf '# modifies buffer view\n' >>"$p/code.py"
done
