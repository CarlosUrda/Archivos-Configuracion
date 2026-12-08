-- Autorización local por raíz real, sin ejecutar Git ni archivos del proyecto.
local M = {}
local uv = vim.uv
local markers = { '.git', 'pyproject.toml', 'package.json', 'CMakeLists.txt', 'compile_commands.json',
                  'tsconfig.json', 'jsconfig.json', '.luarc.json', '.luarc.jsonc', 'taplo.toml', 'Makefile' }
local platform = require('dev.platform')
local absolute = platform.absolute
local grants = {} -- Windows: memoria exclusiva de esta instancia, nunca disco.
local function under(path, root)
  return path == root or vim.startswith(path, root .. '/')
end
local function real(path)
  if platform.windows then
    local ok, native = pcall(require, 'dev.windows_path')
    return ok and native.leaf(path) or nil
  end
  local r = uv.fs_realpath(path)
  if r then return r end
  -- Solo una hoja/rama ausente, nunca enlaces rotos ni componentes no-directorio.
  local parent = vim.fs.dirname(path)
  if parent == path or uv.fs_lstat(path) then return end
  local p = real(parent)
  if not p then return end
  local stat = uv.fs_stat(p)
  if stat and stat.type ~= 'directory' then return end
  return p .. '/' .. vim.fs.basename(path)
end
local function marker_root(start)
  local path = start
  local soft
  while path and not platform.is_root(path) do
    for _, name in ipairs(markers) do
      local m = uv.fs_lstat(path .. '/' .. name)
      if m then
        if m.type == 'link' or platform.windows and platform.real(path .. '/' .. name) == nil or (m.type ~= 'file' and (name ~= '.git' or m.type ~= 'directory')) then return end
        return path, name == '.git'
      end
    end
    local ec = uv.fs_lstat(path .. '/.editorconfig')
    if not soft and ec and ec.type == 'file' then soft = path end
    local d = vim.fs.dirname(path)
    if d == path then break end
    path = d
  end
  return soft, false
end

function M.path(path)
  path = absolute(path)
  if not path then return end
  local actual = real(path)
  if not actual then return end
  local function dir(value)
    local s = uv.fs_stat(value)
    return s and s.type == 'directory' and value or vim.fs.dirname(value)
  end
  local lexical, git = marker_root(dir(path))
  local canonical, realgit = marker_root(dir(actual))
  local root = lexical and platform.real(lexical) or nil
  local home
  if platform.windows then
    home=platform.home()
    if not home then return end
  else
    home=uv.fs_realpath(vim.env.HOME)
  end
  if not root or platform.is_root(root) or root == home or root ~= canonical
      or git ~= realgit or not under(actual,root) then return end
  -- Un directorio enlazado puede exhibir los marcadores del destino a la
  -- búsqueda léxica; comprueba el dueño del directorio *anterior* a cada enlace.
  if not platform.windows then
    local prefix=''
    for segment in path:gmatch('[^/]+') do
      local previous=prefix=='' and '/' or prefix
      prefix=prefix..'/'..segment
      local link=uv.fs_lstat(prefix)
      if link and link.type=='link' then
        local owner=marker_root(previous)
        if owner then
          local actual_owner=uv.fs_realpath(owner)
          if actual_owner~=uv.fs_realpath(vim.env.HOME) and actual_owner~=root then return end
        end
      end
    end
  end
  local dev,ino=platform.identity(root)
  if dev==nil or ino==nil then return end
  return { root=root, file=actual, lexical=path, git=git, dev=dev, ino=ino }
end

function M.context(buf)
  if not buf or buf == 0 then buf = vim.api.nvim_get_current_buf() end
  if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= '' then return end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == '' and buf == vim.api.nvim_get_current_buf() then name = vim.t.dev_tab_root or '' end
  return M.path(name)
end

local function store(create)
  local dir = vim.fn.stdpath('state') .. '/dev-trust-v2'
  if create then
    vim.fn.mkdir(vim.fs.dirname(dir), 'p', 448)
    uv.fs_mkdir(dir,448)
  end
  local st = uv.fs_lstat(dir)
  if not st or st.type ~= 'directory' or st.uid ~= uv.getuid() or st.mode % 64 ~= 0
      or uv.fs_realpath(dir) ~= dir then return end
  return dir
end
local function key(root)
  return vim.fn.sha256(root) .. '.json'
end
local function grant(ctx)
  if platform.windows then
    local g=grants[ctx.root]
    return g and g.dev==ctx.dev and g.ino==ctx.ino or false
  end
  local dir = store(false)
  if not dir then return false end
  local path = dir .. '/' .. key(ctx.root)
  local st = uv.fs_lstat(path)
  if not st or st.type ~= 'file' or st.uid ~= uv.getuid() or st.mode % 64 ~= 0 or st.size > 4096 then return false end
  local fd = uv.fs_open(path,'r',0)
  if not fd then return false end
  local open_st = uv.fs_fstat(fd)
  local ok_open = open_st and open_st.ino == st.ino and open_st.dev == st.dev
  local bytes = ok_open and uv.fs_read(fd,st.size,0)
  uv.fs_close(fd)
  if not bytes then return false end
  local ok, r = pcall(vim.json.decode,bytes)
  return ok and type(r) == 'table' and r.version == 2 and r.allow == true
    and r.root == ctx.root and r.dev == ctx.dev and r.ino == ctx.ino
end

local function targets_ok(ctx, targets)
  if not targets then return true end
  if type(targets) == 'string' then targets={targets} end
  for _, t in ipairs(targets) do
    local p=absolute(t,ctx.root)
    local other=p and M.path(p)
    if not other or other.root ~= ctx.root or other.dev ~= ctx.dev or other.ino ~= ctx.ino then return false end
  end
  return true
