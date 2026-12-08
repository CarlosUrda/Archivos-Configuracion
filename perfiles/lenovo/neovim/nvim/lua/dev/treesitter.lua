local M = {}

function M.prepend_queries(path)
  local query = vim.treesitter.query
  local adapter = setmetatable({}, { __index = query })
  -- El proveedor fijado registra callbacks antiguos con all=false (un nodo
  -- por captura). Neovim actual siempre entrega listas; no cambies su API
  -- global ni sustituyas la semántica de los handlers del proveedor.
  for _, name in ipairs({ 'add_directive', 'add_predicate' }) do
    adapter[name] = function(handler_name, callback, opts)
      if type(opts) == 'table' and opts.all == false then
        local legacy = callback
        callback = function(match, ...)
          local single = {}
          for id, captured in pairs(match) do
            if type(id) == 'number' then single[id] = captured[#captured] end
          end
          return legacy(single, ...)
        end
        opts = vim.tbl_extend('force', opts, { all = true })
      end
      return query[name](handler_name, callback, opts)
    end
  end
  local register = assert(loadfile(path .. '/lua/nvim-treesitter/query_predicates.lua'))
  setfenv(register, setmetatable({
    require = function(name)
      if name == 'vim.treesitter.query' then return adapter end
      return require(name)
    end,
  }, { __index = _G }))
  register()
  -- Impide que una carga posterior del plugin sobrescriba los adaptadores.
  package.loaded['nvim-treesitter.query_predicates'] = true
  vim.opt.rtp:prepend(path)
end

return M
