-- El lanzador ya debe haber cargado el perfil R2 y su directorio data aislado.
local function verify()
  local query = vim.treesitter.query
  local lock = vim.json.decode(table.concat(vim.fn.readfile(assert(vim.env.NEOVIM_R2_TS_LOCK)), '\n'))
  local handlers = {}
  for _, name in ipairs(vim.list_extend(query.list_predicates(), query.list_directives())) do
    handlers[name] = true
  end
  assert(handlers['set-lang-from-info-string!'], 'No se registraron los handlers de las consultas fijadas')
  local kinds, grammars = {}, 0
  for lang in vim.spairs(lock) do
    assert(vim.treesitter.language.add(lang))
    grammars = grammars + 1
    for _, path in ipairs(vim.api.nvim_get_runtime_file('queries/' .. lang .. '/*.scm', true)) do
      kinds[lang .. '/' .. vim.fn.fnamemodify(path, ':t:r')] = true
    end
  end
  for full in vim.spairs(kinds) do
    local lang, kind = full:match('^(.-)/(.*)$')
    local compiled = assert(query.get(lang, kind), full)
    for _, pattern in pairs(compiled.info.patterns) do
      for _, part in ipairs(pattern) do
        assert(handlers[part[1]] or handlers[(part[1]:gsub('^not%-', ''))], full .. ': ' .. part[1])
      end
    end
  end

  -- Probar un buffer real de Markdown, no solo el registro de los handlers.
  local buf = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
    '# Título', '', '**énfasis**', '', '```PYTHON', 'print(12)', '```', '',
    '```ts', 'const uno = 1', '```', '',
    '```x-unknown', 'no interpretar', '```',
  })
  vim.bo[buf].filetype = 'markdown'
  assert(vim.treesitter.highlighter.active[buf], 'No hay resaltador Markdown activo')
  local parser = vim.treesitter.get_parser(buf, 'markdown')
  parser:parse(true)
  local children = parser:children()
  for _, lang in ipairs({ 'markdown_inline', 'python', 'typescript' }) do
    assert(children[lang] and #children[lang]:trees() > 0, 'No se inyectó ' .. lang)
  end
  assert(not children['x-unknown'], 'No debe cargarse un parser desconocido')
  local python = assert(query.get('python', 'highlights'))
  assert(python:iter_captures(children.python:trees()[1]:root(), buf)(), 'Sin resaltado del código Python')

  -- Comprueba que se conservan inyecciones anidadas fuera de Markdown.
  local html = vim.treesitter.get_string_parser(
    '<script type="module">console.log(1)</script><style>body{color:red}</style>', 'html')
  html:parse(true)
  assert(html:children().javascript and html:children().css, 'Sin inyecciones JavaScript/CSS en HTML')
  print(('Tree-sitter: %d gramáticas, %d consultas activas, Markdown e HTML OK')
    :format(grammars, vim.tbl_count(kinds)))
end

local ok, failure = xpcall(verify, debug.traceback)
if not ok then
  vim.api.nvim_err_writeln(failure)
  vim.cmd('cquit')
end
vim.cmd('qa!')
