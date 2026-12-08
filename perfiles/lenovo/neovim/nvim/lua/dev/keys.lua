local platform=require('dev.platform')
local function keys(mode, list)
  for lhs, rhs in pairs(list) do vim.keymap.set(mode, lhs, rhs[1], {desc=rhs[2]}) end
end
local function picker(method, opts)
  return function()
    vim.cmd('Lazy load telescope.nvim')
    require('telescope.builtin')[method](type(opts)=='function' and opts() or opts)
  end
end
local function root()
  local ctx=assert(require('dev.trust').context(0),'Abre un archivo de un proyecto antes de buscar')
  return {cwd=ctx.root}
end
local function search_options(files)
  return function()
    local trust=require('dev.trust')
    local ctx=assert(trust.context(0),'Abre un archivo de un proyecto antes de buscar')
    local globs={}
    for _,path in ipairs(trust.exclusions(ctx)) do
      local rel=path:sub(#ctx.root+2):gsub("([%[%]%*%?%{%}%!])", "\\%1")
      globs[#globs+1]='--glob=!/'..rel
      globs[#globs+1]='--glob=!/'..rel..'/**'
    end
    if files then
      local cmd={'rg','--files','--color','never','--no-config'}
      if platform.windows then cmd=assert(require('dev.tools').resolve(cmd),'Falta rg.exe del perfil') end
      vim.list_extend(cmd,globs)
      return {cwd=ctx.root,find_command=cmd}
    end
    local cmd={'rg','--color=never','--no-heading','--with-filename',
      '--line-number','--column','--smart-case','--no-config'}
    if platform.windows then cmd=assert(require('dev.tools').resolve(cmd),'Falta rg.exe del perfil') end
      vim.list_extend(cmd,globs)
    return {cwd=ctx.root,vimgrep_arguments=cmd}
  end
end
local function terminal()
  local root=require('dev.trust').require(0)
  vim.cmd('botright 12new')
  local shell=platform.windows and assert(platform.shell()~='' and platform.shell(),'Falta PowerShell del sistema') or vim.o.shell
  vim.fn.jobstart(platform.windows and {shell,'-NoLogo','-NoProfile'} or {shell},{term=true,cwd=root})
  vim.cmd.startinsert()
end
keys('n', {
  ['<leader>e']={ '<cmd>Explore<cr>', 'Explorar archivos' },
  ['<leader>ff']={picker('find_files',search_options(true)),'Archivos del proyecto'},
  ['<leader>fg']={picker('live_grep',search_options(false)),'Buscar texto en el proyecto'},
  ['<leader>fw']={picker('grep_string',search_options(false)),'Buscar palabra en el proyecto'},
  ['<leader>fb']={picker('buffers'),'Buscar buffers'},
  ['<leader>fr']={picker('oldfiles'),'Archivos recientes'},
  ['<leader>fm']={picker('marks'),'Marcadores'},
  ['<leader>fs']={picker('lsp_document_symbols'),'Símbolos del documento'},
  ['<leader>fS']={picker('lsp_dynamic_workspace_symbols',root),'Símbolos del proyecto'},
  ['<leader>fh']={picker('help_tags'),'Buscar ayuda'},
  ['<leader>fk']={picker('keymaps'),'Buscar atajos'},
  ['gr']={picker('lsp_references'),'Referencias LSP'},
  ['<leader>xx']={picker('diagnostics'),'Diagnósticos'},
  ['<leader>xd']={vim.diagnostic.open_float,'Diagnóstico bajo cursor'},
  [']d']={function() vim.diagnostic.jump({count=1,float=true}) end,'Siguiente diagnóstico'},
  ['[d']={function() vim.diagnostic.jump({count=-1,float=true}) end,'Anterior diagnóstico'},
  ['<leader>ps']={'<cmd>ProjectSave<cr>','Guardar sesión'},
  ['<leader>pl']={'<cmd>ProjectLoad<cr>','Recuperar sesión'},
  ['<leader>po']={':ProjectOpen ','Abrir otro proyecto'},
  ['<leader>gl']={function() require('dev.projects').git('log') end,'Historial Git'},
  ['<leader>gd']={function() require('dev.projects').git('diff') end,'Diferencias del archivo frente al índice'},
  ['<leader>gm']={':MergeOpen ','Comparar BASE, OURS y THEIRS de un conflicto'},
  ['<leader>tt']={terminal,platform.windows and 'Terminal PowerShell' or 'Terminal Zsh'},
  ['<leader>tm']={'<cmd>MakeProject<cr>','Compilar con make'},
  ['<leader>tu']={'<cmd>TestProject<cr>','Pruebas del proyecto (Python)'},
  ['<leader>cw']={'<cmd>TrimWhitespace<cr>','Quitar espacios finales'},
  ['<leader>cf']={'<cmd>FormatFile<cr>','Formatear el buffer'},
  ['<leader>cl']={'<cmd>LintFile<cr>','Analizar el archivo'},
  ['<leader>bd']={'<cmd>bdelete<cr>','Cerrar buffer'},
  ['<leader>bn']={'<cmd>bnext<cr>','Buffer siguiente'},
  ['<leader>bp']={'<cmd>bprevious<cr>','Buffer anterior'},
  ['<leader>tn']={'<cmd>tabnew<cr>','Nueva pestaña'},
  ['<leader>co']={'<cmd>copen<cr>','Abrir quickfix'},
  [']q']={'<cmd>cnext<cr>','Siguiente entrada de quickfix'},
  ['[q']={'<cmd>cprevious<cr>','Anterior entrada de quickfix'},
  ['<leader>sn']={function()
    local input=vim.fn.input('Fragmento LSP: ')
    if input~='' then vim.snippet.expand(input) end
  end,'Expandir fragmento LSP'}
})
keys('t', {['<Esc><Esc>']={'<C-\\><C-n>','Salir a modo normal'}})
keys('i', {
  ['<C-j>']={function() if vim.snippet.active({direction=1}) then vim.snippet.jump(1) end end,'Siguiente campo del fragmento'},
  ['<C-k>']={function() if vim.snippet.active({direction=-1}) then vim.snippet.jump(-1) end end,'Campo anterior del fragmento'},
})
