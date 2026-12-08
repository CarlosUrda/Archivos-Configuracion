local o = vim.opt
o.number = true
o.relativenumber = true
o.cursorline = true
o.termguicolors = true
o.background = 'dark'
o.signcolumn = 'yes'
o.wrap = false
o.scrolloff = 4
o.sidescrolloff = 8
o.tabstop = 4
o.shiftwidth = 4
o.softtabstop = -1
o.expandtab = true
o.ignorecase = true
o.smartcase = true
o.splitright = true
o.splitbelow = true
o.undofile = true
o.completeopt = { 'menuone', 'noselect', 'popup', 'fuzzy' }
o.timeoutlen = 450
o.updatetime = 300
o.listchars = { tab = '» ', trail = '·', nbsp = '␣' }
o.foldlevelstart = 99
o.foldmethod = 'manual'
o.sessionoptions = { 'buffers', 'curdir', 'folds', 'tabpages', 'winsize' }
o.exrc = false
local platform = require('dev.platform')
local shell=platform.shell()
-- La terminal abre un argv explícito, sin perfiles. No sobreescribir shellcmdflag global.
if not platform.windows and shell~='' then o.shell=shell end
if platform.windows then
  vim.filetype.add({extension={ahk='autohotkey',ps1='ps1',psm1='ps1',psd1='ps1'}})
  local base=platform.absolute(vim.v.progpath)
  local yank=base and vim.fs.dirname(base)..'/win32yank.exe'
  if yank and platform.real(yank)==yank then
    local copy={yank,'-i','--crlf'}
    local paste={yank,'-o','--lf'}
    vim.g.clipboard={name='win32yank (perfil)',copy={['+']=copy,['*']=copy},paste={['+']=paste,['*']=paste},cache_enabled=0}
  end
end
o.fileencodings = { 'ucs-bom', 'utf-8', 'latin1' }
-- Sin acceso implícito al portapapeles: "+y / "+p siguen disponibles.
vim.cmd.colorscheme('habamax')
-- Sin proveedores externos de plugins remotos: no se usan en esta configuración.
vim.g.loaded_node_provider = 0
vim.g.loaded_perl_provider = 0
vim.g.loaded_python3_provider = 0
vim.g.loaded_ruby_provider = 0
