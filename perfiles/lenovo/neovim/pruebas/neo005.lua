-- Real execution harness: launch from a fresh isolated Neovim profile.
local root = assert(vim.env.NEO005_FIXTURES)
local a, b = root..'/proyecto uno', root..'/proyecto dos'
local failures = 0
local function check(label, fn)
  local ok, err = xpcall(fn, debug.traceback)
  if ok then print('PASS '..label)
  else failures = failures + 1; print('FAIL '..label..'\n'..err) end
end
local function edit(p)
  vim.cmd('edit! '..vim.fn.fnameescape(p))
end
local function task(cmd, from)
  local before = vim.fn.getqflist({ id = 0 }).id
  vim.cmd(cmd)
  assert(vim.wait(25000, function()
    return vim.fn.getqflist({ id = 0 }).id ~= before
  end, 30), 'operación sin respuesta: '..cmd)
  local q = vim.fn.getqflist({ context = 1, items = 1 })
  assert(q.context.dev_root == from, vim.inspect(q.context))
  return q
end

check('No se configura un proyecto no autorizado', function()
  edit(a..'/main.cpp')
  assert(not pcall(vim.cmd.DevCMakeConfigure))
  assert(not vim.uv.fs_lstat(a..'/.nvim-build'))
end)
check('CMake configure, build y CTest reales con cwd distinto en dos raíces', function()
  vim.cmd('cd '..vim.fn.fnameescape(root))
  local last = vim.fn.getqflist({nr = '$'}).nr
  for _, dir in ipairs({ a, b }) do
    edit(dir..(dir==a and '/main.cpp' or '/main.c'))
    vim.cmd.DevTrustProject()
    vim.cmd.DevCMakeConfigure()
  end
  assert(vim.wait(25000,function() return vim.fn.getqflist({nr='$'}).nr>=last+2 end,30), 'configuraciones simultáneas incompletas')
  local configured={}
  for n=last+1,last+2 do
    local q=vim.fn.getqflist({nr=n,context=1,items=1})
    assert(q.context.dev_code == 0, vim.inspect(q.items))
    configured[q.context.dev_root]=true
  end
  assert(configured[a] and configured[b])
  for _, dir in ipairs({a,b}) do
    edit(dir..(dir==a and '/main.cpp' or '/main.c'))
    for _, action in ipairs({ 'DevCMakeBuild', 'DevCTest' }) do
      local q = task(action, dir)
      assert(q.context.dev_code == 0, vim.inspect(q.items))
      if action == 'DevCTest' then
        local output = table.concat(vim.tbl_map(function(x) return x.text end, q.items), '\n')
        assert(output:find(dir == a and 'fixture_uno' or 'fixture_dos', 1, true))
      end
    end
  end
  assert(vim.uv.cwd() == root)
end)
check('Caché de la otra raíz y enlace a build externo no admitidos', function()
  edit(a..'/main.cpp')
  local build = a..'/.nvim-build'
  local cache = build..'/CMakeCache.txt'
  assert(vim.uv.fs_rename(cache, cache..'.original'))
  assert(vim.uv.fs_copyfile(b..'/.nvim-build/CMakeCache.txt', cache))
  assert(not pcall(vim.cmd.DevCMakeBuild))
  assert(vim.uv.fs_unlink(cache))
  assert(vim.uv.fs_rename(cache..'.original', cache))
  assert(vim.uv.fs_rename(build, build..'.original'))
  assert(vim.uv.fs_symlink(b..'/.nvim-build', build))
  assert(not pcall(vim.cmd.DevCTest))
  assert(vim.uv.fs_unlink(build))
  assert(vim.uv.fs_rename(build..'.original', build))
end)
check('SQL formateado con sqlparse no ejecuta sentencias ni cambia el disco', function()
  edit(a..'/consulta.sql')
  vim.bo.filetype = 'sql'
  local before = table.concat(vim.fn.readfile(a..'/consulta.sql'), '\n')
  vim.cmd.DevSqlFormat()
  local formatted = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n')
  assert(formatted:find('SELECT',1,true) and formatted:find('FROM',1,true) and vim.bo.modified)
  assert(table.concat(vim.fn.readfile(a..'/consulta.sql'), '\n') == before)
  assert(vim.deep_equal(require('dev.extra').sql_complete(0,'sel'), {'SELECT'}))
  assert(vim.bo.omnifunc == "v:lua.require'dev.extra'.sql_complete")
end)
check('Zsh comprueba sintaxis positiva y negativa sin ejecutar el script', function()
  edit(a..'/sintaxis.zsh'); vim.cmd.DevZshCheck()
  assert(vim.fn.getqflist({context=1}).context.dev_code == 0)
  assert(not vim.uv.fs_lstat(a..'/marcador.txt'))
  edit(a..'/error.zsh'); pcall(vim.cmd.DevZshCheck)
  assert(vim.fn.getqflist({context=1}).context.dev_code ~= 0)
end)
check('StyLua formatea el buffer Lua sin guardar', function()
  edit(a..'/modulo.lua')
  vim.cmd.FormatFile()
  local lines = vim.api.nvim_buf_get_lines(0,0,-1,false)
  assert(lines[1]:find('suma(a, b)',1,true) and #lines >= 4 and vim.bo.modified)
  assert(vim.fn.readfile(a..'/modulo.lua')[1]=='local function suma(a,b) return a+b end')
end)
check('Dockerfile: árbol sintáctico, navegación estructural y catálogo de fragmentos', function()
  edit(a..'/Dockerfile')
  assert(vim.bo.filetype == 'dockerfile')
  local parser = vim.treesitter.get_parser(0)
  assert(parser:parse()[1]:root():named_child_count() == 2)
  vim.api.nvim_win_set_cursor(0,{2,13})
  local was = vim.api.nvim_win_get_cursor(0)
  vim.cmd.DevSyntaxParent()
  assert(not vim.deep_equal(vim.api.nvim_win_get_cursor(0),was))
  vim.cmd.DevSyntaxPath()
  local original = vim.ui.select
  vim.ui.select = function(items,_,callback)
    assert(vim.deep_equal(items, {'etapa'}))
    callback(items[1])
  end
  local ok, err = pcall(vim.cmd.DevSnippets)
  vim.ui.select = original
  assert(ok,err)
  assert(vim.snippet.active())
  vim.snippet.stop()
  local contents = table.concat(vim.api.nvim_buf_get_lines(0,0,-1,false),'\n')
  assert(contents:find('AS etapa',1,true) and contents:find('WORKDIR /app',1,true))
end)
check('Revocar confianza impide CTest', function()
  edit(a..'/main.cpp')
  vim.cmd.DevUntrustProject()
  assert(not pcall(vim.cmd.DevCTest))
end)
if failures > 0 then vim.cmd('cquit '..failures) else vim.cmd('qa!') end
