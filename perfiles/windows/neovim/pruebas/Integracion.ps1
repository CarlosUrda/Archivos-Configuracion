#Requires -Version 5.1
param([Parameter(Mandatory)][string]$Perfil)
$ErrorActionPreference='Stop'
$root=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) ('NeoR2-fixture-'+[guid]::NewGuid())
$paths=@('proyecto A','proyecto B','config no confiable','conftest no confiable')
foreach ($piece in $paths) {
 $repo=Join-Path $root $piece
 [void][IO.Directory]::CreateDirectory($repo)
 Set-Content -LiteralPath (Join-Path $repo 'Makefile') -Value '## Marcador de fixture' -Encoding Ascii
 Set-Content -LiteralPath (Join-Path $repo 'test_base.py') -Value 'def test_base(): assert 1 + 1 == 2' -Encoding Ascii
}
$project=Join-Path $root 'proyecto A'
$foreign=Join-Path $root 'proyecto B'
# Jamás en una aplicación real. Junction no necesita privilegios de administrador.
New-Item -Path (Join-Path $project 'ajeno') -ItemType Junction -Target $foreign | Out-Null
# El conftest superior nunca se puede cargar, aun en la precarga.
Set-Content -LiteralPath (Join-Path $root 'conftest.py') -Encoding Ascii -Value 'raise RuntimeError("fuera de la raiz")'
Set-Content -LiteralPath (Join-Path $root 'pytest.ini') -Encoding Ascii -Value "[pytest]`naddopts = --no-aprobado"
$utf8=New-Object Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $project 'test.ps1'),'Write-Output "hola"',$utf8)
[IO.File]::WriteAllText((Join-Path $project 'test.ahk'),"#Requires AutoHotkey v2.0`r`nExitApp(0)",$utf8)
$cmake=@'
cmake_minimum_required(VERSION 3.19)
project(NeoFixture LANGUAGES C)
enable_testing()
add_executable(neo-fixture main.c)
add_test(NAME neo-fixture COMMAND neo-fixture)
'@
foreach ($dir in @($project,$foreign)) {
 [IO.File]::WriteAllText((Join-Path $dir 'CMakeLists.txt'),$cmake,$utf8)
 [IO.File]::WriteAllText((Join-Path $dir 'main.c'),'int main(void) { return 0; }',$utf8)
}
[IO.File]::WriteAllText((Join-Path $project 'consulta.sql'),'select * from prueba;',$utf8)
New-Item -Path (Join-Path $foreign '.nvim-build') -ItemType Junction -Target $project | Out-Null
$nested=Join-Path $root 'conftest no confiable\deep'
[void][IO.Directory]::CreateDirectory($nested)
[IO.File]::WriteAllText((Join-Path $nested 'test_deep.py'),'def test_deep(): assert True',$utf8)
$hard=Join-Path $root 'externo.py'
[IO.File]::WriteAllText($hard,'raise RuntimeError("conftest-hardlink fue ejecutado")',$utf8)
New-Item -Path (Join-Path $nested 'conftest.py') -ItemType HardLink -Target $hard | Out-Null
New-Item -Path (Join-Path $root 'config no confiable\pytest.ini') -ItemType HardLink -Target (Join-Path $root 'pytest.ini') | Out-Null
$regular=Join-Path $project 'deep'
[void][IO.Directory]::CreateDirectory($regular)
[IO.File]::WriteAllText((Join-Path $regular 'conftest.py'),"def pytest_configure(config): pass",$utf8)
[IO.File]::WriteAllText((Join-Path $regular 'test_deep.py'),'def test_deep(): assert True',$utf8)
$env:NVIM_APPNAME='nvim'
$env:XDG_CONFIG_HOME=Join-Path $Perfil 'config'
$env:XDG_DATA_HOME=Join-Path $Perfil 'data'
$env:XDG_STATE_HOME=Join-Path $root 'state'
$env:XDG_CACHE_HOME=Join-Path $root 'cache'
[void][IO.Directory]::CreateDirectory((Join-Path $env:XDG_STATE_HOME 'nvim-data'))
[void][IO.Directory]::CreateDirectory((Join-Path $env:XDG_CACHE_HOME 'nvim'))
$env:NEOVIM_R2_FIXTURE=$root
$env:NEOVIM_R2_PRUEBA=Join-Path $PSScriptRoot 'integracion.lua'
$exe=Join-Path $Perfil 'nvim-win64\bin\nvim.exe'
& $exe --headless -i NONE '+lua dofile(vim.env.NEOVIM_R2_PRUEBA)' '+qa!'
if ($LASTEXITCODE -ne 0) { throw "Falló fixture: $root" }
Write-Output "Fixture reproducible conservado: $root"
