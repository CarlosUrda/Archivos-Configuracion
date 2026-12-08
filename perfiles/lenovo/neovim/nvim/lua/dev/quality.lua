local t = require('dev.tools')
local trust=require('dev.trust')
local platform=require('dev.platform')
local ruff = t.dir .. (platform.windows and '/python/Scripts/ruff.exe' or '/python/bin/ruff')
local prettier = { javascript=true, javascriptreact=true, typescript=true, typescriptreact=true,
  html=true, css=true, scss=true, json=true, jsonc=true, yaml=true, markdown=true }
local function run(argv, options, timeout)
  if not t.available(argv) then error('No instalado: ' .. argv[1]) end
  return vim.system(assert(t.resolve(argv)), options):wait(timeout or 10000)
end
local function current_file()
  local ft, file = vim.bo.filetype, vim.api.nvim_buf_get_name(0)
  if vim.b.dev_large or vim.bo.buftype ~= '' or file == '' then error('Buffer no apto para esta operación') end
  local _,ctx=trust.require(0,{file,vim.fs.dirname(file)})
  return ft,ctx.file,ctx.root
end
vim.api.nvim_create_user_command('FormatFile', function()
  local ft,file,dir = current_file()
  local command
  if ft=='python' then command={ruff,'format','--stdin-filename',file,'-'}
  elseif ft=='c' or ft=='cpp' then command={'clang-format','--assume-filename='..file}
  elseif prettier[ft] then command={'prettier','--stdin-filepath',file}
  elseif ft=='toml' then command={'taplo','format','-'}
  elseif ft=='sh' then command={'shfmt','-filename',file}
  elseif ft=='lua' then command={'stylua','--stdin-filepath',file,'-'} end
  if not command or not t.available(command) then
    for _,c in ipairs(vim.lsp.get_clients({bufnr=0})) do
      if c.config.root_dir==dir and trust.is_trusted(0,{file,dir}) and c:supports_method('textDocument/formatting',0) then
        vim.lsp.buf.format({async=false,timeout_ms=5000,id=c.id}); return
      end
    end
    vim.notify('No hay formateador para ' .. ft, vim.log.levels.WARN); return
  end
  trust.require(0,{file,dir})
  local result=run(command,{cwd=dir,stdin=table.concat(vim.api.nvim_buf_get_lines(0,0,-1,false),'\n')..'\n',text=true})
  if result.code~=0 or result.stdout=='' then error((result.stderr or ''):sub(1,2500)) end
  local view=vim.fn.winsaveview()
  vim.api.nvim_buf_set_lines(0,0,-1,false,vim.split(result.stdout:gsub('\n$',''),'\n',{plain=true}))
  vim.fn.winrestview(view)
end,{})
vim.api.nvim_create_user_command('TrimWhitespace',function()
  local view=vim.fn.winsaveview()
  vim.cmd([[keeppatterns %s/\s\+$//e]])
  vim.fn.winrestview(view)
end,{})
local function report(title, items)
  vim.fn.setqflist({}, ' ', { title=title, items=items })
  if #items > 0 then vim.cmd.copen() else vim.notify(title..': sin incidencias') end
end
vim.api.nvim_create_user_command('LintFile',function()
  local ft,file,dir=current_file()
  if ft=='sh' and t.available({'shellcheck'}) then
    if vim.bo.modified then error('Guarda antes de analizar el archivo') end
    trust.require(0,{file,dir})
    local result=run({'shellcheck','--format=gcc',file},{cwd=dir,text=true})
    if result.code>1 then error(result.stderr) end
    vim.fn.setqflist({},' ',{title='ShellCheck',lines=vim.split(result.stdout,'\n',{plain=true,trimempty=true}),
      efm='%f:%l:%c: %m'})
    if result.code==1 then vim.cmd.copen() else vim.notify('ShellCheck: sin incidencias') end
    return
  end
  if ft~='python' then
    vim.diagnostic.setqflist({title='Diagnósticos de los servidores'})
    return
  end
  if vim.bo.modified then error('Guarda antes de analizar el archivo') end
  trust.require(0,{file,dir})
  local result=run({ruff,'check','--output-format','json',file},{cwd=dir,text=true})
  if result.code>1 then error(result.stderr) end
  local items={}
  for _,d in ipairs(vim.json.decode(result.stdout)) do
    items[#items+1]={filename=file,lnum=d.location.row,col=d.location.column,text=d.code..': '..d.message,type='W'}
  end
  report('Ruff',items)
end,{})
if platform.windows then
  vim.api.nvim_create_user_command('DevAhkValidate',function()
    local ft,file,root=current_file()
    if ft~='autohotkey' or vim.bo.modified then error('Guarda primero el archivo AutoHotkey v2') end
    trust.require(0,{file,root})
    local r=run({'AutoHotkey64','/ErrorStdOut','/Validate',file},{cwd=root,text=true})
    vim.fn.setqflist({}, ' ', {title='AutoHotkey /Validate · salida '..r.code,
      lines=vim.split((r.stdout or '')..(r.stderr or ''),'\n',{trimempty=true})})
    vim.notify('AutoHotkey /Validate · salida '..r.code)
  end,{})
  vim.api.nvim_create_user_command('DevPsParse',function()
    local ft,file,root=current_file()
    if ft~='ps1' or vim.bo.modified then error('Guarda primero el archivo PowerShell') end
    local shell=platform.shell()
    if shell=='' then error('Falta Windows PowerShell del sistema') end
    local env=vim.fn.environ()
    env.NVIM_R2_PS_PARSE=file
    trust.require(0,{file,root})
    local parser=[[$tokens=$null; $errors=$null; $null=[System.Management.Automation.Language.Parser]::ParseFile($env:NVIM_R2_PS_PARSE,[ref]$tokens,[ref]$errors); foreach($e in $errors){[Console]::WriteLine($e.ToString())}; if($errors.Count){exit 1}]]
    local r=vim.system({shell,'-NoLogo','-NoProfile','-NonInteractive','-Command',parser},{cwd=root,env=env,clear_env=true,text=true}):wait(10000)
    vim.fn.setqflist({},' ',{title='PowerShell Parser · salida '..r.code,
      lines=vim.split((r.stdout or '')..(r.stderr or ''),'\n',{trimempty=true})})
    vim.notify('PowerShell Parser · salida '..r.code)
  end,{})
end
local function execute(title, command, root, efm, env)
  assert(trust.require(0,root)==root,'Raíz cambiada antes de ejecutar')
  if not t.available(command) then error('No instalado: '..command[1]) end
  vim.notify(title..' en '..root)
  vim.system(assert(t.resolve(command)),{cwd=root,text=true,env=env,clear_env=env~=nil},function(r)
    vim.schedule(function()
      local output=(r.stdout or '')..'\n'..(r.stderr or '')
      vim.fn.setqflist({},' ',{title=title..' · salida '..r.code,lines=vim.split(output,'\n',{plain=true}),efm=efm})
      vim.cmd.copen()
    end)
  end)
end
vim.api.nvim_create_user_command('MakeProject',function()
  local root=trust.require(0)
  local makefile
  for _, name in ipairs({'GNUmakefile','makefile','Makefile'}) do
    local path=root..'/'..name
    if vim.uv.fs_lstat(path) then makefile=path; break end
  end
  if not makefile then error('No hay Makefile en la raíz del proyecto') end
  trust.require(0,{makefile})
  execute('Make',{'make','-C',root,'-f',makefile,'-j1'},root,'%f:%l:%c: %m,%f:%l: %m,%m')
end,{})
-- Pytest 9.2.0: sólo estos nombres inmediatos, en el orden de discovery
-- acreditado. El lector de la versión instalada decide qué contiene opciones;
-- no se pide a pytest buscar nunca un fichero de configuración hacia arriba.
local pytest_configs={'pytest.toml','.pytest.toml','pytest.ini','.pytest.ini',
  'pyproject.toml','tox.ini','setup.cfg'}
local pytest_runner=[=[
from pathlib import Path
import os
import stat
import sys
import pytest

if pytest.__version__ != "9.2.0":
    raise SystemExit("TestProject requiere Pytest 9.2.0 para verificar la carga de conftest.")
from _pytest.config.findpaths import load_config_dict_from_file

root = Path(sys.argv[1])
count = int(sys.argv[2])
if sys.platform == "win32":
    # Neutro creado por este Python aislado fuera de la raíz del proyecto.
    # No se heredan TEMP/TMP de la raíz ni se utiliza NUL como configuración.
    import tempfile
    runtime = Path(os.environ["NEOR2_MUTABLE_DIR"])
    attrs = runtime.lstat()
    if not stat.S_ISDIR(attrs.st_mode) or runtime.resolve(strict=True) != runtime or (
        getattr(attrs, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT
    ):
        raise SystemExit("Área privada de Pytest no acreditada.")
    neutral = tempfile.TemporaryDirectory(dir=runtime)
    config = Path(neutral.name) / "pytest.ini"
    with config.open("xb") as file:
        file.write(b"[pytest]\n")
    root = root.resolve(strict=True)
else:
    config = Path("/dev/null")
    if not stat.S_ISCHR(config.lstat().st_mode) or config.resolve() != config:
        raise SystemExit("El fichero de configuración vacío de confianza no está disponible.")
def attributes_safe(info):
    return not getattr(info, "st_file_attributes", 0) & getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", 0)

def not_reparse(path):
    return attributes_safe(path.lstat())

def regular_identity(info):
    if (not stat.S_ISREG(info.st_mode) or not attributes_safe(info)
            or getattr(info, "st_nlink", None) != 1
            or not getattr(info, "st_ino", 0) or not getattr(info, "st_dev", 0)):
        return None
    return (info.st_dev, info.st_ino)

def single_regular(path):
    # lstat y fstat deben acreditar el mismo archivo regular, sin otro
    # enlace. Se rechazan contadores/identidades desconocidos, incluso
    # cuando resolve() y el nombre de la entrada no revelan el hardlink.
    original = regular_identity(path.lstat())
    if not original or path.resolve(strict=True) != path:
        return False
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_BINARY", 0)
    fd = os.open(path, flags)
    try:
        return original == regular_identity(os.fstat(fd)) == regular_identity(path.lstat())
    finally:
        os.close(fd)

def checked_chain(path):
    if sys.platform != "win32":
        return True
    while path != root:
        if not path.is_relative_to(root) or not not_reparse(path):
            return False
        path = path.parent
    return not_reparse(root)

for candidate in map(Path, sys.argv[3:3+count]):
    # Revalidar inmediatamente antes de leer; los enlaces nunca se interpretan
    # como una configuración autorizada, ni siquiera si apuntan a la raíz.
    if not checked_chain(candidate) or candidate.parent.resolve(strict=True) != root or not single_regular(candidate):
        raise SystemExit("Configuración pytest no acreditada: " + str(candidate))
    if load_config_dict_from_file(candidate) is not None:
        config = candidate
        break
args = sys.argv[3+count:]
excluded = tuple(Path(arg.removeprefix("--ignore=")) for arg in args
                 if arg.startswith("--ignore="))

# El descarte de nodos de colección no controla la precarga de conftest.
# Este adaptador depende de dos puntos internos de la versión acreditada.

class ConftestBoundary:
    @pytest.hookimpl(wrapper=True, tryfirst=True)
    def pytest_load_initial_conftests(self, early_config):
        manager = early_config.pluginmanager
        import_conftest = manager._importconftest

        def admitted_directory(path):
            return (path.is_relative_to(root)
                    and checked_chain(path)
                    and not any(path.is_relative_to(item) for item in excluded)
                    and path.resolve(strict=True) == path)

        def in_scope(path):
            # Se aplica también al listado test* que Pytest precarga antes
            # de consultar --ignore y se conserva durante toda la colección.
            try:
                return admitted_directory(path)
            except (OSError, RuntimeError) as error:
                raise pytest.UsageError(f"No se pudo verificar el ámbito de conftest: {path}") from error

        def guarded_import(path, *args, **kwargs):
            try:
                allowed = (admitted_directory(path.parent)
                           and single_regular(path))
            except (OSError, RuntimeError) as error:
                raise pytest.UsageError(f"No se pudo verificar conftest: {path}") from error
            if not allowed:
                raise pytest.UsageError(f"Conftest pytest no autorizado: {path}")
            return import_conftest(path, *args, **kwargs)

        manager._is_in_confcutdir = in_scope
        manager._importconftest = guarded_import
        return (yield)

raise SystemExit(pytest.main(["-c", str(config), *args], plugins=[ConftestBoundary()]))
]=]
local function pytest_env()
  local env=vim.fn.environ()
  for name in pairs(env) do
    local upper=platform.windows and name:upper() or name
    if vim.startswith(upper,'PYTEST_') or vim.startswith(upper,'PYTHON')
      or name=='__PYVENV_LAUNCHER__' then env[name]=nil end
  end
  -- No se instalan ni descubren plugins por entrada automática; los plugins
  -- explícitos de la configuración/conftest acreditados son intencionados.
  env.PYTEST_DISABLE_PLUGIN_AUTOLOAD='1'
  if platform.windows then env.NEOR2_MUTABLE_DIR=platform.runtime() end
  return env
end
vim.api.nvim_create_user_command('TestProject',function()
  local root,ctx=trust.require(0)
  local py=platform.venv(root..'/.venv')
  local local_env=vim.uv.fs_realpath(root..'/.venv')
  local pyreal=vim.uv.fs_realpath(py)
  -- Un venv convencional enlaza el binario de /usr/bin, pero la carpeta
  -- con las dependencias debe pertenecer al mismo proyecto autorizado.
  local system_ok=pyreal==vim.uv.fs_realpath('/usr/bin/python3')
  if platform.windows or not local_env or not trust.is_trusted(0,local_env) or vim.fn.executable(py)~=1
      or not (system_ok or trust.is_trusted(0,py)) then py=t.python() end
  local configs={}
  for _, name in ipairs(pytest_configs) do
    local config=root..'/'..name
    local st=vim.uv.fs_lstat(config)
    if st then
      if st.type~='file' then error('Configuración pytest no regular: '..config) end
      trust.require(0,config)
      configs[#configs+1]=config
    end
  end
  local conftest=root..'/conftest.py'
  local conf=vim.uv.fs_lstat(conftest)
  if conf then
    if conf.type~='file' then error('Conftest pytest no regular: '..conftest) end
    trust.require(0,conftest)
  end
  local args={py,'-I','-B','-c',pytest_runner,root,tostring(#configs)}
  vim.list_extend(args,configs)
  vim.list_extend(args,{'-q','--tb=short','--rootdir',root,'--confcutdir',root,
                        '--disable-plugin-autoload'})
  for _,path in ipairs(trust.exclusions(ctx,true)) do args[#args+1]='--ignore='..path end
  args[#args+1]=root
  execute('Pytest',args,root,'%f:%l: %m,%m',pytest_env())
end,{})
vim.api.nvim_create_user_command('MergeOpen',function(a)
  local root,ctx=trust.require(0,a.args)
  local target=platform.is_absolute(a.args) and a.args or (root..'/'..a.args)
  local file=assert(trust.path(target))
  if file.root~=root then error('Ruta fuera del proyecto') end
  local stages={}
  for i,name in ipairs({'BASE','OURS','THEIRS'}) do
    local r=require('dev.git').index(ctx,file.file,i)
    if r.code==0 then stages[#stages+1]={name=name,text=r.stdout} end
  end
  if #stages==0 then error('Git no contiene etapas de conflicto para este archivo') end
  vim.cmd.tabnew(vim.fn.fnameescape(file.file)); vim.cmd.diffthis()
  for _,s in ipairs(stages) do
    vim.cmd.vnew()
    vim.bo.buftype='nofile';vim.bo.bufhidden='wipe';vim.bo.swapfile=false
    vim.api.nvim_buf_set_lines(0,0,-1,false,vim.split(s.text,'\n',{plain=true,trimempty=true}))
    vim.api.nvim_buf_set_name(0,'conflicto://'..s.name..'/'..vim.fs.basename(file.file))
    vim.bo.modifiable=false; vim.cmd.diffthis()
  end
end,{nargs=1,complete='file'})
