-- Opt-in project commands and editor-only navigation; no autostart processes.
local M = {}
local busy = {}

local function trusted(buf, targets)
  return require('dev.trust').require(buf, targets)
end

local function tool(name)
  local t=require('dev.tools')
  local exe=require('dev.platform').windows and assert(t.resolve({name}),'No instalada: '..name)[1]
    or t.dir .. '/bin/' .. name
  if vim.fn.executable(exe) ~= 1 then error('No está disponible la herramienta fijada: ' .. name) end
  return exe
end

local function project_file(buf)
  if vim.bo[buf].buftype ~= '' or vim.b[buf].dev_large then error('Buffer no apto') end
  local root, ctx = trusted(buf)
  if not ctx.file or ctx.file == root then error('Abre un archivo del proyecto') end
  return root, ctx.file
end

local function report(root, name, result)
  local text = table.concat({ result.stdout or '', result.stderr or '' }, '\n')
  local lines = vim.split(text, '\n', { plain = true, trimempty = true })
  vim.fn.setqflist({}, ' ', {
    title = ('%s · %s · salida %d'):format(name, root, result.code),
    items = vim.tbl_map(function(line) return { text = line, valid = 0 } end, lines),
    context = { dev_root = root, dev_code = result.code },
  })
end

local function cmake_path(path)
  local platform=require('dev.platform')
  if platform.windows then return platform.real(platform.absolute(path)) end
  return vim.uv.fs_realpath(path)
end

local function cmake_context(buf, configure)
  local root = trusted(buf)
  local source, build = root .. '/CMakeLists.txt', root .. '/.nvim-build'
  local cache = build .. '/CMakeCache.txt'
  local platform=require('dev.platform')
  local build_state, build_error, build_code = vim.uv.fs_lstat(build)
  local targets = { source, build, cache }
  -- Windows solo admite una hoja ausente verificada por su padre. Para una
  -- configuración nueva, autoriza el hijo directo de la raíz, no una cadena
  -- de directorios ausentes. CMake creará el hijo; se verificará al volver.
  if platform.windows and configure and not build_state then
    if build_code ~= 'ENOENT' then error('No se pudo verificar el directorio de compilación: '..tostring(build_error)) end
    targets={source, build}
  end
  trusted(buf, targets)
  local st = vim.uv.fs_stat(source)
  if not st or st.type ~= 'file' then error('No hay CMakeLists.txt en la raíz autorizada') end
  if build_state and (build_state.type ~= 'directory' or cmake_path(build) ~= build) then
    error('El directorio de compilación no es el directorio real esperado')
  end
  if vim.uv.fs_lstat(cache) and cmake_path(cache) ~= cache then
    error('La caché de CMake no es el archivo real esperado')
  end
  local installed_cache = vim.uv.fs_stat(cache)
  if installed_cache then
    if installed_cache.type ~= 'file' or installed_cache.size > 2 * 1024 * 1024 then error('Caché de CMake no apta') end
    local actual_source, actual_build, generator, toolchain
    for _, line in ipairs(vim.fn.readfile(cache, '', 20000)) do
      actual_source = line:match('^CMAKE_HOME_DIRECTORY:INTERNAL=(.*)$') or actual_source
      actual_build = line:match('^CMAKE_CACHEFILE_DIR:INTERNAL=(.*)$') or actual_build
      generator = line:match('^CMAKE_GENERATOR:INTERNAL=(.*)$') or generator
      toolchain = line:match('^CMAKE_MAKE_PROGRAM:FILEPATH=(.*)$') or line:match('^CMAKE_MAKE_PROGRAM:UNINITIALIZED=(.*)$') or toolchain
    end
    if platform.windows then
      actual_source=actual_source and cmake_path(actual_source)
      actual_build=actual_build and cmake_path(actual_build)
      toolchain=toolchain and cmake_path(toolchain)
    end
    if actual_source ~= root or actual_build ~= build or generator ~= 'Ninja' or toolchain ~= tool('ninja') then
      error('La caché de CMake no pertenece a esta raíz y a este directorio de compilación')
    end
  elseif not configure then
    error('Configura primero con :DevCMakeConfigure')
  elseif vim.uv.fs_lstat(build) then
    local scan = assert(vim.uv.fs_scandir(build))
    if vim.uv.fs_scandir_next(scan) then error('El directorio de compilación no está vacío ni tiene caché validada') end
  end
  return root, source, build, cache, targets
