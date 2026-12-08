local base = vim.fn.getcwd()..'/fixture'
local function check(name, thunk)
  local ok,err=xpcall(thunk,debug.traceback)
  print((ok and 'PASS ' or 'FAIL ')..name)
  if not ok then print(err); vim.g.test_fail=(vim.g.test_fail or 0)+1 end
end
local function edit(f)
  vim.cmd('edit! '..vim.fn.fnameescape(base..'/'..f))
  return vim.api.nvim_get_current_buf()
end
local function ready(b,name)
  local client
  assert(vim.wait(30000,function()
    client=vim.lsp.get_clients({bufnr=b,name=name})[1]
    return client and client.initialized
  end,35),'sin LSP '..name)
  return client
end
local function req(client, b, method, params)
  local r=assert(client:request_sync(method,params,5000,b),method..': timeout')
  assert(not r.err,vim.inspect(r.err))
  return r.result
end
local function at(b, line, col)
  return { textDocument={uri=vim.uri_from_bufnr(b)},position={line=line,character=col} }
end
local function trees(b)
  local parser=assert(vim.treesitter.get_parser(b)); assert(parser:parse()[1]); assert(vim.treesitter.highlighter.active[b])
end
check('Lua, tema y opciones',function()
  local config=vim.fn.stdpath('config')
  for _,p in ipairs(vim.fn.glob(config..'/**/*.lua',false,true)) do assert(loadfile(p)) end
  assert(vim.g.colors_name=='tokyonight-night')
  assert(vim.o.exrc==false)
end)
check('Proyecto no confiado: LSP y ejecución bloqueados; autorización explícita',function()
  local b=edit('main.c'); vim.wait(200)
  assert(#vim.lsp.get_clients({bufnr=b})==0)
  assert(not pcall(vim.cmd.MakeProject))
  vim.cmd.DevTrustProject()
  assert(require('dev.trust').is_trusted(b,base))
  vim.cmd.bwipeout()
end)
check('C clangd: definición, documentación, completado, Treesitter y gitsigns',function()
  local b=edit('main.c'); local c=ready(b,'clangd'); trees(b)
  local d=req(c,b,'textDocument/definition',at(b,2,19)); assert(type(d)=='table' and #d>0)
  assert(req(c,b,'textDocument/hover',at(b,2,19))~=nil)
  local p=at(b,2,19); p.context={triggerKind=1}
  local complete=req(c,b,'textDocument/completion',p); assert(#(complete.items or complete)>0)
  assert(vim.wait(4000,function() return (vim.b[b].gitsigns_status_dict or {}).added~=nil end))
  assert(vim.b[b].gitsigns_status_dict.added > 0)
end)
check('Python pylsp: semántica, diagnóstico real, formato y EditorConfig',function()
  local b=edit('calc.py'); local c=ready(b,'pylsp'); trees(b)
  assert(vim.bo[b].shiftwidth==2, tostring(vim.bo[b].shiftwidth))
  local d=req(c,b,'textDocument/definition',at(b,4,14)); assert(type(d)=='table' and #d>0)
  b=edit('bad.py'); ready(b,'pylsp')
  assert(vim.wait(8000,function() return #vim.diagnostic.get(b)>0 end), 'sin diagnóstico')
  b=edit('format.py'); vim.cmd.FormatFile()
  assert(vim.api.nvim_buf_get_lines(b,0,1,false)[1]=='x = 2'); assert(vim.bo.modified)
  vim.cmd.undo()
end)
for _, pair in ipairs({
  {'sample.ts','ts_ls'},{'test.sh','bashls'},{'test.json','jsonls'},{'test.yaml','yamlls'},
  {'sample.html','html'},{'style.css','css'},{'test.toml','taplo'},{'test.md','markdown'},
  {'lua_test.lua','lua_ls'},{'CMakeLists.txt','cmake'},
}) do check(pair[2]..': inicialización',function() ready(edit(pair[1]),pair[2]) end) end
check('Treesitter: gramáticas C++, SQL, Docker, Make',function()
  for _,lang in ipairs({'cpp','sql','dockerfile','make','toml','markdown','yaml','typescript'}) do
    assert(vim.treesitter.language.add(lang),'no se pudo cargar '..lang)
    assert(vim.treesitter.query.get(lang,'highlights'),'sin query '..lang)
  end
end)
check('Markdown: limpieza manual, no automática',function()
  local b=edit('test.md')
  vim.api.nvim_buf_set_lines(b,0,-1,false,{'uno  ','dos'})
  vim.cmd.TrimWhitespace(); assert(vim.api.nvim_buf_get_lines(b,0,1,false)[1]=='uno')
  vim.cmd.undo()
end)
check('Telescope archivos, búsqueda de contenido, sesiones y árbol de trabajo',function()
  vim.cmd('cd '..vim.fn.fnameescape(base))
  edit('calc.py')
  assert(require('dev.projects').root()==base)
  assert(vim.system({'rg','-l','doubled',base},{text=true}):wait().stdout:find('calc.py',1,true))
  vim.fn.maparg(' ff','n',false,true).callback()
  assert(vim.wait(3000,function() return vim.bo.filetype=='TelescopePrompt' end))
  local p=require('telescope.actions.state').get_current_picker(vim.api.nvim_get_current_buf())
  assert(vim.wait(3000,function() return p.manager and p.manager:num_results()>0 end))
  require('telescope.actions').close(vim.api.nvim_get_current_buf())
  vim.fn.maparg(' fg','n',false,true).callback()
  assert(vim.wait(3000,function() return vim.bo.filetype=='TelescopePrompt' end))
  local live=require('telescope.actions.state').get_current_picker(vim.api.nvim_get_current_buf())
  live:set_prompt('doubled')
  assert(vim.wait(5000,function() return live.manager and live.manager:num_results()>0 end), 'Picker live_grep sin resultado')
  require('telescope.actions').close(vim.api.nvim_get_current_buf())
  vim.cmd.ProjectSave()
  vim.cmd.ProjectLoad()
end)
check('DAP Python: parada, pila, variables y paso sobre línea',function()
  vim.cmd('cd '..vim.fn.fnameescape(base))
  edit('calc.py')
  vim.cmd('Lazy load nvim-dap')
  local dap=require('dap'); dap.set_log_level('TRACE'); assert(dap.adapters.python)
  -- A synthetic run opens all language servers in succession. Release them
  -- before the independent debugger tests so they do not compete on the 2-core host.
  for _,c in ipairs(vim.lsp.get_clients()) do c:stop(false) end
  vim.wait(6500,function() return #vim.lsp.get_clients()==0 end,50)
  local stops=0
  dap.listeners.after.event_stopped['synthetic']=function() stops=stops+1 end
  vim.api.nvim_win_set_cursor(0,{5,0}); dap.set_breakpoint()
  local cfg=vim.deepcopy(dap.configurations.python[1]); cfg.program=base..'/calc.py'; cfg.cwd=base
  dap.run(cfg)
  assert(vim.wait(35000,function() return stops>=1 and dap.session() and dap.session().current_frame end,25),'sin interrupción')
  local session=dap.session(); local names,frames
  session:request('stackTrace',{threadId=session.stopped_thread_id},function(err,r) if not err then frames=r.stackFrames end end)
  assert(vim.wait(5000,function() return frames and #frames>0 end))
  session:request('scopes',{frameId=frames[1].id},function(err,r) if not err then names=r.scopes end end)
  assert(vim.wait(5000,function() return names and #names>0 end))
  dap.step_over()
  assert(vim.wait(5000,function() return stops>=2 end),'sin segundo punto')
  dap.clear_breakpoints(); dap.continue()
  assert(vim.wait(7500,function() return not dap.session() end), 'no terminó depuración')
end)
check('DAP GDB: parada y paso sobre línea en ELF C',function()
  vim.cmd('cd '..vim.fn.fnameescape(base))
  edit('main.c')
  local dap=require('dap'); dap.set_log_level('TRACE'); assert(dap.adapters.gdb)
  dap.clear_breakpoints()
  local stops=0; dap.listeners.after.event_stopped['synthetic']=function() stops=stops+1 end
  vim.api.nvim_win_set_cursor(0,{3,0}); dap.set_breakpoint()
  local cfg=vim.deepcopy(dap.configurations.c[1]); cfg.program=base..'/main'; cfg.cwd=base
  dap.run(cfg)
  assert(vim.wait(10000,function() return stops>=1 and dap.session() and dap.session().current_frame end,25),'sin interrupción GDB')
  dap.step_over()
  assert(vim.wait(5000,function() return stops>=2 end),'sin segundo punto GDB')
  dap.clear_breakpoints(); dap.continue()
  assert(vim.wait(7500,function() return not dap.session() end), 'no terminó depuración')
end)
check('Pytest: ejecución y quickfix',function()
  edit('calc.py')
  vim.cmd.TestProject()
  assert(vim.wait(6000,function() return vim.fn.getqflist({title=1}).title=='Pytest · salida 0' end),'resultado Pytest no acreditado')
end)
check('Archivo grande: no Treesitter ni LSP',function()
  local f=base..'/big.py'
  vim.fn.writefile({('x=1234567890\n'):rep(100000)},f,'b')
  local b=edit('big.py')
  assert(vim.b[b].dev_large)
  assert(not vim.treesitter.highlighter.active[b])
  assert(#vim.lsp.get_clients({bufnr=b})==0)
end)
if (vim.g.test_fail or 0)>0 then vim.cmd('cquit '..vim.g.test_fail) else vim.cmd('qa!') end
