local ok,why=xpcall(function()
  vim.o.lines=40
  local p=require('dev.platform')
  local trust=require('dev.trust')
  local root=assert(p.absolute(vim.env.NEOVIM_R2_FIXTURE))
  local a,b=root..'/proyecto A',root..'/proyecto B'
  local function edit(path) vim.cmd.cclose(); vim.cmd.edit(vim.fn.fnameescape(path)) end
  edit(a..'/test_base.py')
  assert(trust.context().root==a)
  assert(not trust.is_trusted())
  assert(not pcall(vim.cmd.TestProject))
  vim.cmd.DevTrustProject()
  assert(trust.is_trusted() and not trust.check_path(b))
  assert(not trust.path(a..'/ajeno/test_base.py'))
  assert(not trust.check_path(a,{b..'/test_base.py'}))
  vim.cmd.TestProject()
  assert(vim.wait(10000,function()
    return vim.fn.getqflist({title=1}).title=='Pytest · salida 0'
  end),'Pytest del perfil no autorizado/cargó ancestros')
  vim.cmd.cclose()
  vim.cmd.DevUntrustProject(); assert(not trust.is_trusted() and not pcall(vim.cmd.TestProject))
  vim.cmd.DevTrustProject()
  edit(a..'/test.ps1'); vim.cmd.DevPsParse()
  assert(vim.fn.getqflist({title=1}).title=='PowerShell Parser · salida 0')
  edit(a..'/test.ahk'); vim.cmd.DevAhkValidate()
  assert(vim.fn.getqflist({title=1}).title=='AutoHotkey /Validate · salida 0')
  edit(a..'/consulta.sql')
  vim.bo.filetype='sql'
  vim.cmd.DevSqlFormat()
  assert(table.concat(vim.api.nvim_buf_get_lines(0,0,-1,false),' '):find('SELECT',1,true))
  vim.cmd.edit({bang=true,args={a..'/main.c'}})
  assert(not vim.uv.fs_lstat(a..'/.nvim-build'))
  for _, cmd in ipairs({'DevCMakeConfigure','DevCMakeBuild','DevCTest'}) do
    local prev=vim.fn.getqflist({id=0}).id
    vim.cmd(cmd)
    assert(vim.wait(45000,function() return vim.fn.getqflist({id=0}).id~=prev end),cmd)
    local q=vim.fn.getqflist({context=1,items=1})
    assert(q.context.dev_code==0,vim.inspect(q.items))
  end
  edit(b..'/main.c'); vim.cmd.DevTrustProject()
  assert(not pcall(vim.cmd.DevCMakeConfigure),'se aceptó junction como salida CMake')
  edit(root..'/config no confiable/test_base.py'); vim.cmd.DevTrustProject()
  assert(not pcall(vim.cmd.TestProject),'se aceptó configuración hardlink')
  edit(root..'/conftest no confiable/test_base.py'); vim.cmd.DevTrustProject()
  vim.fn.setqflist({},' ',{title='Esperando conftest hardlink'})
  vim.cmd.TestProject()
  assert(vim.wait(10000,function()
    return vim.fn.getqflist({title=1}).title:find('Pytest · salida ',1,true)
  end))
  local q=vim.fn.getqflist({title=1,items=1})
  assert(q.title~='Pytest · salida 0')
  local lines={}
  for _,item in ipairs(q.items) do lines[#lines+1]=item.text end
  local output=table.concat(lines,'\n')
  assert(output:find('Conftest pytest no autorizado',1,true),output)
  assert(not output:find('conftest-hardlink fue ejecutado',1,true),output)
  print('R2WIN INTEGRACION OK: autorización, revocación, CMake/CTest, junction, Pytest hardlinks, SQL, PS1 y AHK')
end,debug.traceback)
if not ok then print(why); vim.cmd.cquit() end
