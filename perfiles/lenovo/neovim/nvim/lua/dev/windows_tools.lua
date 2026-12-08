-- No buscar ejecutables en el cwd ni ejecutar shims .cmd de npm.
local M={}
local p=require('dev.platform')
local root=assert(p.absolute(vim.fn.stdpath('data')))
local bin=root..'/tools/bin/'
local node_bins={
  ['typescript-language-server']='typescript-language-server/lib/cli.mjs',
  ['bash-language-server']='bash-language-server/out/cli.js',
  ['vscode-markdown-language-server']='vscode-langservers-extracted/bin/vscode-markdown-language-server',
  ['vscode-html-language-server']='vscode-langservers-extracted/bin/vscode-html-language-server',
  ['vscode-css-language-server']='vscode-langservers-extracted/bin/vscode-css-language-server',
  ['vscode-json-language-server']='vscode-langservers-extracted/bin/vscode-json-language-server',
  ['yaml-language-server']='yaml-language-server/bin/yaml-language-server',
  prettier='prettier/bin/prettier.cjs',
}
local function fixed(f)
  -- Dependencias pertenecientes al perfil (no al proyecto ni a PATH).
  local info=vim.uv.fs_stat(f)
  return info and info.type=='file' and p.real(f)==f and f or nil
end
function M.resolve(argv)
  local cmd=argv[1]
  if cmd=='ahk-lsp' then
    local node=fixed(bin..'node.exe')
    local script=fixed(root..'/tools/ahk-lsp/extension/server/dist/server.js')
    return node and script and {node,script,'--stdio'} or nil
  elseif cmd=='powershell-lsp' then
    local shell=fixed(root..'/tools/pwsh/pwsh.exe')
    local pack=root..'/tools/pses'
    local script=fixed(pack..'/PowerShellEditorServices/Start-EditorServices.ps1')
    return shell and script and {shell,'-NoLogo','-NoProfile','-NonInteractive','-File',script,
      '-BundledModulesPath',pack,'-HostName','Neovim','-HostProfileId','nvim','-HostVersion','1.0.0','-Stdio'} or nil
  end
  local other={
    clangd='clangd/bin/clangd.exe', ['lua-language-server']='luals/bin/lua-language-server.exe',
    cmake='cmake/bin/cmake.exe', ctest='cmake/bin/ctest.exe', clang='compiler/bin/clang.exe',
    ['clang++']='compiler/bin/clang++.exe',
  }
  if other[cmd] then
    local exe=fixed(root..'/tools/'..other[cmd])
    return exe and vim.list_extend({exe},vim.list_slice(argv,2)) or nil
  end
  local js=node_bins[cmd]
  local exe=js and fixed(bin..'node.exe') or fixed(bin..cmd..'.exe')
  local result
  if js then
    local entry=fixed(root..'/tools/npm/node_modules/'..js)
    if exe and entry then result={exe,entry} end
  elseif cmd:find('[/\\]') then
    local abs=p.absolute(cmd)
    if abs and vim.startswith(abs,root..'/tools/') then
      exe=fixed(abs)
      if exe and exe:lower():sub(-4)=='.exe' then result={exe} end
    end
  elseif exe then result={exe} end
  if result then return vim.list_extend(result,vim.list_slice(argv,2)) end
end
function M.for_lsp(argv)
  local cmd=M.resolve(argv)
  if not cmd then return end
  local original=argv[1]
  if original==M.python() then
    table.insert(cmd,2,'-I')
  elseif original=='lua-language-server' then
    local area=p.runtime()
    vim.list_extend(cmd,{'--logpath='..area..'/luals-log','--metapath='..area..'/luals-meta'})
  elseif original=='powershell-lsp' then
    vim.list_extend(cmd,{'-LogPath',p.runtime()..'/powershell-editor-services.log'})
  end
  return cmd
end
function M.python() return p.venv(root..'/tools/python') end
return M
