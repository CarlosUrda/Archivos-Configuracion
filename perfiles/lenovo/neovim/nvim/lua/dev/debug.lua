local M = {}
local trust=require('dev.trust')
local platform=require('dev.platform')
M.keys = {}
for _, k in ipairs({
  {'<F5>','continue','Continuar / iniciar depuración'},
  {'<F10>','step_over','Pasar sobre la línea'},
  {'<F11>','step_into','Entrar en función'},
  {'<F12>','step_out','Salir de función'},
  {'<leader>db','toggle_breakpoint','Cambiar punto de ruptura'},
  {'<leader>dx','terminate','Detener depuración'},
  {'<leader>dr','repl.open','Consola DAP'},
  {'<leader>dh','ui.widgets.hover','Inspeccionar variable'},
  {'<leader>ds','frames','Pila de llamadas'},
  {'<leader>dv','scopes','Variables y ámbitos'},
}) do
  local lhs, name, desc = unpack(k)
  table.insert(M.keys,{lhs,function()
    local dap = require('dap')
    if name~='terminate' and name~='toggle_breakpoint' then
      local root=trust.require(0)
      local session=dap.session()
      if session and not trust.check_path(root,session.config.cwd) then
        error('La sesión de depuración activa pertenece a otro proyecto')
      end
    end
    if name == 'repl.open' then dap.repl.open()
    elseif name == 'ui.widgets.hover' then require('dap.ui.widgets').hover()
    elseif name == 'frames' or name == 'scopes' then
      local w = require('dap.ui.widgets'); w.centered_float(w[name])
    else dap[name]() end
  end,desc=desc})