end
local function checked(ctx,targets)
  return ctx and grant(ctx) and targets_ok(ctx,targets) and ctx or nil
end
function M.is_trusted(buf,targets) return checked(M.context(buf),targets) ~= nil end
function M.check_path(path,targets) return checked(M.path(path),targets) end
function M.require(buf,targets)
  local ctx=checked(M.context(buf),targets)
  if not ctx then error('Ruta o proyecto sin autorización válida: revisa la raíz y usa :DevTrustProject', 2) end
  return ctx.root,ctx
end
function M.assert_path(path,targets)
  local ctx=M.check_path(path,targets)
  if not ctx then error('Ruta o proyecto sin autorización válida: '..tostring(path), 2) end
  return ctx
end

-- Descubrimiento acotado: si no podemos garantizar exclusiones, no se
-- llama a recursión de un subproceso. No se atraviesan enlaces ni proyectos hijos.
local omitted={['.git']=true,['.venv']=true,['node_modules']=true,['__pycache__']=true,
  ['.cache']=true,['.pytest_cache']=true,['.tox']=true,['.mypy_cache']=true,['build']=true,
  ['dist']=true,['.cmake']=true}
function M.exclusions(ctx, guard_files)
  local function check_root(d)
    local p,git=marker_root(d)
    return p==ctx.root and git==ctx.git
  end
  local roots={}
  local seen=0
  local function scan(dir)
    local entries=assert(uv.fs_scandir(dir),'No se pudo verificar el árbol de este proyecto')
    while true do
      local name,kind=uv.fs_scandir_next(entries)
      if not name then break end
      seen=seen+1
      if seen>30000 then error('Árbol demasiado grande para una operación recursiva comprobada; acota el proyecto') end
      local path=dir..'/'..name
      if not kind then local st=uv.fs_lstat(path); kind=st and st.type end
      local excluded_file=false
      if guard_files and kind=='file' then
        local info=uv.fs_lstat(path)
        excluded_file=not info or info.type~='file'
          or (platform.windows and platform.real(path)~=path)
          or (not platform.windows and info.nlink~=1)
      end
      if excluded_file or omitted[name] or kind=='link' or (kind=='directory' and (not check_root(path)
          or platform.windows and platform.real(path)~=path)) then
        roots[#roots+1]=path
      elseif kind=='directory' then
        scan(path)
      end
    end
  end
  scan(ctx.root)
  table.sort(roots)
  return roots
end

local function update(ctx, allow)
  if platform.windows then
    grants[ctx.root]=allow and {dev=ctx.dev,ino=ctx.ino} or nil
    return
  end
  local dir = assert(store(true),'Registro de confianza no disponible o permisos inseguros')
  -- Sin lectura-modificación-escritura global. Un archivo por raíz, cambio
  -- linealizable mediante rename; la última publicación para esa raíz prevalece.
  local fd,tmp=uv.fs_mkstemp(dir..'/.record-XXXXXX')
  assert(fd,tmp)
  local content = vim.json.encode({version=2,root=ctx.root,dev=ctx.dev,ino=ctx.ino,allow=allow})..'\n'
  local ok, err=pcall(function()
    assert(uv.fs_write(fd,content,0)==#content)
    assert(uv.fs_fsync(fd))
    assert(uv.fs_close(fd)); fd=nil
    assert(uv.fs_rename(tmp,dir..'/'..key(ctx.root))); tmp=nil
    local d = assert(uv.fs_open(dir,'r',0))
    local flushed = uv.fs_fsync(d)
    uv.fs_close(d)
    assert(flushed,'No se pudo sincronizar el registro ya publicado')
  end)
  if fd then uv.fs_close(fd) end
  if tmp then uv.fs_unlink(tmp) end
  if not ok then error(err,2) end
end

local watcher
local function revoke_live()
  for _, c in ipairs(vim.lsp.get_clients()) do
    if c.config._dev_authorized and not M.check_path(c.config.root_dir) then c:stop(true) end
  end
  local g = package.loaded.gitsigns
  if g then
    for _,b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.b[b].gitsigns_head and not M.is_trusted(b) then pcall(g.detach,b) end
    end
  end
  local dap = package.loaded.dap
  if dap then
    for _,s in pairs(dap.sessions()) do
      local cwd=s.config and s.config.cwd
      if type(cwd)=='string' and not M.check_path(cwd) then
        -- La sesión existente se desconecta; no se inicia un comando nuevo del proyecto.
        pcall(s.request,s,'disconnect',{terminateDebuggee=true},function() s:close() end)
      end
    end
  end
end
function M.watch()
  if watcher or platform.windows then return end
  local dir=store(true)
  if not dir then return end
  watcher=uv.new_fs_event()
  local status=watcher:start(dir,{},vim.schedule_wrap(function(err)
    if not err then revoke_live() end
  end))
  if not status then watcher:close(); watcher=nil end
end
vim.api.nvim_create_user_command('DevTrustProject',function()
  local ctx=assert(M.context(),'No hay una raíz inequívoca; abre un archivo de un proyecto real')
  update(ctx,true); M.watch()
  vim.notify('Confianza registrada para '..ctx.root..'. Vuelve a abrir el archivo para activar LSP.')
end,{})
vim.api.nvim_create_user_command('DevUntrustProject',function()
  local ctx=assert(M.context(),'No hay una raíz inequívoca para revocar')
  update(ctx,false); revoke_live()
  vim.notify('Confianza revocada para '..ctx.root)
end,{})
return M
