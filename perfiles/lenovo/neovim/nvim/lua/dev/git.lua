-- El adaptador solo expone Git de lectura. El diff de archivos de trabajo se
-- calcula en memoria: Git nunca recibe contenido de trabajo para filtros clean.
local M = {}
local trust=require('dev.trust')
local uv=vim.uv
local platform=require('dev.platform')
local git='/usr/bin/git'
local empty='/dev/null'
local hooks=empty
if platform.windows then
  local data=platform.absolute(vim.fn.stdpath('data'))
  git=data..'/tools/git/cmd/git.exe'
  if platform.real(git)~=git then git=nil end
  empty=data..'/tools/empty-git-config'
  hooks=data..'/tools/no-hooks'
end
local function ready()
  if not platform.windows then return true end
  local stat=vim.uv.fs_lstat(empty)
  local dir=platform.real(hooks)==hooks and vim.uv.fs_scandir(hooks)
  return git and platform.real(git)==git and platform.real(empty)==empty and stat and stat.size==0
    and stat.type=='file' and dir and vim.uv.fs_scandir_next(dir)==nil
end
local safe={git or '','--no-pager','--no-optional-locks','--literal-pathspecs',
  '-c','core.fsmonitor=false','-c','core.hooksPath='..hooks,'-c','core.attributesFile='..empty,
  '-c','gc.auto=0','-c','maintenance.auto=false','-c','protocol.allow=never'}
local function env()
  local e=vim.fn.environ()
  for k in pairs(e) do if vim.startswith(platform.windows and k:upper() or k,'GIT_') then e[k]=nil end end
  e.GIT_CONFIG_NOSYSTEM='1'
  e.GIT_CONFIG_GLOBAL=empty
  e.GIT_NO_LAZY_FETCH='1'
  e.GIT_ALLOW_PROTOCOL=''
  e.GIT_OPTIONAL_LOCKS='0'
  e.GIT_TERMINAL_PROMPT='0'
  e.GIT_ATTR_NOSYSTEM='1'
  return e
end
local function git_real(p)
  if platform.windows then return platform.real(platform.absolute(p)) end
  return uv.fs_realpath(p)
end
local function boundary(ctx)
  if not ctx.git then return end
  local dot=ctx.root..'/.git'
  local s=uv.fs_lstat(dot)
  if not s or platform.windows and platform.real(dot)~=dot then return end
  if s.type=='directory' then return dot end
  if s.type~='file' or s.size>4096 then return end
  local function line(name)
    local f=uv.fs_open(name,'r',0)
    if not f then return end
    local text=uv.fs_read(f,4096,0)
    uv.fs_close(f)
    return text and vim.trim(text)
  end
  local gitdir=(line(dot) or ''):match('^gitdir: (.+)$')
  if not gitdir then return end
  if not platform.is_absolute(gitdir) then gitdir=ctx.root..'/'..gitdir end
  gitdir=git_real(gitdir)
  if not gitdir or not vim.fs.dirname(gitdir):match('/%.git/worktrees$') then return end
  local backlink=line(gitdir..'/gitdir')
  if backlink and git_real(backlink)==dot then return gitdir end
