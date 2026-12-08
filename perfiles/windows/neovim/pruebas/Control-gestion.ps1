#Requires -Version 5.1
# Prueba modelada: importa exclusivamente funciones tras parsear el script;
# no ejecuta su inicialización Windows, instala ni consulta la red.
$ErrorActionPreference='Stop'
$t=$null; $errors=$null
$source=Join-Path $PSScriptRoot '..\Gestionar-R2.ps1'
$ast=[System.Management.Automation.Language.Parser]::ParseFile($source,[ref]$t,[ref]$errors)
if ($errors.Count) { throw 'No se pudo analizar el lanzador.' }
$names=@('Web-Options','Use-Proxy','Read-Index','Activate-Stage','Require-Verified')
foreach ($name in $names) {
 $def=$ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name},$true)
 if ($def.Count -ne 1) {throw "Se esperaba una declaración de $name"}
 . ([scriptblock]::Create($def[0].Extent.Text))
}
function Assert-Acl([string]$Path) { if (-not (Test-Path -LiteralPath $Path)) {throw 'Ruta de prueba ausente'} }
$script:escritos=@()
function Write-Index($Record) { $script:escritos+=@($Record) }
function Check-Integrity($Folder) { $script:comprobado=$Folder }
function ExpectedFailure([scriptblock]$Test,[string]$Texto) {
 $caught=$null
 try { & $Test } catch {$caught=$_.Exception.Message}
 if (-not $caught -or $caught -notlike "*$Texto*") {throw "Se esperaba un fallo por $Texto; obtenido $caught"}
}
$root=Join-Path ([IO.Path]::GetTempPath()) ('neo-r2-control-'+[guid]::NewGuid())
$before=@{}
foreach ($name in @('HTTP_PROXY','HTTPS_PROXY','ALL_PROXY','NO_PROXY')) {
 $before[$name]=[Environment]::GetEnvironmentVariable($name,'Process')
}
try {
 [void][IO.Directory]::CreateDirectory($root)
 $active=Join-Path $root 'activo.json'
 $proxy=[uri]'http://synthetic.invalid:8080/'
 $ProxyCredencialesWindows=$true
 $opts=Web-Options 'https://example.invalid/release.zip' 60
 if ($opts.Proxy -ne $proxy -or -not $opts.ProxyUseDefaultCredentials -or $opts.TimeoutSec -ne 60) {throw 'Opciones de proxy incorrectas'}
 $env:NO_PROXY='synthetic.invalid'
 Use-Proxy
 if ($env:HTTPS_PROXY -ne $proxy.AbsoluteUri -or $env:NO_PROXY) {throw 'Desvío no previsto del proxy'}
 $proxy=$null
 if ((Web-Options 'https://example.invalid' 20).ContainsKey('Proxy')) {throw 'Sin proxy explícito debe delegarse al sistema'}
 Write-Output 'OK opciones HTTPS: proyecto sintético, sin transporte ni credenciales'
 if ((Read-Index).activo) {throw 'Puntero inicial distinto de vacío'}
 $manifest=Join-Path $root 'MANIFIESTO.sha256'
 $stamp=Join-Path $root 'verificada.sha256'
 [IO.File]::WriteAllText($manifest,'version de prueba')
 ExpectedFailure {Activate-Stage $root 'nueva' -AlreadyChecked} 'Completa Verificar'
 [IO.File]::WriteAllText($stamp,'huella incorrecta')
 ExpectedFailure {Activate-Stage $root 'nueva' -AlreadyChecked} 'Verifica de nuevo'
 if ($escritos.Count) {throw 'Se cambió el puntero sin verificar'}
 [IO.File]::WriteAllText($stamp,(Get-FileHash -LiteralPath $manifest -Algorithm SHA256).Hash)
 [IO.File]::WriteAllText($active,'{"activo":"previa","anterior":"original"}')
 Activate-Stage $root 'nueva'
 if ($escritos.Count -ne 1 -or $escritos[0].anterior -ne 'previa' -or
     $escritos[0].activo -ne 'nueva' -or $comprobado -ne $root) {throw 'Activación o reversión modeladas incorrectas'}
 [IO.File]::WriteAllText($active,'{"activo":"","anterior":"previa"}')
 if ((Read-Index).anterior -ne 'previa') {throw 'Puntero desactivado incorrecto'}
 [IO.File]::WriteAllText($active,'{"activo":"../fuera","anterior":"previa"}')
 ExpectedFailure {Read-Index} 'Índice'
 Write-Output 'OK índice y huella: sin publicar antes de verificar; conserva anterior y rechaza escape'
} finally {
 foreach ($name in $before.Keys) { [Environment]::SetEnvironmentVariable($name,$before[$name],'Process') }
 if (Test-Path -LiteralPath $root) {Remove-Item -LiteralPath $root -Recurse}
}
