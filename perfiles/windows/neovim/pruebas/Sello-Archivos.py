"""Verifica el predicado compartido de metadatos de Pytest con archivos aislados."""
import ast
import os
from pathlib import Path
import stat
from tempfile import TemporaryDirectory
from types import SimpleNamespace

repo = Path(__file__).resolve().parents[4]
lua = repo / "perfiles/lenovo/neovim/nvim/lua/dev/quality.lua"
script = lua.read_text(encoding="utf-8").split("local pytest_runner=[=[", 1)[1].split("]=]", 1)[0]
tree = ast.parse(script)
names = {"attributes_safe", "regular_identity", "single_regular"}
checks = [node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name in names]
assert {node.name for node in checks} == names
scope = {"os": os, "stat": stat}
exec(compile(ast.Module(body=checks, type_ignores=[]), str(lua), "exec"), scope)
identity = scope["regular_identity"]
reg = stat.S_IFREG | 0o600
assert identity(SimpleNamespace(st_mode=reg, st_ino=4, st_dev=8)) is None
for nlink in (None, 0, 2):
    assert identity(SimpleNamespace(st_mode=reg, st_nlink=nlink, st_ino=4, st_dev=8)) is None
for inode, device in ((0, 8), (4, 0)):
    assert identity(SimpleNamespace(st_mode=reg, st_nlink=1, st_ino=inode, st_dev=device)) is None
assert identity(SimpleNamespace(st_mode=reg, st_nlink=1, st_ino=4, st_dev=8)) == (8, 4)
with TemporaryDirectory() as d:
    root = Path(d).resolve(strict=True)
    file, alias = root / "regular.py", root / "alias.py"
    file.write_bytes(b"# synthetic\n")
    assert scope["single_regular"](file)
    os.link(file, alias)
    assert alias.resolve(strict=True) == alias
    assert not scope["single_regular"](file) and not scope["single_regular"](alias)
    alias.unlink()
    assert scope["single_regular"](file)
print("PASS rechazo de nlink/identidad ausentes y hardlink real; admite el archivo regular")
