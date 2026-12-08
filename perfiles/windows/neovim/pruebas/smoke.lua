-- Ejecutar solo en perfil de prueba. assert no se pierde dentro de :lua.
local ok,why=xpcall(function()
  local p=require('dev.platform')
  assert(p.windows and vim.version().major==0 and vim.version().minor==12 and vim.version().patch==7)
  assert(vim.g.colors_name=='tokyonight-night')
  assert(vim.o.exrc==false)
  local cfg=require('lazy.core.config').options
  assert(cfg.performance.cache.enabled==false and cfg.pkg.enabled==false)
  assert(cfg.install.missing==false and cfg.checker.enabled==false)
  for _,cmd in ipairs({'DevTrustProject','DevUntrustProject','TestProject','DevAhkValidate','DevPsParse','DevCMakeConfigure'}) do
    assert(vim.fn.exists(':'..cmd)==2,cmd)
  end
  assert(p.absolute('c:\\Ejemplo\\texto ahk.ahk')=='C:/Ejemplo/texto ahk.ahk')
  for _,d in ipairs({'C:relativo','C:','/raiz','//server/datos','\\\\?\\C:\\cosas','C:/x/../y',
      'C:/x/flujo:ads','C:/x/CON.txt','C:/x/LPT²','C:/x/alias.','C:/x/alias ','C:/x//y'}) do
    assert(not p.absolute(d),d)
    assert(not require('dev.trust').path(d),d)
  end
  local t=require('dev.tools')
  assert(not t.resolve({'C:/Windows/System32/cmd.exe'}),'ejecutable fuera del perfil')
  local names={'bash','c','cmake','cpp','css','dockerfile','html','javascript','json','jsonc','lua','make',
    'markdown','markdown_inline','python','query','sql','toml','tsx','typescript','vim','vimdoc','yaml'}
  local parsers=p.absolute(vim.fn.stdpath('data'))..'/lazy/nvim-treesitter/parser/'
  for _,name in ipairs(names) do
    assert(vim.treesitter.language.add(name,{path=parsers..name..'.dll'}),name)
    local parser=vim.treesitter.get_string_parser('',name)
    assert(parser:parse()[1], name)
  end
  print('R2WIN SMOKE OK: 23 gramáticas x64; comandos, tema, sin exrc, rutas negativas')
end,debug.traceback)
if not ok then print(why); vim.cmd.cquit() end
