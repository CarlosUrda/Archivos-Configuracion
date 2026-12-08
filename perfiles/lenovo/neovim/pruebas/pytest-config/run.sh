#!/bin/bash
set -euo pipefail
d=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
[[ $# == 2 && "$1" == /* && "$2" == /* && ! -e "$2" ]]
dependencies=$(realpath "$1")
python="$dependencies/data/nvim/tools/python/bin/python"
test -x "$python"
test "$("$python" -I -m pytest --version)" = 'pytest 9.2.0'
fixture="$2"
mkdir -p "$fixture"/{ambient,local-conf,setup-conf,inherited,hidden-toml,hidden-ini,pyproject-conf,symlink}
for p in local-conf setup-conf inherited hidden-toml hidden-ini pyproject-conf symlink; do
  printf 'all:\n\t@true\n' >"$fixture/$p/Makefile"
  printf 'source = True\n' >"$fixture/$p/source.py"
done
# Datos sintéticos deliberadamente incompatibles. Sólo se ejecuta el perfil
# corregido; no se llama a pytest con esos ficheros como configuración.
printf '[pytest]\naddopts = --no-existe-opcion-del-padre\n' >"$fixture/pytest.ini"
printf 'raise AssertionError("El conftest superior nunca se debe cargar")\n' >"$fixture/conftest.py"
printf 'raise AssertionError("PYTHONPATH heredado nunca se debe importar")\n' >"$fixture/ambient/pytest.py"
printf 'raise AssertionError("PYTEST_PLUGINS heredado nunca se debe importar")\n' >"$fixture/ambient/ambient_plugin.py"
cat >"$fixture/inherited/test_inherited.py" <<'PY'
from pathlib import Path
import os
def test_scope(pytestconfig):
    assert pytestconfig.inipath == Path('/dev/null')
    assert pytestconfig.rootpath == Path.cwd()
    assert pytestconfig.getoption('disable_plugin_autoload') is True
    assert os.environ.get('PYTEST_DISABLE_PLUGIN_AUTOLOAD') == '1'
    assert 'PYTEST_ADDOPTS' not in os.environ
    assert 'PYTEST_PLUGINS' not in os.environ
    assert 'PYTHONPATH' not in os.environ
    Path('inherited.passed').touch()
PY
cat >"$fixture/local-conf/pytest.toml" <<'TOML'
[pytest]
pythonpath = ["."]
addopts = ["-p", "local_plugin"]
TOML
printf '[pytest]\naddopts = --no-existe-opcion-de-ini-frente-a-toml\n' >"$fixture/local-conf/pytest.ini"
cat >"$fixture/local-conf/local_plugin.py" <<'PY'
import pytest
@pytest.fixture
def local_plugin_fixture():
    return "explícito"
PY
cat >"$fixture/local-conf/conftest.py" <<'PY'
import pytest
@pytest.fixture
def legitimate_conftest_fixture():
    return "local"
PY
cat >"$fixture/local-conf/test_explicit.py" <<'PY'
from pathlib import Path
def test_local(pytestconfig, local_plugin_fixture, legitimate_conftest_fixture):
    assert pytestconfig.inipath == Path.cwd() / 'pytest.toml'
    assert pytestconfig.pluginmanager.hasplugin('local_plugin')
    assert local_plugin_fixture == "explícito"
    assert legitimate_conftest_fixture == "local"
    Path('local-conf.passed').touch()
PY
printf '[tool.ruff]\nline-length=100\n' >"$fixture/setup-conf/pyproject.toml"
printf '[pytest]\naddopts = -p no:cacheprovider\n' >"$fixture/setup-conf/tox.ini"
cat >"$fixture/setup-conf/test_tox.py" <<'PY'
from pathlib import Path
def test_tox(pytestconfig):
    assert pytestconfig.inipath == Path.cwd() / 'tox.ini'
    assert not pytestconfig.pluginmanager.hasplugin('cacheprovider')
    Path('setup-conf.passed').touch()
PY
printf '[pytest]\naddopts = ["-p", "no:cacheprovider"]\n' >"$fixture/hidden-toml/.pytest.toml"
printf '[pytest]\naddopts = -p no:cacheprovider\n' >"$fixture/hidden-ini/.pytest.ini"
printf '[tool.pytest.ini_options]\naddopts = "-p no:cacheprovider"\n' >"$fixture/pyproject-conf/pyproject.toml"
for entry in hidden-toml:.pytest.toml hidden-ini:.pytest.ini pyproject-conf:pyproject.toml; do
  dir=${entry%%:*}
  config=${entry#*:}
  cat >"$fixture/$dir/test_explicit_path.py" <<PY
from pathlib import Path
def test_path(pytestconfig):
    assert pytestconfig.inipath == Path.cwd() / '$config'
    assert not pytestconfig.pluginmanager.hasplugin('cacheprovider')
    Path('$dir.passed').touch()
PY
done
ln -s "$fixture/pytest.ini" "$fixture/symlink/.pytest.ini"
ln -s "$fixture/ambient/ambient_plugin.py" "$fixture/symlink/conftest.py"
printf 'def test_no_launch():\n    raise AssertionError("No debería entrar en este proyecto")\n' >"$fixture/symlink/test_scope.py"
PYTEST_ADDOPTS="-c $fixture/pytest.ini" PYTEST_PLUGINS=ambient_plugin PYTHONPATH="$fixture/ambient"  XDG_CONFIG_HOME="$d" XDG_DATA_HOME="$dependencies/data" XDG_STATE_HOME="$fixture/state" XDG_CACHE_HOME="$fixture/cache"  NEO_PYTEST_FIXTURE="$fixture" timeout 60 "${NVIM_BIN:-nvim}" --headless -i NONE  "+lua local ok,e=pcall(dofile,[[$d/pruebas/pytest-config/verify.lua]]);if not ok then print(e);vim.cmd.cquit() end" '+qa!'
