#Requires -Version 5.1
param([Parameter(Mandatory)][string]$Perfil, [ValidateRange(1,20)][int]$Repeticiones=5)
$ErrorActionPreference='Stop'
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class NeoR2Io {
 [StructLayout(LayoutKind.Sequential)] public struct Counters {
  public ulong ReadOperations, WriteOperations, OtherOperations, ReadBytes, WriteBytes, OtherBytes;
 }
 [DllImport("kernel32.dll", SetLastError=true)]
 public static extern bool GetProcessIoCounters(IntPtr process, out Counters counters);
}
'@
$exe=Join-Path $Perfil 'nvim-win64\bin\nvim.exe'
$env:NVIM_APPNAME='nvim'
$env:XDG_CONFIG_HOME=Join-Path $Perfil 'config'
$env:XDG_DATA_HOME=Join-Path $Perfil 'data'
$root=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) ('NeoR2-medir-'+[guid]::NewGuid())
[void][IO.Directory]::CreateDirectory($root)
# Solo lectura de datos del perfil; estado/cache sintéticos. No se vacía caché del SO.
$env:XDG_STATE_HOME=Join-Path $root 'state'
$env:XDG_CACHE_HOME=Join-Path $root 'cache'
foreach ($i in 0..$Repeticiones) {
 foreach ($modo in @('clean','r2')) {
  $trace=Join-Path $root "$modo-$i.log"
  $arguments=@('--headless','-i','NONE','--startuptime',('"' + $trace + '"'),'+qa!')
  if ($modo -eq 'clean') { $arguments=@('--clean')+$arguments }
  $s=[Diagnostics.Stopwatch]::StartNew()
  $process=Start-Process -FilePath $exe -ArgumentList $arguments -PassThru -WorkingDirectory $root
  $rss=$null; $cpu=$null
  while (-not $process.WaitForExit(5)) {
   try {
    $process.Refresh()
    $rss=[Math]::Max([long]$rss,$process.WorkingSet64)
    $cpu=$process.TotalProcessorTime.TotalMilliseconds
   } catch {}
  }
  $s.Stop()
  $io=[NeoR2Io+Counters]::new()
  $haveIo=$false
  try { $haveIo=[NeoR2Io]::GetProcessIoCounters($process.Handle,[ref]$io) } catch {}

  if ($process.ExitCode -ne 0) { throw "nvim devolvió $($process.ExitCode)" }
  [pscustomobject]@{modo=$modo;muestra=$i;clase=$(if($i -eq 0){'primera observada'}else{'caliente'});
   pared_ms=[Math]::Round($s.Elapsed.TotalMilliseconds,2);rss_max_observado_bytes=$rss;cpu_ms_observada=$cpu;lectura_bytes=$(if($haveIo){$io.ReadBytes});escritura_bytes=$(if($haveIo){$io.WriteBytes});traza=$trace}
 }
}