end

local function launch_cmake(action)
  local buf = vim.api.nvim_get_current_buf()
  local root, source, build, cache, targets = cmake_context(buf, action == 'configure')
  if busy[root] then error('Hay una operación CMake/CTest pendiente en esta raíz') end
  local commands = {
    configure = function() return { tool('cmake'), '-S', root, '-B', build, '-G', 'Ninja', '-DCMAKE_BUILD_TYPE=Debug', '-DCMAKE_MAKE_PROGRAM:FILEPATH=' .. tool('ninja') } end,
    build = function() return { tool('cmake'), '--build', build, '--parallel', '1' } end,
    test = function() return { tool('ctest'), '--test-dir', build, '--output-on-failure', '--parallel', '1', '--no-tests=error' } end,
  }
  local argv = commands[action]()
  if action=='configure' and require('dev.platform').windows then
    argv[#argv+1]='-DCMAKE_C_COMPILER:FILEPATH='..tool('clang')
    argv[#argv+1]='-DCMAKE_CXX_COMPILER:FILEPATH='..tool('clang++')
  end
  local current, _, _, _, last_targets = cmake_context(buf, action == 'configure')
  if current ~= root or #targets ~= #last_targets then error('Cambió la raíz o el destino antes del inicio') end
  busy[root] = true
  local ok, why = pcall(vim.system, argv, { cwd = root, text = true }, function(result)
    vim.schedule(function()
      busy[root] = nil
      if action=='configure' and result.code==0 and require('dev.platform').windows then
        local valid, verified = pcall(cmake_context, buf, false)
        if not valid or verified ~= root then
          result.stderr=(result.stderr or '')..'\nConfiguración devuelta por CMake fuera de contrato: '..tostring(verified)
          result.code=1
        end
      end
      report(root, 'CMake/CTest ' .. action, result)
      vim.notify(('CMake/CTest %s · %s · salida %d · :copen'):format(action, root, result.code),
        result.code == 0 and vim.log.levels.INFO or vim.log.levels.ERROR)
    end)
  end)
  if not ok then
    busy[root] = nil
    error(why)
  end
end

local function sql_format()
  local buf = vim.api.nvim_get_current_buf()
  if vim.bo[buf].filetype ~= 'sql' then error('Este comando formatea solo buffers SQL') end
  local root, file = project_file(buf)
  local py = require('dev.tools').python()
  if not require('dev.tools').available({py}) then error('No está disponible el Python fijado') end
  local input = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), '\n') .. '\n'
  if input:match('^%s*$') then return end
  local script = 'import sys,sqlparse; sys.stdout.write(sqlparse.format(sys.stdin.read(),reindent=True,keyword_case="upper"))'
  if trusted(buf, file) ~= root then error('Cambió la raíz antes del inicio') end
  local result = vim.system({ py, '-I', '-B', '-c', script }, { cwd = root, stdin = input, text = true }):wait(5000)
  if result.code ~= 0 or result.stdout == '' then error(('Formateo SQL fallido: %s'):format((result.stderr or ''):sub(1, 1500))) end
  local view = vim.fn.winsaveview()
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(result.stdout:gsub('\n$', ''), '\n', { plain = true }))
  vim.fn.winrestview(view)
end

local function zsh_check()
  local buf = vim.api.nvim_get_current_buf()
  local root, file = project_file(buf)
  if vim.bo[buf].filetype ~= 'zsh' and not file:match('%.zsh$') then error('No es un archivo Zsh') end
  if vim.bo[buf].modified then error('Guarda antes de comprobar la sintaxis') end
  local zsh = vim.fn.exepath('zsh')
  if zsh == '' then error('No se encuentra zsh') end
  if trusted(buf, file) ~= root then error('Cambió la raíz antes del inicio') end
  local result = vim.system({ zsh, '-f', '-n', '--', file }, { cwd = root, text = true }):wait(5000)
  report(root, 'Zsh sintaxis', result)
  if result.code ~= 0 then vim.notify('Zsh: error de sintaxis · :copen', vim.log.levels.ERROR)
  else vim.notify('Zsh: sintaxis correcta') end
end

