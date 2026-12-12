#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$path = Join-Path $root 'src\Cosmos.Kernel.System\PublicAPI.Unshipped.txt'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw 'Missing public API manifest.' }
$source = [IO.File]::ReadAllText($path)
$required = @(
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.SoftwareInterruptRsp103(uint apicId) -> ulong',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.TestIstTop103(uint cpu) -> ulong'
)
$lines = @($source -split '\r?\n')
$missing = @($required | Where-Object { $lines -cnotcontains $_ })
if ($missing.Count -eq 0) { Write-Host '[SMP] IST103 API already registered.'; exit 0 }
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
if (-not $source.EndsWith("`n")) { $source += $nl }
[IO.File]::WriteAllText($path, $source + ($missing -join $nl) + $nl, [Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Registered IST103 public read-only diagnostics.'
