local t = require('dev.tools')
local trust=require('dev.trust')
local ruff = t.dir .. '/python/bin/ruff'
local prettier = { javascript=true, javascriptreact=true, typescript=true, typescriptreact=true,
  html=true, css=true, scss=true, json=true, jsonc=true, yaml=true, markdown=true }
local function run(argv, options, timeout)
  if not t.available(argv) then error('No instalado: ' .. argv[1]) end
  return vim.system(argv, options):wait(timeout or 10000)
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
  if ft=='sh' and vim.fn.executable('shellcheck')==1 then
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
local function execute(title, command, root, efm)
  assert(trust.require(0,root)==root,'Raíz cambiada antes de ejecutar')
  if not t.available(command) then error('No instalado: '..command[1]) end
  vim.notify(title..' en '..root)
  vim.system(command,{cwd=root,text=true},function(r)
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
vim.api.nvim_create_user_command('TestProject',function()
  local root,ctx=trust.require(0)
  local py=root..'/.venv/bin/python'
  local local_env=vim.uv.fs_realpath(root..'/.venv')
  local pyreal=vim.uv.fs_realpath(py)
  -- Un venv convencional enlaza el binario de /usr/bin, pero la carpeta
  -- con las dependencias debe pertenecer al mismo proyecto autorizado.
  local system_ok=pyreal==vim.uv.fs_realpath('/usr/bin/python3')
  if not local_env or not trust.is_trusted(0,local_env) or vim.fn.executable(py)~=1
      or not (system_ok or trust.is_trusted(0,py)) then py=t.python() end
  local args={py,'-m','pytest','-q','--tb=short','--rootdir',root,'--confcutdir',root}
  for _, name in ipairs({'pytest.ini','pyproject.toml','tox.ini','setup.cfg','conftest.py'}) do
    local config=root..'/'..name
    if vim.uv.fs_lstat(config) then trust.require(0,config) end
  end
  for _,path in ipairs(trust.exclusions(ctx)) do args[#args+1]='--ignore='..path end
  args[#args+1]=root
  execute('Pytest',args,root,'%f:%l: %m,%m')
end,{})
vim.api.nvim_create_user_command('MergeOpen',function(a)
  local root,ctx=trust.require(0,a.args)
  local target=vim.startswith(a.args,'/') and a.args or (root..'/'..a.args)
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
