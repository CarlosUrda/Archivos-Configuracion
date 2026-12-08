local M = {}
local trust=require('dev.trust')
function M.root(buf)
  local ctx=trust.context(buf)
  return ctx and ctx.root or nil
end
local function session(root)
  local dir=vim.fn.stdpath('state')..'/project-sessions-v2'
  vim.fn.mkdir(dir,'p',448)
  return dir..'/'..vim.fn.sha256(root)..'.json'
end
vim.api.nvim_create_user_command('ProjectSave', function()
  local root,ctx=trust.require(0)
  local paths={}
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    local candidate=trust.context(b)
    if vim.bo[b].buflisted and candidate and candidate.root==root and vim.uv.fs_stat(candidate.file) then
      paths[#paths+1]=candidate.file
    end
  end
  local p=session(root); local fd,tmp=vim.uv.fs_mkstemp(vim.fs.dirname(p)..'/.session-XXXXXX')
  assert(fd,tmp)
  local bytes=vim.json.encode({root=root,files=paths,current=ctx.file,cursor=vim.api.nvim_win_get_cursor(0)})..'\n'
  assert(vim.uv.fs_write(fd,bytes,0)==#bytes)
  assert(vim.uv.fs_close(fd)); assert(vim.uv.fs_rename(tmp,p))
end,{})
vim.api.nvim_create_user_command('ProjectLoad',function()
  local root=trust.require(0)
  local path=session(root)
  local stat=vim.uv.fs_lstat(path)
  if not stat or stat.type~='file' or stat.size>65536 then vim.notify('No hay sesión JSON válida'); return end
  local s=vim.json.decode(table.concat(vim.fn.readfile(path),'\n'))
  assert(type(s)=='table' and s.root==root and type(s.files)=='table' and #s.files<=1000,'Sesión inválida')
  local existing={}
  for _, f in ipairs(s.files) do
    if type(f)=='string' and vim.uv.fs_stat(f) and trust.is_trusted(0,f) then existing[#existing+1]=f end
  end
  local current=s.current
  local allow=type(current)=='string' and trust.is_trusted(0,current) and vim.uv.fs_stat(current)
  vim.cmd.tabnew()
  vim.t.dev_tab_root=root
  for _, f in ipairs(existing) do vim.fn.bufload(vim.fn.bufadd(f)) end
  if allow then
    vim.api.nvim_set_current_buf(vim.fn.bufadd(current))
    pcall(vim.api.nvim_win_set_cursor,0,s.cursor)
  end
end,{})
vim.api.nvim_create_user_command('ProjectOpen',function(a)
  local dir=vim.fn.fnamemodify(a.args,':p')
  local ctx=trust.path(dir)
  if not ctx or vim.fn.isdirectory(dir)~=1 then error('No es directorio de un proyecto inequívoco') end
  vim.cmd.tabnew()
  vim.t.dev_tab_root=ctx.root
  vim.cmd.edit(vim.fn.fnameescape(ctx.file))
end,{nargs=1,complete='dir'})
local function display(lines, ft)
  local b=vim.api.nvim_create_buf(false,true)
  vim.bo[b].buftype='nofile';vim.bo[b].bufhidden='wipe';vim.bo[b].swapfile=false
  vim.cmd.split();vim.api.nvim_win_set_buf(0,b)
  vim.api.nvim_buf_set_lines(b,0,-1,false,lines)
  vim.bo[b].filetype=ft
  vim.bo[b].modifiable=false
end
function M.git(operation)
  local _,ctx=trust.require(0)
  local adapter=require('dev.git')
  if operation=='diff' then
    local bytes=table.concat(vim.api.nvim_buf_get_lines(0,0,-1,false),'\n')
    if vim.bo.endofline then bytes=bytes..'\n' end
    local prior=adapter.index(ctx,ctx.file,0)
    if prior.code~=0 then error('No se pudo leer la versión del índice de este archivo') end
    display(vim.split(vim.diff(prior.stdout,bytes,{result_type='unified'}),'\n',{plain=true}),'diff')
    return
  end
  assert(operation=='log','Operación Git no válida')
  adapter.log(ctx,function(r)
    vim.schedule(function()
      -- No mostrar el resultado en otro proyecto si el foco cambió o se revocó.
      local here=trust.context(0)
      if not here or here.root~=ctx.root or not trust.is_trusted(0) then return end
      display(vim.split(r.code==0 and r.stdout or r.stderr,'\n',{plain=true}),'git')
    end)
  end)
end
local function home()
  local buf=vim.api.nvim_create_buf(false,true)
  vim.api.nvim_set_current_buf(buf)
  vim.bo[buf].buftype='nofile'
  vim.bo[buf].bufhidden='wipe'
  vim.bo[buf].swapfile=false
  vim.api.nvim_buf_set_lines(buf,0,-1,false,{
    'Neovim · Desarrollo', '', '  Espacio e   Explorar archivos',
    '  Espacio ff  Buscar archivos', '  Espacio fr  Archivos recientes',
    '  Espacio po  Abrir un proyecto', '  Espacio tt  Terminal',
    '  Espacio fk  Atajos', '',
    '  :DevTrustProject  Solo en proyectos que hayas revisado.',
  })
  vim.bo[buf].modifiable=false
  vim.wo.number=false
  vim.wo.relativenumber=false
end
vim.api.nvim_create_user_command('DevHome',home,{})
vim.api.nvim_create_autocmd('VimEnter',{
  group=vim.api.nvim_create_augroup('DevHome',{clear=true}),
  callback=function()
    if #vim.api.nvim_list_uis()>0 and vim.fn.argc()==0 and vim.api.nvim_buf_get_name(0)==''
      and not vim.bo.modified and vim.api.nvim_buf_line_count(0)==1
      and vim.api.nvim_get_current_line()=='' then home() end
  end,
})
return M
