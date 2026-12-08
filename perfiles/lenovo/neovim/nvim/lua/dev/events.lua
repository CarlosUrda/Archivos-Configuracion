local group = vim.api.nvim_create_augroup('DevBuffers', { clear = true })
vim.api.nvim_create_autocmd({ 'BufReadPre', 'FileReadPre' }, {
  group = group, callback = function(a)
    local stat = vim.uv.fs_stat(a.file)
    if stat and stat.size > 1024 * 1024 then
      vim.b[a.buf].dev_large = true
      vim.b[a.buf].editorconfig = false
    end
  end,
})
vim.api.nvim_create_autocmd('FileType', {
  group = group, callback = function(a)
    if vim.b[a.buf].dev_large then
      vim.bo[a.buf].syntax = ''
      if vim.treesitter.highlighter.active[a.buf] then vim.treesitter.stop(a.buf) end
      return
    end
    if vim.bo[a.buf].buftype ~= '' then return end
    local ok = pcall(vim.treesitter.start, a.buf)
    if ok then
      vim.wo.foldmethod = 'expr'
      vim.wo.foldexpr = 'v:lua.vim.treesitter.foldexpr()'
    end
  end,
})
vim.api.nvim_create_autocmd('TextYankPost', {
  group = group, callback = function() vim.hl.on_yank({ timeout = 120 }) end,
})
vim.api.nvim_create_autocmd('TermOpen', {
  group = group, callback = function()
    vim.wo.number = false
    vim.wo.relativenumber = false
    vim.wo.signcolumn = 'no'
  end,
})
