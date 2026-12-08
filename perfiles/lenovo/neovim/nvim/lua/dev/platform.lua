-- Plataforma de la configuración R2 común. No arranca procesos al cargar.
local M = { windows = vim.fn.has('win32') == 1 }
local uv = vim.uv
function M.is_absolute(p)
  return M.windows and type(p)=='string' and p:gsub('\\','/'):match('^[A-Za-z]:/') ~= nil
    or not M.windows and vim.startswith(p,'/')
end
function M.absolute(p, base)
  if type(p)~='string' or p=='' or p:find('\0',1,true) or p:find('://',1,true) then return end
  if not M.windows then
    if not M.is_absolute(p) then if not base then return end; p=base..'/'..p end
    for part in p:gmatch('[^/]+') do if part=='..' then return end end
    return vim.fs.normalize(p)
  end
  p=p:gsub('\\','/')
  if p:sub(1,1)=='/' or p:match('^[A-Za-z]:[^/]') then return end
  if not M.is_absolute(p) then if not base then return end; p=base..'/'..p end
  p=p:sub(1,1):upper()..p:sub(2)
  local rest=p:sub(4)
  if rest:find('//',1,true) then return end
  for component in rest:gmatch('[^/]+') do
    if component:find('[%c:*?"<>|]') or component:match('[%. ]$') then return end
    local stem=component:match('^[^.]+')
    stem=stem and stem:gsub(' +$',''):upper() or ''
    if stem=='CON' or stem=='PRN' or stem=='AUX' or stem=='NUL' or stem=='CONIN$' or stem=='CONOUT$'
      or stem:match('^COM[1-9]$') or stem:match('^LPT[1-9]$')
      or stem=='COM¹' or stem=='COM²' or stem=='COM³'
      or stem=='LPT¹' or stem=='LPT²' or stem=='LPT³' then return end
  end
  if #p>3 then p=p:gsub('/$','') end
  return p
end
function M.is_root(p) return p=='/' or M.windows and p:match('^[A-Z]:/$')~=nil end
function M.home() return M.real(M.absolute(vim.fn.expand('~'))) end
function M.real(p)
  if not M.windows then return uv.fs_realpath(p) end
  local ok, native = pcall(require, 'dev.windows_path')
  if ok then return native.real(p) end
end
function M.identity(p)
  if M.windows then local ok,native=pcall(require,'dev.windows_path'); if ok then return native.identity(p) end; return end
  local st=uv.fs_stat(p)
  if st and st.type=='directory' then return st.dev,st.ino end
end
function M.venv(root) return root .. (M.windows and '/Scripts/python.exe' or '/bin/python') end
function M.shell()
  if not M.windows then return vim.fn.exepath('zsh') end
  local root = M.absolute(vim.env.SystemRoot)
  if not root then return '' end
  local exe=root..'/System32/WindowsPowerShell/v1.0/powershell.exe'
  return vim.fn.executable(exe)==1 and exe or ''
end
return M
