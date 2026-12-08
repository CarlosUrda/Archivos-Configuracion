#Requires -Version 5.1
[CmdletBinding()]
param(
 [Parameter(Mandatory)][ValidateSet('Diagnosticar','Instalar','Preparar','Verificar','Activar','Abrir','Revertir')][string]$Accion,
 [ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9_-]{0,40}$')][string]$Version = 'r2-win-001',
 [string]$Python, [uri]$Proxy, [switch]$ProxyCredencialesWindows,
 [Parameter(ValueFromRemainingArguments)][string[]]$ArgumentosEditor
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT' -or -not [Environment]::Is64BitProcess) { throw 'Usa PowerShell x64 en Windows.' }
$common = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\lenovo\neovim'))
$root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Neovim-R2'
$versions = Join-Path $root 'versiones'
$active = Join-Path $root 'activo.json'
$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User
$system = [Security.Principal.SecurityIdentifier]::new('S-1-5-18')
$admins = [Security.Principal.SecurityIdentifier]::new('S-1-5-32-544')
function Assert-Ruta([string]$Path) {
 $q=[IO.Path]::GetFullPath($Path)
 if ($q -notmatch '^[A-Za-z]:\\' -or $q.Substring(2).Contains(':')) { throw 'Ruta no local o ambigua.' }
 $drive=[IO.DriveInfo]::new($q.Substring(0,3))
 if ($drive.DriveType -ne 'Fixed' -or $drive.DriveFormat -ne 'NTFS') { throw 'Se requiere disco local fijo NTFS.' }
 while ($q -and (Test-Path -LiteralPath $q)) {
  if ((Get-Item -LiteralPath $q -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Punto de reanálisis: $q" }
  $q=Split-Path -Parent $q
 }
}
function Assert-Acl([string]$Path,[switch]$Privada) {
 Assert-Ruta $Path
 $acl=Get-Acl -LiteralPath $Path
 $allowed=@($sid.Value,$system.Value,$admins.Value)
 $owner=$acl.GetOwner([Security.Principal.SecurityIdentifier]).Value
 if ($owner -notin $allowed -or ($Privada -and $owner -ne $sid.Value)) { throw "Propietario no permitido: $Path" }
 if ($Privada -and -not $acl.AreAccessRulesProtected) { throw "ACL heredada en la raíz privada: $Path" }
 $rights=[Security.AccessControl.FileSystemRights]'CreateFiles,CreateDirectories,WriteExtendedAttributes,WriteAttributes,DeleteSubdirectoriesAndFiles,Delete,ChangePermissions,TakeOwnership'
 foreach ($r in $acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])) {
  if ($r.AccessControlType -eq 'Allow' -and ($r.FileSystemRights -band $rights) -ne 0 -and $r.IdentityReference.Value -notin $allowed) {
   throw "ACL con escritura de otro principal: $Path"
  }
 }
}
function Private-Root {
 Assert-Acl (Split-Path -Parent $root)
 if (-not (Test-Path -LiteralPath $root)) {
  $acl=[Security.AccessControl.DirectorySecurity]::new()
  $acl.SetOwner($sid); $acl.SetAccessRuleProtection($true,$false)
  foreach ($p in @($sid,$system)) {
   $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($p,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
  }
  $entry=[IO.DirectoryInfo]::new($root)
  if ($PSVersionTable.PSEdition -eq 'Core') {[IO.FileSystemAclExtensions]::Create($entry,$acl)} else {$entry.Create($acl)}
 }
 Assert-Acl $root -Privada
}
function Invoke-Tool([string]$Exe,[string[]]$Arguments) {
 & $Exe @Arguments
 if ($LASTEXITCODE -ne 0) { throw "Falló $([IO.Path]::GetFileName($Exe)): $LASTEXITCODE" }
}
function Set-Profile([string]$Folder) {
 $env:NVIM_APPNAME='nvim'
 foreach ($pair in @('CONFIG:config','DATA:data','STATE:state','CACHE:cache')) {
  $name,$sub=$pair.Split(':')
  $localDir=Join-Path $Folder $sub
  Assert-Acl $localDir
  [Environment]::SetEnvironmentVariable(('XDG_'+$name+'_HOME'),$localDir,'Process')
 }
 foreach ($name in @('VIM','VIMRUNTIME','VIMINIT','EXINIT','LUA_PATH','LUA_CPATH','NVIM')) {
  [Environment]::SetEnvironmentVariable($name,$null,'Process')
 }
 # Solo el proceso del perfil y sus hijos. No aceptar caches/configs
 # heredados que redirijan escrituras a data ni carguen código por entorno.
 Get-ChildItem Env: | Where-Object Name -Match '^(PYTHON|NODE_OPTIONS$|NODE_PATH$|NODE_COMPILE_CACHE$|DEBUGPY_LOG_DIR$)' |
  ForEach-Object { [Environment]::SetEnvironmentVariable($_.Name,$null,'Process') }
 $env:PYTHONDONTWRITEBYTECODE='1'
 $env:NODE_DISABLE_COMPILE_CACHE='1'
}
function Assert-Release([string]$Folder) {
 Assert-Acl $Folder
 if (-not (Test-Path -LiteralPath (Join-Path $Folder 'lista.ok') -PathType Leaf)) { throw "Versión incompleta: $Folder" }
}
function Write-Index($Record) {
 $tmp=Join-Path $root ([guid]::NewGuid().ToString() + '.tmp')
 $bytes=[Text.Encoding]::UTF8.GetBytes(($Record|ConvertTo-Json -Compress))
 $s=[IO.File]::Open($tmp,'CreateNew','Write','None')
 try { $s.Write($bytes,0,$bytes.Length); $s.Flush($true) } finally { $s.Dispose() }
 if ([IO.File]::Exists($active)) { [IO.File]::Replace($tmp,$active,$null) } else { [IO.File]::Move($tmp,$active) }
}
function Read-Index {
 if (-not (Test-Path -LiteralPath $active -PathType Leaf)) { return @{activo='';anterior=''} }
 Assert-Acl $active
 $p=Get-Content -LiteralPath $active -Raw | ConvertFrom-Json
 $re='^[a-zA-Z0-9][a-zA-Z0-9_-]{0,40}$'
 if (($p.activo -ne '' -and $p.activo -notmatch $re) -or ($p.anterior -ne '' -and $p.anterior -notmatch $re)) { throw 'Índice de activación inválido.' }
 return $p
}
function Immutable-Files([string]$Folder) {
 $todo=[Collections.Generic.Stack[string]]::new()
 foreach ($piece in @('config','data','nvim-win64')) {
  $part=Get-Item -LiteralPath (Join-Path $Folder $piece) -Force
  if (-not $part.PSIsContainer -or ($part.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
   throw "Raíz sellada distinta: $piece"
  }
  $todo.Push($part.FullName)
 }
 while ($todo.Count) {
  $dir=$todo.Pop()
  foreach ($e in Get-ChildItem -LiteralPath $dir -Force) {
   if ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Reparse no permitido: $($e.FullName)" }
   if ($e.PSIsContainer) { $todo.Push($e.FullName) } else { $e }
  }
 }
}
function Check-Integrity([string]$Folder) {
 Assert-Release $Folder
 $expected=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::OrdinalIgnoreCase)
 $manifest=Join-Path $Folder 'MANIFIESTO.sha256'; Assert-Acl $manifest
 foreach ($line in Get-Content -LiteralPath $manifest) {
  if ($line -notmatch '^([a-f0-9]{64})  ((?:config|data|nvim-win64)/[^:]+)$') { throw 'Manifiesto inválido.' }
  $rel=$Matches[2]; $digest=$Matches[1]
  if ($rel -match '(^|/)\.\.?(/|$)' -or $rel.Contains('\')) { throw 'Ruta de manifiesto inválida.' }
  $expected.Add($rel,$digest)
 }
 foreach ($row in Immutable-Files $Folder) {
  $rel=$row.FullName.Substring($Folder.Length+1).Replace('\','/')
  if (-not $expected.ContainsKey($rel) -or (Get-FileHash -LiteralPath $row.FullName -Algorithm SHA256).Hash -ine $expected[$rel]) {
    throw "Integridad distinta a preparación: $rel"
  }
  [void]$expected.Remove($rel)
 }
 if ($expected.Count) { throw 'Faltan archivos del manifiesto.' }
}
function Require-Verified([string]$Folder) {
 $stamp=Join-Path $Folder 'verificada.sha256'
 if (-not (Test-Path -LiteralPath $stamp -PathType Leaf)) { throw 'Completa Verificar antes de activar.' }
 Assert-Acl $stamp
 $actual=(Get-FileHash -LiteralPath (Join-Path $Folder 'MANIFIESTO.sha256') -Algorithm SHA256).Hash
 if ((Get-Content -LiteralPath $stamp -Raw).Trim() -ine $actual) { throw 'Verifica de nuevo antes de activar.' }
}
function Get-Archive([string]$Url,[string]$Hash,[string]$Dest,[string]$Temp) {
 if ($Url -notmatch '^https://(?:github\.com|codeload\.github\.com|nodejs\.org)/' -or $Hash -notmatch '^[a-f0-9]{64}$') {
  throw 'Origen HTTPS o huella no admitidos.'
 }
 $archive=Join-Path $Temp ([guid]::NewGuid().ToString()+'.zip')
 $opts=Web-Options $Url 600
 $opts.OutFile=$archive
 Invoke-WebRequest @opts
 if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ine $Hash) { throw "Huella distinta: $Url" }
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 $entries=[IO.Compression.ZipFile]::OpenRead($archive)
 try {
  $list=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
  foreach ($entry in $entries.Entries) {
   $name=$entry.FullName.Replace('\','/').TrimEnd('/')
   if ($name -match '(^/|:|(^|/)\.\.?(/|$)|[. ](/|$))' -or (-not $list.Add($name)) -or
       (($entry.ExternalAttributes -shr 16) -band 0xF000) -eq 0xA000) { throw "Entrada ZIP no admitida: $name" }
  }
 } finally { $entries.Dispose() }
 Expand-Archive -LiteralPath $archive -DestinationPath $Dest
 Remove-Item -LiteralPath $archive
}
function Stage([string]$Folder) {
 if (Test-Path -LiteralPath $Folder) { throw 'Selecciona un identificador nuevo; no se reusa una versión parcial.' }
 if (-not $Python -or -not [IO.Path]::IsPathRooted($Python)) { throw 'Indica -Python con ruta absoluta al Python x64 3.13 revisado.' }
 Assert-Ruta $Python
 if ($Python -notmatch '\.exe$') { throw 'El intérprete debe ser un .exe.' }
 Invoke-Tool $Python @('-I','-c','import sys; assert sys.version_info[:2]==(3,13) and sys.maxsize>2**32')
 $temp=Join-Path $Folder 'descargas'
 $tools=Join-Path $Folder 'data\nvim-data\tools'
 $bin=Join-Path $tools 'bin'
 $plugins=Join-Path $Folder 'data\nvim-data\lazy'
 $npmRoot=Join-Path $tools 'npm'
 foreach ($p in @($temp,$bin,$plugins,$npmRoot,(Join-Path $Folder 'config'),(Join-Path $Folder 'state'),(Join-Path $Folder 'cache'))) {
  [void][IO.Directory]::CreateDirectory($p)
 }
 Copy-Item -LiteralPath (Join-Path $common 'nvim') -Destination (Join-Path $Folder 'config') -Recurse
 $assets=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'locks\assets.json') -Raw | ConvertFrom-Json
 foreach ($asset in $assets.PSObject.Properties) {
  Get-Archive $asset.Value.url $asset.Value.sha256 (Join-Path $temp $asset.Name) $temp
 }
 foreach ($d in @('ahk-lsp','pses','pwsh','git','compiler','luals','cmake','clangd')) {
  $source=Join-Path $temp $d
  if ($d -in @('compiler','cmake','clangd')) {
   $folders=@(Get-ChildItem -LiteralPath $source -Directory)
   if ($folders.Count -ne 1) {throw "ZIP inesperado: $d"}
   $source=$folders[0].FullName
  }
  Move-Item -LiteralPath $source -Destination (Join-Path $tools $d)
 }
 Move-Item -LiteralPath (Join-Path $temp 'neovim\nvim-win64') -Destination (Join-Path $Folder 'nvim-win64')
 $node=(Get-ChildItem -LiteralPath (Join-Path $temp 'node') -Directory | Select-Object -First 1).FullName
 Copy-Item -LiteralPath (Join-Path $node 'node.exe') -Destination (Join-Path $bin 'node.exe')
 $exeMap=@{ 'AutoHotkey64.exe'='ahk';'rg.exe'='rg';'ninja.exe'='ninja';'stylua.exe'='stylua';'taplo.exe'='taplo' }
 foreach ($name in $exeMap.Keys) {
  $found=@(Get-ChildItem -LiteralPath (Join-Path $temp $exeMap[$name]) -Recurse -File -Filter $name)
  if ($found.Count -ne 1) { throw "No se encontró un único $name" }
  Copy-Item -LiteralPath $found[0].FullName -Destination (Join-Path $bin $name)
 }
 New-Item -Path (Join-Path $tools 'empty-git-config') -ItemType File | Out-Null
 New-Item -Path (Join-Path $tools 'no-hooks') -ItemType Directory | Out-Null
 $archives=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'locks\plugins-archives.json') -Raw | ConvertFrom-Json
 $pins=Get-Content -LiteralPath (Join-Path $common 'nvim\lazy-lock.json') -Raw | ConvertFrom-Json
 foreach ($plugin in $archives) {
  if ($plugin.name -notmatch '^[A-Za-z0-9_.-]+$' -or $pins.($plugin.name).commit -ne $plugin.commit) { throw 'Pin de plugin distinto al núcleo común.' }
  $d=Join-Path $temp ('plugin-'+$plugin.name)
  Get-Archive $plugin.url $plugin.sha256 $d $temp
  $sub=@(Get-ChildItem -LiteralPath $d -Directory)
  if ($sub.Count -ne 1) { throw 'ZIP de plugin inesperado.' }
  Move-Item -LiteralPath $sub[0].FullName -Destination (Join-Path $plugins $plugin.name)
 }
 Get-ChildItem Env: | Where-Object { $_.Name -match '^(PIP_|PYTHON|NPM_CONFIG_|NODE_OPTIONS$|NODE_PATH$)' } |
  ForEach-Object { [Environment]::SetEnvironmentVariable($_.Name,$null,'Process') }
 # Expulsar configuración heredada antes de devolver control a los gestores.
 $env:NODE_OPTIONS=$null
 $env:PIP_CONFIG_FILE='NUL'
 $venv=Join-Path $tools 'python'
 Invoke-Tool $Python @('-I','-B','-m','venv',$venv)
 $py=Join-Path $venv 'Scripts\python.exe'
 Invoke-Tool $py @('-I','-B','-m','pip','--disable-pip-version-check','install','--index-url','https://pypi.org/simple',
  '--no-compile','--no-cache-dir','--require-hashes','--only-binary=:all:','--no-deps','-r',
  (Join-Path $PSScriptRoot 'locks\python-cp313-win_amd64.txt'))
 Invoke-Tool $py @('-I','-B','-m','pip','check')
 Copy-Item -LiteralPath @((Join-Path $common 'locks\package.json'),(Join-Path $common 'locks\package-lock.json')) -Destination $npmRoot
 $env:NPM_CONFIG_USERCONFIG=Join-Path $temp 'npm-user'
 $env:NPM_CONFIG_GLOBALCONFIG=Join-Path $temp 'npm-global'
 $env:NPM_CONFIG_CACHE=Join-Path $temp 'npm-cache'
 [IO.File]::WriteAllText($env:NPM_CONFIG_USERCONFIG,'')
 [IO.File]::WriteAllText($env:NPM_CONFIG_GLOBALCONFIG,'')
 $check=Join-Path $temp 'npm-lock-check.cjs'
 [IO.File]::WriteAllText($check,@'
const p = require(process.argv[2]).packages;
if (!p || Object.entries(p).some(([k,v]) => k && (v.link ||
    !v.integrity?.startsWith("sha512-") || !v.resolved?.startsWith("https://registry.npmjs.org/")))) process.exit(2);
'@)
 Invoke-Tool (Join-Path $node 'node.exe') @($check,(Join-Path $npmRoot 'package-lock.json'))
 Push-Location $npmRoot
 try {
  Invoke-Tool (Join-Path $node 'node.exe') @((Join-Path $node 'node_modules\npm\bin\npm-cli.js'),'ci',
   '--ignore-scripts','--no-audit','--no-fund','--registry','https://registry.npmjs.org/')
 } finally { Pop-Location }
 Invoke-Tool $py @('-I','-B',(Join-Path $common 'bin\build-parsers.py'),(Join-Path $common 'locks\parsers.lock.json'),
  (Join-Path $plugins 'nvim-treesitter\parser'),'--windows-compiler',(Join-Path $tools 'compiler\bin\clang.exe'),
  '--curl',(Join-Path $env:SystemRoot 'System32\curl.exe'))
 Remove-Item -LiteralPath $temp -Recurse
 $inventory=Immutable-Files $Folder | Sort-Object FullName | ForEach-Object {
  (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant() +
   '  ' + $_.FullName.Substring($Folder.Length+1).Replace('\','/')
 }
 [IO.File]::WriteAllLines((Join-Path $Folder 'MANIFIESTO.sha256'),[string[]]$inventory)
 [IO.File]::WriteAllText((Join-Path $Folder 'lista.ok'),'Preparada; no activa.')
}
function Web-Options([string]$Url,[int]$Timeout) {
 $opts=@{Uri=$Url;UseBasicParsing=$true;TimeoutSec=$Timeout}
 if ($Proxy) {
  $opts.Proxy=$Proxy
  if ($ProxyCredencialesWindows) {$opts.ProxyUseDefaultCredentials=$true}
 }
 return $opts
}
function Use-Proxy {
 if ($Proxy) {
  $env:HTTPS_PROXY=$Proxy.AbsoluteUri
  $env:HTTP_PROXY=$Proxy.AbsoluteUri
  $env:ALL_PROXY=$Proxy.AbsoluteUri
  $env:NO_PROXY=$null
 }
}
function Test-Proxy {
 # Evitar descargas parciales y separar el motor .NET de curl.
 $curl=Join-Path ([Environment]::GetFolderPath('System')) 'curl.exe'
 foreach ($url in @('https://github.com/neovim/neovim','https://codeload.github.com/folke/lazy.nvim/zip/306a05526ada86a7b30af95c5cc81ffba93fef97',
                     'https://nodejs.org/dist/index.json')) {
  $opts=Web-Options $url 20
  $opts.Method='Head'
  try { $null=Invoke-WebRequest @opts }
  catch { throw "No se alcanzó $url mediante PowerShell. Revisa proxy o confianza TLS de Windows." }
  Write-Host "HTTPS PowerShell OK: $(([uri]$url).Host)"
 }
 foreach ($url in @('https://pypi.org/simple/pip/','https://registry.npmjs.org/prettier','https://gitlab.com/')) {
  & $curl -q -fsSLI --max-time 20 --output NUL $url 2>$null
  if ($LASTEXITCODE -ne 0) { throw "curl no alcanzó $url (código $LASTEXITCODE). Revisa HTTPS_PROXY y la CA sin desactivar TLS." }
  Write-Host "HTTPS curl OK: $(([uri]$url).Host)"
 }
 Write-Host 'Preflight de conectividad, no acredita permisos de todos los archivos ni uso real de pip/npm.'
}
function Verify-Stage([string]$Folder) {
 Check-Integrity $Folder
 Set-Profile $Folder
 $env:NEOVIM_R2_PRUEBA=Join-Path $PSScriptRoot 'pruebas\smoke.lua'
 Invoke-Tool (Join-Path $Folder 'nvim-win64\bin\nvim.exe') @('--headless','-i','NONE','+lua dofile(vim.env.NEOVIM_R2_PRUEBA)','+qa!')
 $env:NEOVIM_R2_TS_LOCK=Join-Path $common 'locks\parsers.lock.json'
 $env:NEOVIM_R2_TS_PRUEBA=Join-Path $common 'pruebas\treesitter.lua'
 Invoke-Tool (Join-Path $Folder 'nvim-win64\bin\nvim.exe') @('--headless','-i','NONE','+lua dofile(vim.env.NEOVIM_R2_TS_PRUEBA)')
 & (Join-Path $PSScriptRoot 'pruebas\Integracion.ps1') -Perfil $Folder
 Check-Integrity $Folder
 $stamp=Join-Path $Folder 'verificada.sha256'
 if (Test-Path -LiteralPath $stamp) { Assert-Acl $stamp }
 [IO.File]::WriteAllText($stamp,(Get-FileHash -LiteralPath (Join-Path $Folder 'MANIFIESTO.sha256') -Algorithm SHA256).Hash)
}
function Activate-Stage([string]$Folder,[string]$Name,[switch]$AlreadyChecked) {
 if (-not $AlreadyChecked) { Check-Integrity $Folder }
 Require-Verified $Folder
 $p=Read-Index
 if ($p.activo -ne $Name) { Write-Index @{activo=$Name;anterior=$p.activo} }
 Write-Host "Versión activa en el lanzador privado: $Name"
}
if ($Proxy -and ($Proxy.UserInfo -or $Proxy.Scheme -notin @('http','https') -or
    $Proxy.AbsolutePath -ne '/' -or $Proxy.Query -or $Proxy.Fragment)) { throw 'Usa un proxy HTTP(S) sin ruta ni credenciales.' }
if ($ProxyCredencialesWindows -and -not $Proxy) { throw 'Indica el proxy autorizado.' }
$managedEnv='^(HTTP_PROXY$|HTTPS_PROXY$|ALL_PROXY$|NO_PROXY$|NPM_CONFIG_|NODE_OPTIONS$|NODE_PATH$|NODE_(DISABLE_)?COMPILE_CACHE$|DEBUGPY_LOG_DIR$|PIP_|PYTHON|NVIM_APPNAME$|NVIM$|NEOVIM_R2_|VIM$|VIMRUNTIME$|VIMINIT$|EXINIT$|LUA_PATH$|LUA_CPATH$|XDG_(CONFIG|DATA|STATE|CACHE)_HOME$)'
$previous=@{}
Get-ChildItem Env: | Where-Object Name -Match $managedEnv | ForEach-Object {$previous[$_.Name]=$_.Value}
try {
 Use-Proxy
 if ($Accion -eq 'Diagnosticar') { Test-Proxy; return }
 if ($Accion -in @('Preparar','Instalar')) { Test-Proxy }
 Private-Root
 [void][IO.Directory]::CreateDirectory($versions)
 Assert-Acl $versions
 $folder=Join-Path $versions $Version
 if ($Accion -eq 'Abrir') {
  $p=Read-Index
  if (-not $p.activo) { throw 'No hay revisión activada.' }
  $folder=Join-Path $versions $p.activo
  Assert-Release $folder
  Require-Verified $folder
  Set-Profile $folder
  & (Join-Path $folder 'nvim-win64\bin\nvim.exe') @ArgumentosEditor
  exit $LASTEXITCODE
 }
 $lock=Join-Path $root 'gestion.lock'
 if (Test-Path -LiteralPath $lock) { Assert-Acl $lock }
 $f=[IO.File]::Open($lock,'OpenOrCreate','ReadWrite','None')
 try {
  switch ($Accion) {
   'Instalar' {
    Stage $folder
    Verify-Stage $folder
    Activate-Stage $folder $Version -AlreadyChecked
   }
   'Preparar' { Stage $folder }
   'Verificar' { Verify-Stage $folder }
   'Activar' { Activate-Stage $folder $Version }
   'Revertir' {
    $p=Read-Index
    if (-not $p.activo -and -not $p.anterior) { throw 'Nunca se ha activado una versión.' }
    if ($p.anterior) {
     Activate-Stage (Join-Path $versions $p.anterior) $p.anterior
    } else {
     Write-Index @{activo='';anterior=$p.activo}
     Write-Host 'Lanzador desactivado; se conserva la versión y no se modifica Neovim habitual.'
    }
   }
  }
 } finally { $f.Dispose() }
} finally {
 Get-ChildItem Env: | Where-Object Name -Match $managedEnv | ForEach-Object {
  if (-not $previous.ContainsKey($_.Name)) { [Environment]::SetEnvironmentVariable($_.Name,$null,'Process') }
 }
 foreach ($name in $previous.Keys) { [Environment]::SetEnvironmentVariable($name,$previous[$name],'Process') }
}
