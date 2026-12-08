vim.o.lines=40
local base=assert(vim.env.NEO_PYTEST_FIXTURE)
local function project(name)
  vim.cmd.cclose()
  vim.cmd.edit({args={base..'/'..name..'/source.py'},bang=true})
  vim.cmd.DevTrustProject()
end
for _,case in ipairs({'inherited','local-conf','setup-conf','hidden-toml','hidden-ini','pyproject-conf','nested-local','nested-scope'}) do
  project(case)
  local token=base..'/'..case..'/'..case..'.passed'
  vim.fn.setqflist({},' ',{title='Esperando caso '..case})
  vim.cmd.TestProject()
  assert(vim.wait(10000,function()
    local t=vim.fn.getqflist({title=1}).title
    return type(t)=='string' and t:find('Pytest · salida ',1,true)
  end), 'Pytest no devolvió resultado')
  local q=vim.fn.getqflist({title=1,items=1})
  assert(q.title=='Pytest · salida 0',vim.inspect(q.items))
  assert(vim.uv.fs_stat(token),'Falta confirmación del caso '..case)
  print('PASS pytest 9.2.0 '..case)
end
project('symlink')
local ok,err=pcall(vim.cmd.TestProject)
assert(not ok and tostring(err):find('Configuración pytest no regular',1,true),tostring(err))
print('PASS pytest 9.2.0 rechaza .pytest.ini enlazado fuera de la raíz')
assert(vim.uv.fs_unlink(base..'/symlink/.pytest.ini'))
ok,err=pcall(vim.cmd.TestProject)
assert(not ok and tostring(err):find('Conftest pytest no regular',1,true),tostring(err))
print('PASS pytest 9.2.0 rechaza conftest.py enlazado fuera de la raíz')
project('nested-link')
vim.fn.setqflist({},' ',{title='Esperando rechazo de conftest anidado'})
vim.cmd.TestProject()
assert(vim.wait(10000,function()
  return vim.fn.getqflist({title=1}).title:find('Pytest · salida ',1,true)
end),'Pytest no rechazó el conftest anidado')
assert(vim.fn.getqflist({title=1}).title~='Pytest · salida 0','Pytest aceptó un conftest anidado enlazado')
local output={}
for _,item in ipairs(vim.fn.getqflist()) do output[#output+1]=item.text end
assert(table.concat(output,'\n'):find('Conftest pytest no autorizado',1,true),vim.inspect(output))
print('PASS pytest 9.2.0 rechaza conftest.py anidado con destino externo')

local function outcome()
  vim.fn.setqflist({},' ',{title='Esperando caso hardlink'})
  vim.cmd.TestProject()
  assert(vim.wait(10000,function()
    return vim.fn.getqflist({title=1}).title:find('Pytest · salida ',1,true)
  end),'Pytest no devolvió resultado')
  local lines={}
  for _,item in ipairs(vim.fn.getqflist()) do lines[#lines+1]=item.text end
  return vim.fn.getqflist({title=1}).title,table.concat(lines,'\n')
end
project('nested-hardlink')
local result, msg=outcome()
assert(result~='Pytest · salida 0' and msg:find('Conftest pytest no autorizado',1,true),msg)
assert(not msg:find('conftest-hardlink fue ejecutado',1,true),msg)
print('PASS rechaza conftest hardlink anidado sin ejecutarlo')
project('config-hardlink')
result,msg=outcome()
assert(result~='Pytest · salida 0' and msg:find('Configuración pytest no acreditada',1,true),msg)
print('PASS rechaza configuración hardlink antes de interpretarla')
project('collection-hardlink')
result,msg=outcome()
assert(result=='Pytest · salida 0' and msg:find('1 passed',1,true),msg)
print('PASS no colecciona un test hardlink y conserva el test regular')