end
function M.setup()
  local dap = require('dap')
  local py = require('dev.tools').python()
  if require('dev.tools').resolve({py}) then
    dap.adapters.python = { type='executable',command=py,args={'-B','-m','debugpy.adapter'},options={initialize_timeout_sec=12} }
    if platform.windows then
      local env={}
      for k,v in pairs(platform.runtime_env()) do env[#env+1]=k..'='..v end
      dap.adapters.python.args={'-I','-B','-m','debugpy.adapter'}
      -- nvim-dap pasa este array directamente a uv.spawn; el launcher
      -- debugpy lo hereda, incluso cuando él no invoca Python con -B.
      dap.adapters.python.options.env=env
    end
    dap.configurations.python = {{type='python',request='launch',name='Python: archivo actual',
      program='${file}', cwd='${workspaceFolder}', pythonPath=function()
        if platform.windows then return py end
        local project=trust.require(0)
        local env=project..'/.venv'
        local exe=env..'/bin/python'
        local actual=vim.uv.fs_realpath(exe)
        if vim.fn.executable(exe)==1 and trust.is_trusted(0,env)
           and (actual==vim.uv.fs_realpath('/usr/bin/python3') or trust.is_trusted(0,exe)) then
          return exe
        end
        return '/usr/bin/python3'
      end}}
  end
  if not platform.windows and vim.fn.executable('gdb') == 1 then
    local v = vim.system({'gdb','--version'},{text=true}):wait(1000)
    local major = tonumber((v.stdout or ''):match('(%d+)%.%d+'))
    if major and major >= 14 then
      dap.adapters.gdb = { type='executable',command='gdb',args={'-q','-nx','-iex','set debuginfod enabled off','--interpreter=dap'} }
      dap.configurations.c = {{type='gdb',request='launch',name='GDB: binario local con símbolos',stopAtBeginningOfMainSubprogram=true,
        cwd='${workspaceFolder}',program=function()
          return vim.fn.input('Binario: ',trust.require(0)..'/', 'file')
        end}}
      dap.configurations.cpp=dap.configurations.c
    end
  end
  M.install_guard(dap)
end

function M.install_guard(dap)
  -- No interpretar launch.json del cwd global ni preLaunchTask del proyecto.
  if dap.providers and dap.providers.configs then dap.providers.configs['dap.launch.json']=nil end
  local raw_run=dap.run
  local raw_restart=dap.restart
  local function gate(config,ctx)
    local targets={config.cwd}
    if type(config.program)~='string' or config.program=='' then error('Selecciona el programa local a depurar') end
    targets[#targets+1]=config.program
    if type(config.pythonPath)=='string' and config.pythonPath~='/usr/bin/python3' then
      local real=vim.uv.fs_realpath(config.pythonPath)
      local fixed=require('dev.tools').python()
      if not (platform.windows and config.pythonPath==fixed and require('dev.tools').available({fixed}))
        and (platform.windows or real~=vim.uv.fs_realpath('/usr/bin/python3')) then targets[#targets+1]=config.pythonPath end
    end
    if type(config.runtimeExecutable)=='string' then
      -- Los perfiles de adaptadores locales pueden fijar un ejecutable del sistema
      -- conocido. Un ejecutable aportado por el proyecto debe estar en su raíz.
      local exe=config.runtimeExecutable
      local resolved=vim.fn.exepath('node')
      if exe~='node' and exe~=resolved then targets[#targets+1]=exe end
    end
    local started=trust.assert_path(ctx.lexical,targets)
    assert(started.root==ctx.root and started.ino==ctx.ino and started.dev==ctx.dev,'Raíz DAP sustituida')
    return started
  end
  local function normalize(config)
    local root,ctx=trust.require(0)
    local c=vim.deepcopy(config)
    if c.request~='launch' then error('Solo se admite depuración local iniciada explícitamente') end
    for _,k in ipairs({'cwd','program','pythonPath'}) do
      if type(c[k])=='function' then c[k]=c[k]() end
      if type(c[k])=='string' then
        local v=c[k]:gsub('${workspaceFolder}',function() return root end)
        c[k]=v:gsub('${file}',function() return ctx.file end)
      end
    end
    c.cwd=c.cwd or root
    if not platform.is_absolute(c.cwd) then c.cwd=root..'/'..c.cwd end
    if type(c.program)=='string' and not platform.is_absolute(c.program) then c.program=root..'/'..c.program end
    gate(c,ctx)
    local cwd=assert(platform.real(platform.absolute(c.cwd)),'Directorio DAP inexistente')
    local file=assert(platform.real(platform.absolute(c.program)),'Programa DAP inexistente')
    if c.type=='gdb' and (not cwd:match('^[%w%._/+-]+$') or not file:match('^[%w%._/+-]+$')) then
      error('GDB 15 DAP requiere rutas sin espacios ni caracteres especiales')
    end
    c.cwd,c.program=cwd,file
    if platform.windows and c.type=='python' then
      -- Reducir la superficie del adapter: solo el intérprete del perfil
      -- para depurado y launcher, sin alternativas desde el proyecto.
      local fixed=require('dev.tools').python()
      c.python=nil
      c.pythonPath=fixed
      c.debugLauncherPython=fixed
      c.pythonArgs={'-B'}
      c.env=platform.runtime_overrides()
    end
    c._dev_origin=ctx.lexical
    c._dev_root=root
    c._dev_ino=ctx.ino
    c._dev_dev=ctx.dev
    return c
  end
  dap.run=function(config,opts)
    local c=normalize(config)
    if config._dev_root and config._dev_root~=c._dev_root then error('No se puede relanzar la configuración desde otro proyecto') end
    local current=dap.session()
    if current and current.config.cwd and not trust.check_path(c.cwd,current.config.cwd) then
      error('La sesión activa pertenece a otro proyecto; termínala antes de iniciar otra')
    end
    local a=dap.adapters[c.type]
    if type(a)~='table' or a.type~='executable' then error('Adaptador DAP no acreditado para inicio local') end
    if not a._dev_wrapped then
      local enrich=a.enrich_config
      a.enrich_config=function(cfg, cb)
        local function start(value)
          local origin=trust.assert_path(cfg._dev_origin)
          assert(origin.root==cfg._dev_root and origin.ino==cfg._dev_ino and origin.dev==cfg._dev_dev,
            'Raíz DAP cambiada antes de iniciar')
          gate(value,origin);trust.watch()
          cb(value)
        end
        if enrich then enrich(cfg,start) else start(cfg) end
      end
      a._dev_wrapped=true
    end
    return raw_run(c,vim.tbl_extend('force',opts or {},{new=true}))
  end
  dap.restart=function(config,opts)
    local current=dap.session()
    local c=config or (current and current.config)
    if not c then return end
    local guarded=normalize(c)
    if c._dev_root and c._dev_root~=guarded._dev_root then error('No se puede reiniciar desde otro proyecto') end
    return raw_restart(guarded,opts)
  end
end
return M