local snippets = {
  sql = { select = 'SELECT ${1:columnas}\nFROM ${2:tabla}\nWHERE ${3:condición};$0' },
  c = { main = '#include <stdio.h>\n\nint main(void) {\n\t${1:/* código */}\n\treturn 0;\n}$0' },
  cpp = { main = '#include <iostream>\n\nint main() {\n\t${1:// código}\n\treturn 0;\n}$0' },
  lua = { modulo = 'local M = {}\n\nfunction M.${1:nombre}(${2})\n\t${3}\nend\n\nreturn M$0' },
  dockerfile = { etapa = 'FROM ${1:imagen:versión} AS ${2:etapa}\nWORKDIR ${3:/app}\nCOPY ${4:origen} ${5:destino}\n$0' },
}
local function snippet_catalog()
  local buf, ft = vim.api.nvim_get_current_buf(), vim.bo.filetype
  local items = snippets[ft] or {}
  local keys = vim.tbl_keys(items)
  table.sort(keys)
  if #keys == 0 then vim.notify('No hay fragmentos registrados para ' .. ft); return end
  vim.ui.select(keys, { prompt = 'Fragmento (' .. ft .. ')' }, function(choice)
    if not choice or vim.api.nvim_get_current_buf() ~= buf or vim.bo[buf].filetype ~= ft then return end
    vim.snippet.expand(items[choice])
  end)
end

local function structural(direction)
  if vim.b.dev_large or vim.bo.buftype ~= '' then return end
  local ok, node = pcall(vim.treesitter.get_node, { ignore_injections = true })
  if not ok or not node then vim.notify('Sin nodo de Tree-sitter'); return end
  if direction == 'path' then
    local nodes = {}
    while node do table.insert(nodes, 1, node:type()); node = node:parent() end
    vim.notify(table.concat(nodes, ' › ')); return
  end
  local f = direction == 'parent' and 'parent' or direction == 'next' and 'next_named_sibling' or 'prev_named_sibling'
  local here = vim.api.nvim_win_get_cursor(0)
  while node do
    node = node[f](node)
    if not node then return end
    local row, col = node:start()
    if row + 1 ~= here[1] or col ~= here[2] then vim.api.nvim_win_set_cursor(0, { row + 1, col }); return end
  end
end

local sql_words = vim.split([[
  ALTER AND AS ASC BEGIN BY CASE COMMIT CREATE CROSS DELETE DESC DISTINCT DROP ELSE
  END EXCEPT EXISTS FROM FULL GROUP HAVING IN INDEX INNER INSERT INTERSECT INTO IS
  JOIN LEFT LIKE LIMIT NOT NULL OFFSET ON OR ORDER OUTER OVER PRAGMA REFERENCES
  RETURNING RIGHT ROLLBACK SELECT SET TABLE THEN UNION UNIQUE UPDATE VALUES VIEW
  WHEN WHERE WINDOW WITH
]], '%s+', { trimempty = true })

function M.sql_complete(find_start, base)
  if find_start == 1 then
    local before = vim.api.nvim_get_current_line():sub(1, vim.api.nvim_win_get_cursor(0)[2])
    return #before - #(before:match('[%a_]*$') or '')
  end
  base = string.upper(base)
  return vim.tbl_filter(function(word) return vim.startswith(word, base) end, sql_words)
end

function M.setup()
  local cmd = vim.api.nvim_create_user_command
  cmd('DevCMakeConfigure', function() launch_cmake('configure') end, {})
  cmd('DevCMakeBuild', function() launch_cmake('build') end, {})
  cmd('DevCTest', function() launch_cmake('test') end, {})
  cmd('DevSqlFormat', sql_format, {})
  cmd('DevZshCheck', zsh_check, {})
  cmd('DevSnippets', snippet_catalog, {})
  cmd('DevSyntaxPath', function() structural('path') end, {})
  cmd('DevSyntaxParent', function() structural('parent') end, {})
  cmd('DevSyntaxNext', function() structural('next') end, {})
  cmd('DevSyntaxPrevious', function() structural('previous') end, {})
  vim.api.nvim_create_autocmd('FileType', {
    group = vim.api.nvim_create_augroup('DevNativeSqlCompletion', { clear = true }),
    pattern = 'sql',
    callback = function(a)
      if not vim.b[a.buf].dev_large then vim.bo[a.buf].omnifunc = "v:lua.require'dev.extra'.sql_complete" end
    end,
  })
end

return M
