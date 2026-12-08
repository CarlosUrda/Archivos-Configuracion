local windows=require('dev.platform').windows
local root = vim.fn.stdpath('data') .. '/lazy'
if not vim.uv.fs_stat(root .. '/lazy.nvim/lua/lazy/init.lua') then
  vim.schedule(function() vim.notify('Plugins no instalados; consulta INSTALACION.md', vim.log.levels.WARN) end)
  return
end
vim.opt.rtp:prepend(root .. '/lazy.nvim')
local pins = vim.json.decode(table.concat(vim.fn.readfile(vim.fn.stdpath('config') .. '/lazy-lock.json'), '\n'))
local function spec(repo, opts)
  local name = repo:match('[^/]+$')
  return vim.tbl_extend('force', { repo, commit = pins[name].commit, pin = true }, opts or {})
end
require('dev.git').install_gitsigns_adapter()
require('lazy').setup({
  spec('folke/tokyonight.nvim', {lazy = false, priority = 1000, config = function()
    require('tokyonight').setup({ style = 'night', terminal_colors = true, cache = false })
    vim.cmd.colorscheme('tokyonight')
  end}),
  spec('lewis6991/gitsigns.nvim', {event = {'BufReadPost','BufNewFile'}, opts = {
    attach_to_untracked = false, auto_attach=false, _threaded_diff=false, diff_opts={internal=true}, watch_gitdir={ enable=false },
    on_attach = function(buf)
      if vim.b[buf].dev_large or not require('dev.trust').is_trusted(buf) then return false end
      local g = require('gitsigns')
      for lhs, rhs in pairs({
        [']h'] = {function() g.nav_hunk('next') end, 'Siguiente cambio Git'},
        ['[h'] = {function() g.nav_hunk('prev') end, 'Anterior cambio Git'},
        ['<leader>gp'] = {g.preview_hunk, 'Previsualizar cambio'},
        ['<leader>gb'] = {g.blame_line, 'Autoría de línea'},
      }) do vim.keymap.set('n', lhs, function()
        require('dev.trust').require(buf); rhs[1]()
      end, {buffer=buf,desc=rhs[2]}) end
    end,
  }, config=function(_,opts)
    local g=require('gitsigns')
    g.setup(opts)
    local function attach(buf)
      local trust=require('dev.trust')
      local ctx=trust.context(buf)
      if ctx and ctx.git and trust.is_trusted(buf) and not vim.b[buf].dev_large then
        trust.watch(); g.attach(buf)
      end
    end
    vim.api.nvim_create_autocmd({'BufReadPost','BufNewFile','BufEnter'},{
      group=vim.api.nvim_create_augroup('DevSafeGitsigns',{clear=true}),
      callback=function(a) attach(a.buf) end,
    })
    vim.schedule(function() attach(vim.api.nvim_get_current_buf()) end)
  end}),
  spec('nvim-lualine/lualine.nvim', {event = 'VeryLazy', dependencies = {spec('nvim-tree/nvim-web-devicons')},
    opts = { options = { theme='auto', icons_enabled=vim.env.NVIM_ICONS ~= '0' },
      sections = { lualine_c={{'filename',path=1}}, lualine_x={'diagnostics','encoding','fileformat','filetype'} } }}),
  spec('nvim-telescope/telescope.nvim', {cmd = 'Telescope', dependencies = {spec('nvim-lua/plenary.nvim')},
    opts = { defaults = { layout_strategy='horizontal', layout_config={ width=0.9 },
      file_ignore_patterns = { 'node_modules/', '%.venv/', '__pycache__/', '%.git/', '%.cache/', '%.tox/', '%.mypy_cache/' }}}}),
  spec('windwp/nvim-autopairs', {event='InsertEnter', opts = { check_ts=true,
    enabled=function(buf) return not vim.b[buf].dev_large and vim.bo[buf].buftype == '' end }}),
  spec('folke/which-key.nvim', {event='VeryLazy', opts={ preset='classic', icons={ mappings=false } }}),
  spec('mfussenegger/nvim-dap', { keys = require('dev.debug').keys, config = require('dev.debug').setup }),
}, {root=root, install={missing=false}, checker={enabled=false}, change_detection={enabled=false},
    rocks={enabled=false}, pkg={enabled=not windows},
    -- En Windows no se genera ni se carga Lua/bytecode ejecutable desde
    -- estado y cache, que deliberadamente no pertenecen al sello.
    performance={cache={enabled=not windows},rtp={disabled_plugins={'tohtml','tutor'}}} })
-- Las gramáticas se provisionan explícitamente con el instalador, no en cada arranque.
if vim.uv.fs_stat(root .. '/nvim-treesitter/queries') then
  require('dev.treesitter').prepend_queries(root .. '/nvim-treesitter')
end
