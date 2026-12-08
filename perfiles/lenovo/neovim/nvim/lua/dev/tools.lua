local M = {}
M.dir = vim.fn.stdpath('data') .. '/tools'
local platform=require('dev.platform')
if platform.windows then
  local win=require('dev.windows_tools')
  M.python=win.python
  M.resolve=win.resolve
  function M.available(cmd) return M.resolve(cmd)~=nil end
  return M
end
local node =  vim.fn.exepath('node')
if node == '' then
  local candidates = vim.fn.glob(vim.fn.expand('~/.nvm/versions/node/*/bin/node'), false, true)
  table.sort(candidates)
  node = candidates[#candidates] or ''
end
local prefixes = { M.dir..'/bin', M.dir..'/npm/node_modules/.bin' }
if node ~= '' then prefixes[#prefixes+1] = vim.fs.dirname(node) end
vim.env.PATH = table.concat(prefixes, ':') .. ':' .. (vim.env.PATH or '')
function M.python() return M.dir .. '/python/bin/python' end
function M.available(cmd) return vim.fn.executable(cmd[1]) == 1 end
function M.resolve(cmd) return M.available(cmd) and cmd or nil end
return M
