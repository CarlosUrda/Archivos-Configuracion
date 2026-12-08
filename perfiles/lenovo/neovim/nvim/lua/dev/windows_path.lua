-- Solo discos fijos NTFS, nombre final por handle y FileId sin convertir a double.
-- Los enlaces, montajes, directorios con case-sensitive lookup y alias 8.3
-- no son compatibles; se deniega si no hay una respuesta nativa verificada.
local ffi = require('ffi')
local bit = require('bit')
ffi.cdef[[
  typedef struct {
    uint32_t attrs, creation_lo, creation_hi, access_lo, access_hi, write_lo, write_hi;
    uint32_t volume, size_hi, size_lo, links, index_hi, index_lo;
  } DevR2FileInformation;
  typedef struct { uint64_t volume; uint8_t bytes[16]; } DevR2FileId;
  int MultiByteToWideChar(unsigned int, unsigned long, const char*, int, uint16_t*, int);
  int WideCharToMultiByte(unsigned int, unsigned long, const uint16_t*, int, char*, int, const char*, int*);
  void* CreateFileW(const uint16_t*, uint32_t, uint32_t, void*, uint32_t, uint32_t, void*);
  int CloseHandle(void*);
  int GetFileInformationByHandle(void*, DevR2FileInformation*);
  int GetFileInformationByHandleEx(void*, int, void*, uint32_t);
  uint32_t GetFinalPathNameByHandleW(void*, uint16_t*, uint32_t, uint32_t);
  uint32_t GetDriveTypeW(const uint16_t*);
  int GetVolumeInformationW(const uint16_t*, uint16_t*, uint32_t, uint32_t*, uint32_t*, uint32_t*, uint16_t*, uint32_t);
  uint32_t GetLastError(void);
]]
local k=ffi.load('kernel32')
local M={}
local function wide(s)
  local n=k.MultiByteToWideChar(65001,8,s,#s,nil,0)
  if n<1 or n>32000 then return end
  local out=ffi.new('uint16_t[?]',n+1)
  if k.MultiByteToWideChar(65001,8,s,#s,out,n)==n then return out end
end
local function utf16(p, n)
  local m=k.WideCharToMultiByte(65001,128,p,n,nil,0,nil,nil)
  if m<1 then return end
  local out=ffi.new('char[?]',m)
  if k.WideCharToMultiByte(65001,128,p,n,out,m,nil,nil)==m then return ffi.string(out,m) end
end
local function native(p)
  local w=wide(p:gsub('/','\\'))
  if not w then return end
  -- Requests metadata only and opens the reparse object itself, if present.
  local h=k.CreateFileW(w,0x80,7,nil,3,0x02200000,nil)
  if h==ffi.cast('void*',-1) then return nil,tonumber(k.GetLastError()) end
  local function inspect()
    local i=ffi.new('DevR2FileInformation[1]')
    if k.GetFileInformationByHandle(h,i)==0 or bit.band(i[0].attrs,0x400)~=0 then return end
    local is_dir=bit.band(i[0].attrs,0x10)~=0
    if is_dir then
      local flags=ffi.new('uint32_t[1]')
      if k.GetFileInformationByHandleEx(h,23,flags,4)==0 or flags[0]~=0 then return end
    elseif i[0].links~=1 then return end
    local buf=ffi.new('uint16_t[?]',32768)
    local n=k.GetFinalPathNameByHandleW(h,buf,32768,0)
    if n==0 or n>=32768 then return end
    local s=utf16(buf,n)
    if not s or s:sub(1,4)~='\\\\?\\' then return end
    s=s:sub(5):gsub('\\','/')
    if s~=p then return end
    local id=ffi.new('DevR2FileId[1]')
    if k.GetFileInformationByHandleEx(h,18,id,ffi.sizeof(id[0]))==0 then return end
    local b=ffi.string(ffi.cast('const char*',id),24)
    if b:sub(9)==string.rep('\0',16) then return end
    local hex=(b:gsub('.',function(x) return string.format('%02x',x:byte()) end))
    return {path=s,dir=is_dir,dev=hex:sub(1,16),ino=hex:sub(17)}
  end
  local ok,info=pcall(inspect); k.CloseHandle(h)
  if ok then return info end
end
local function check(p, absent)
  if not p or not p:match('^[A-Z]:/') then return end
  local root=p:sub(1,3)
  local w=wide(root:gsub('/','\\')); if not w or k.GetDriveTypeW(w)~=3 then return end
  local v=ffi.new('uint16_t[32]')
  if k.GetVolumeInformationW(w,nil,0,nil,nil,nil,v,32)==0 or v[0]~=78 or v[1]~=84
    or v[2]~=70 or v[3]~=83 or v[4]~=0 then return end
  if root==p then return native(root) end
  local prefix=root
  for part in p:sub(4):gmatch('[^/]+') do
    prefix=prefix..part
    local i,e=native(prefix)
    if prefix==p then
      if absent and not i and e==2 then return {path=p,absent=true} end
      return i
    end
    if not i or not i.dir then return end
    prefix=prefix..'/'
  end
end
function M.real(p) local info=check(p); return info and info.path end
function M.leaf(p) local info=check(p,true); return info and info.path end
function M.identity(p)
  local info=check(p)
  if info and info.dir then return info.dev,info.ino end
end
return M
