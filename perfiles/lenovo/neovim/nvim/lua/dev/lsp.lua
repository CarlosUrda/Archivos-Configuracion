local t = require('dev.tools')
local map = vim.keymap.set
local platform = require('dev.platform')
local configs = {
  clangd = {{ 'clangd', '--background-index=false', '-j=1', '--pch-storage=memory' }, {'c','cpp'}, {'compile_commands.json','compile_flags.txt','.clangd','Makefile','.git'}},
  pylsp = {{t.python(), '-B', '-m', 'pylsp'}, {'python'}, {'pyproject.toml','setup.cfg','setup.py','.git'}},
  ts_ls = {{'typescript-language-server','--stdio'}, {'javascript','javascriptreact','typescript','typescriptreact'}, {'tsconfig.json','jsconfig.json','package.json','.git'}},
  ahk = {{'ahk-lsp'}, {'autohotkey'}, {'.git'}},
  powershell = {{'powershell-lsp'}, {'ps1'}, {'.git'}},
  bashls = {{'bash-language-server','start'}, {'sh'}, {'.git'}},
  lua_ls = {{'lua-language-server'}, {'lua'}, {'.luarc.json','.luarc.jsonc','.git'}},
  markdown = {{'vscode-markdown-language-server','--stdio'}, {'markdown'}, {'.git'}},
  html = {{'vscode-html-language-server','--stdio'}, {'html'}, {'.git'}},
  css = {{'vscode-css-language-server','--stdio'}, {'css','scss','less'}, {'.git'}},
  jsonls = {{'vscode-json-language-server','--stdio'}, {'json','jsonc'}, {'.git'}},
  yamlls = {{'yaml-language-server','--stdio'}, {'yaml'}, {'.git'}},
  taplo = {{'taplo','lsp','stdio'}, {'toml'}, {'taplo.toml','pyproject.toml','.git'}},
  cmake = {{t.python(),'-B','-c','from cmake_language_server.server import main; main()'}, {'cmake'}, {'CMakeLists.txt','.git'}},
}
local settings = {
  lua_ls = { Lua = { telemetry = { enable = false }, workspace = { checkThirdParty = false, maxPreload = 1000, preloadFileSize = 100 } } },
  pylsp = { pylsp = { plugins = { pycodestyle = { enabled = false }, pyflakes = { enabled = true },
    mccabe = { enabled = false }, rope_autoimport = { enabled = false } } } },
  css = { css = { validate = true, lint = {} }, scss = { validate = true, lint = {} }, less = { validate = true, lint = {} } },
  yamlls = { yaml = { schemaStore = { enable = false, url = '' }, telemetry = { enabled = false } } },
  ts_ls = { maxTsServerMemory = 384 },
}
local trust=require('dev.trust')
for name,cfg in pairs(configs) do
  local command=not platform.windows and name~='ahk' and name~='powershell' and t.resolve(cfg[1])
  if platform.windows or command then
    vim.lsp.config(name,{
      filetypes=cfg[2], settings=settings[name], single_file_support=false,
      _dev_authorized=true,
      cmd=function(dispatchers,config)
        local ctx=trust.assert_path(config.root_dir)
        assert(ctx.root==config.root_dir,'Raíz LSP cambió antes del arranque')
        local argv, env = command, nil
        if platform.windows then
          argv=assert(require('dev.windows_tools').for_lsp(cfg[1]),'Herramienta LSP no disponible')
          env=platform.runtime_overrides()
        end
        return vim.lsp.rpc.start(argv,dispatchers,{cwd=ctx.root,detached=false,env=env})
      end,
      init_options=name=='ts_ls' and {maxTsServerMemory=384,disableAutomaticTypingAcquisition=true,
        tsserver={path=t.dir..'/npm/node_modules/typescript/lib/tsserver.js'}} or nil,
      root_dir=function(buf,start)
        if vim.b[buf].dev_large or vim.bo[buf].buftype~='' then return end
        local ctx=trust.context(buf)
        if ctx and trust.is_trusted(buf) and not ctx.file:find('/node_modules/',1,true)
          and not ctx.file:find('/.venv/',1,true) then
          if platform.windows and not t.resolve(cfg[1]) then return end
          trust.watch()
          start(ctx.root)
        end
      end,
    })
    vim.lsp.enable(name)
  end
end
vim.diagnostic.config({ virtual_text = { spacing = 2, source = 'if_many' }, severity_sort = true,
  update_in_insert = false, float = { border = 'rounded', source = true } })
vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('DevLsp', { clear = true }),
  callback = function(a)
    local client = vim.lsp.get_client_by_id(a.data.client_id)
    if client and client:supports_method('textDocument/completion', a.buf) then
      vim.lsp.completion.enable(true, client.id, a.buf, { autotrigger = true })
    end
    local entries = {
      gd={vim.lsp.buf.definition,'Definición'}, gD={vim.lsp.buf.declaration,'Declaración'},
      gi={vim.lsp.buf.implementation,'Implementación'}, K={vim.lsp.buf.hover,'Documentación'},
      ['<leader>lt']={vim.lsp.buf.type_definition,'Definición de tipo'},
      ['<leader>lr']={vim.lsp.buf.rename,'Renombrar símbolo'},
      ['<leader>la']={vim.lsp.buf.code_action,'Acciones de código'},
      ['<leader>ls']={vim.lsp.buf.signature_help,'Firma'},
    }
    for lhs, rhs in pairs(entries) do map('n', lhs, rhs[1], { buffer = a.buf, desc = rhs[2] }) end
    map('i', '<C-Space>', vim.lsp.completion.get, { buffer = a.buf, desc = 'Completar con LSP' })
  end,
})
