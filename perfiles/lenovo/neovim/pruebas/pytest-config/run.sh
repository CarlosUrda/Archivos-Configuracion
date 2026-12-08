#!/bin/bash
set -euo pipefail
d=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
[[ $# == 2 && "$1" == /* && "$2" == /* && ! -e "$2" ]]
dependencies=$(realpath "$1")
python="$dependencies/data/nvim/tools/python/bin/python"
test -x "$python"
test "$("$python" -I -B -m pytest --version)" = 'pytest 9.2.0'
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
# El fichero externo es inerte; nunca se ejecuta el perfil anterior.
for p in nested-local nested-link nested-scope; do
  mkdir -p "$fixture/$p/deep/another"
  printf 'all:\n\t@true\n' >"$fixture/$p/Makefile"
  printf 'source = True\n' >"$fixture/$p/source.py"
done
printf '# Fichero externo de datos\n' >"$fixture/ambient/conftest.py"
printf 'def test_never_runs(): pass\n' >"$fixture/nested-link/deep/another/test_scope.py"
ln -s "$fixture/ambient/conftest.py" "$fixture/nested-link/deep/another/conftest.py"
cat >"$fixture/nested-local/deep/another/conftest.py" <<'PY2'
import pytest
@pytest.fixture
def nested_fixture():
    return "local anidado"
PY2
cat >"$fixture/nested-local/deep/another/test_scope.py" <<'PY2'
from pathlib import Path
def test_nested(nested_fixture):
    assert nested_fixture == "local anidado"
    Path("nested-local.passed").touch()
PY2
# Los nombres test* participan en la precarga previa a la colección.
mkdir "$fixture/nested-scope/test_child" "$fixture/ambient/test_external"
printf 'all:\n\t@true\n' >"$fixture/nested-scope/test_child/Makefile"
printf '# Conftest ajeno al proyecto autorizado\n' >"$fixture/nested-scope/test_child/conftest.py"
printf '# Conftest externo\n' >"$fixture/ambient/test_external/conftest.py"
ln -s "$fixture/ambient/test_external" "$fixture/nested-scope/test_link"
printf 'def test_excluded(): assert False\n' >"$fixture/nested-scope/test_child/test_scope.py"
printf 'def test_excluded(): assert False\n' >"$fixture/ambient/test_external/test_scope.py"
cat >"$fixture/nested-scope/deep/test_scope.py" <<'PY2'
from pathlib import Path
def test_boundaries(pytestconfig):
    plugins = [str(name) for name, _ in pytestconfig.pluginmanager.list_name_plugin()]
    assert not any("test_child/conftest.py" in name for name in plugins)
    assert not any("test_link/conftest.py" in name or "test_external/conftest.py" in name for name in plugins)
    Path("nested-scope.passed").touch()
PY2
# Hardlinks normales no se distinguen con resolve(). Se prueban incluso
# fuera del directorio test* precargado y antes de interpretar el INI.
for p in nested-hardlink config-hardlink collection-hardlink; do
  mkdir -p "$fixture/$p/deep/another"
  printf 'all:\n\t@true\n' >"$fixture/$p/Makefile"
  printf 'source = True\n' >"$fixture/$p/source.py"
  printf 'def test_local(): assert True\n' >"$fixture/$p/deep/another/test_local.py"
done
printf 'raise RuntimeError("conftest-hardlink fue ejecutado")\n' >"$fixture/ambient/hardlink-source.py"
ln "$fixture/ambient/hardlink-source.py" "$fixture/nested-hardlink/deep/another/conftest.py"
printf '[pytest]\naddopts = --no-acreditado\n' >"$fixture/ambient/hardlink-source.ini"
ln "$fixture/ambient/hardlink-source.ini" "$fixture/config-hardlink/pytest.ini"
ln "$fixture/ambient/hardlink-source.py" "$fixture/collection-hardlink/deep/another/test_externo.py"
PYTEST_ADDOPTS="-c $fixture/pytest.ini" PYTEST_PLUGINS=ambient_plugin PYTHONPATH="$fixture/ambient"  XDG_CONFIG_HOME="$d" XDG_DATA_HOME="$dependencies/data" XDG_STATE_HOME="$fixture/state" XDG_CACHE_HOME="$fixture/cache"  NEO_PYTEST_FIXTURE="$fixture" timeout 60 "${NVIM_BIN:-nvim}" --headless -i NONE  "+lua local ok,e=pcall(dofile,[[$d/pruebas/pytest-config/verify.lua]]);if not ok then print(e);vim.cmd.cquit() end" '+qa!'
