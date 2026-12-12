#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$path = Join-Path $root 'src\Cosmos.Kernel.System\PublicAPI.Unshipped.txt'
$s = [IO.File]::ReadAllText($path)
$lines = @($s -split '\r?\n')
$required = @(
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.ApThreadContextState109(uint logical) -> uint',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.ApThreadStack109(uint logical) -> ulong',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.ApThreadGs109(uint logical) -> ulong',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.ApThreadApic109(uint logical) -> uint'
)
$missing = @($required | Where-Object { $lines -cnotcontains $_ })
if ($missing.Count -eq 0) { Write-Host '[SMP] Native AP thread-context API109 already declared.'; exit 0 }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
if (-not $s.EndsWith("`n")) { $s += $nl }
[IO.File]::WriteAllText($path, $s + ($missing -join $nl) + $nl, [Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Native AP thread-context API109 declared.'