end
local function rel(ctx,path)
  if path==ctx.root then return end
  return vim.startswith(path,ctx.root..'/') and path:sub(#ctx.root+2) or nil
end
local function spawn(ctx,args,options,cb)
  assert(ready(),'Configuración Git privada no disponible')
  local base=vim.deepcopy(safe)
  vim.list_extend(base,{'-C',ctx.root,'--git-dir',assert(boundary(ctx)),'--work-tree',ctx.root})
  vim.list_extend(base,args)
  local spec=vim.tbl_extend('force',options or {},{
    cwd=ctx.root,env=env(),clear_env=true,
  })
  return vim.system(base,spec,cb)
end
local function checked(ctx)
  local now=trust.assert_path(ctx.lexical)
  assert(now.root==ctx.root and now.ino==ctx.ino and now.dev==ctx.dev,'Raíz Git cambiada')
  assert(boundary(now),'Raíz Git no reconocida')
  return now
end
function M.log(ctx,cb)
  ctx=checked(ctx)
  return spawn(ctx,{'log','--no-ext-diff','--no-textconv','-35','--oneline','--decorate'},
    {text=true},cb)
end
function M.index(ctx,path,stage)
  ctx=checked(ctx)
  local file=trust.assert_path(ctx.lexical,{path})
  assert(file.root==ctx.root)
  assert(stage==0 or stage==1 or stage==2 or stage==3)
  local s=string.format(':%s%s',stage==0 and '' or (stage..':'),assert(rel(ctx,path),'No es archivo de la raíz'))
  return spawn(ctx,{'show','--no-ext-diff','--no-textconv','--end-of-options',s},{text=true}):wait(3000)
end

local function reject(cb,why)
  vim.schedule(function() cb({code=126,signal=0,stdout='',stderr='Adaptador Git: '..why}) end)
end
local function gs_safe(argv,opts,cb)
  if vim.in_fast_event() then
    vim.schedule(function() gs_safe(argv,opts,cb) end)
    return
  end
  if not ready() then return reject(cb,'configuración Git privada no disponible') end
  if argv[1]~='git' then return reject(cb,'ejecutable desconocido') end
  if #argv==2 and argv[2]=='--version' then
    return vim.system({git,'--version'},{cwd=platform.windows and vim.fs.dirname(git) or '/',env=env(),clear_env=true,text=true},cb)
  end
  opts=opts or {}
  local ctx=opts.cwd and trust.check_path(opts.cwd)
  if not ctx then return reject(cb,'proyecto no autorizado') end
  local gd=boundary(ctx)
  if not gd then return reject(cb,'repositorio no reconocido') end
  local i=2
  while i<=#argv do
    local a,b=argv[i],argv[i+1]
    if a=='--no-pager' or a=='--no-optional-locks' or a=='--literal-pathspecs' then
      i=i+1
    elseif a=='-c' and (b=='gc.auto=0' or b=='core.quotepath=off') then
      i=i+2
    elseif a=='--git-dir' and b and git_real(b)==gd then
      i=i+2
    elseif a=='--work-tree' and b and git_real(b)==ctx.root then
      i=i+2
    else break end
  end
  local cmd=argv[i]
  local rest=vim.list_slice(argv,i+1)
  local allowed={rev_parse=true,ls_files=true,show=true,blame=true,log=true,config=true,diff=true}
  if not cmd or not allowed[(cmd:gsub('-','_'))] then return reject(cb,'operación fuera del contrato de lectura') end
  if cmd=='config' and (#rest~=1 or rest[1]~='user.name') then return reject(cb,'consulta de configuración fuera del contrato') end
  if cmd=='diff' and not vim.tbl_contains(rest,'--cached') then return reject(cb,'diff de trabajo se calcula dentro del editor') end
  if cmd=='blame' and not vim.tbl_contains(rest,'--contents') then
    return reject(cb,'blame requiere contenido explícito del editor')
  end
  if cmd=='ls-files' then
    local last=rest[#rest]
    if not last or last:sub(1,1)=='-' or not trust.check_path(ctx.lexical,last) then
      return reject(cb,'ruta ls-files no autorizada')
    end
  end
  if cmd=='blame' then
    local last=rest[#rest]
    if not last or not trust.check_path(ctx.lexical,last) then return reject(cb,'ruta blame no autorizada') end
    -- No entregar un enlace arbitrario al lector de revisiones de Git.
    for j=#rest-1,1,-1 do
      if rest[j]=='--ignore-revs-file' then table.remove(rest,j+1); table.remove(rest,j) end
    end
  end
  local args={cmd}
  if cmd=='blame' then args[#args+1]='--no-textconv'
  elseif cmd=='show' or cmd=='diff' or cmd=='log' then
    vim.list_extend(args,{'--no-ext-diff','--no-textconv'})
  end
  vim.list_extend(args,rest)
  -- El chequeo se repite en el punto de creación de cada subproceso, no
  -- únicamente al registrar el plugin ni al asociar un buffer.
  if not trust.check_path(ctx.lexical) then return reject(cb,'confianza revocada') end
  return spawn(ctx,args,opts,cb)
end
function M.install_gitsigns_adapter()
  -- Preload antes de que lazy procese plugin/gitsigns.lua. Tanto el módulo
  -- de versión como git/cmd capturan la función al resolverse el require.
  local previous=package.loaded['gitsigns.system']
  if previous then assert(previous.dev_secure,'Gitsigns se cargó antes del adaptador');return end
  assert(not package.loaded['gitsigns.git.cmd'],'Gitsigns se cargó antes del adaptador')
  package.preload['gitsigns.system']=function() return {system=gs_safe,dev_secure=true} end
end
return M
