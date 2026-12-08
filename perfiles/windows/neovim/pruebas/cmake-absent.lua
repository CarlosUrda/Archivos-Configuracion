-- Control modelado para Linux: ejecuta el adaptador CMake de Windows,
-- simula la función de la herramienta y la admisión de una hoja de NTFS.
-- La prueba nativa que sí invoca las tres herramientas es Integracion.ps1.
local ok,why=xpcall(function()
  vim.o.lines=40
  local base=assert(vim.env.NEOVIM_R2_CMAKE_MODEL)
  local r=base..'/limpia'
  local out=r..'/.nvim-build'
  local cache=out..'/CMakeCache.txt'
  local sibling=base..'/ajena'
  vim.fn.mkdir(r,'p'); vim.fn.mkdir(sibling,'p')
  vim.fn.writefile({'# fixture'},r..'/CMakeLists.txt')
  local ninja=base..'/ninja.exe'
  for _,cmd in ipairs({'ninja','cmake','ctest','clang','clang++'}) do
    local f=base..'/'..cmd..'.exe'
    vim.fn.writefile({'sintetico'},f); assert(vim.uv.fs_chmod(f,448))
  end
  local real=vim.uv.fs_realpath
  package.loaded['dev.platform']={ windows=true,
    absolute=function(p) return (p:gsub('\\','/')) end,
    real=real,
  }
  local trust=require('dev.trust')
  trust.require=function(_, targets)
    for _,p in ipairs(targets or {}) do
      if p==cache then assert(vim.uv.fs_lstat(out),'parent-not-found') end
    end
    return r
  end
  require('dev.tools').resolve=function(argv) return { argv[1]=='ninja' and ninja or base..'/'..argv[1]..'.exe' } end
  local called=0
  vim.system=function(argv,opts,reply)
    assert(opts.cwd==r)
    called=called+1
    if called==1 then
      assert(vim.tbl_contains(argv,out) and not vim.uv.fs_lstat(out))
      assert(vim.uv.fs_mkdir(out,448))
      vim.fn.writefile({
        'CMAKE_HOME_DIRECTORY:INTERNAL='..r:gsub('/','\\'),
        'CMAKE_CACHEFILE_DIR:INTERNAL='..out:gsub('/','\\'),
        'CMAKE_GENERATOR:INTERNAL=Ninja','CMAKE_MAKE_PROGRAM:FILEPATH='..ninja:gsub('/','\\'),
      },cache)
    end
    reply({code=0,stdout='OK ' .. called,stderr=''})
    return {}
  end
  for _,cmd in ipairs({'DevCMakeConfigure','DevCMakeBuild','DevCTest'}) do
    local prev=vim.fn.getqflist({id=0}).id
    vim.cmd(cmd)
    assert(vim.wait(1000,function() return vim.fn.getqflist({id=0}).id~=prev end),cmd)
    local q=vim.fn.getqflist({context=1,items=1}); assert(q.context.dev_code==0,vim.inspect(q.items))
  end
  assert(vim.uv.fs_rename(out,out..'.original'))
  assert(vim.uv.fs_symlink(sibling,out))
  assert(not pcall(vim.cmd.DevCMakeConfigure),'se aceptó una salida enlazada')
  assert(called==3,'se invocó una herramienta para el enlace')
  print('PASS modo Windows modelado: raíz ancestro ausente, cache canónica, build/CTest y enlace denegado')
end,debug.traceback)
if not ok then print(why); vim.cmd.cquit() end
