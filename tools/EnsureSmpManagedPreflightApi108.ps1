#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$path = Join-Path $root 'src\Cosmos.Kernel.System\PublicAPI.Unshipped.txt'
$s = [IO.File]::ReadAllText($path)
$required = @(
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.ManagedHandoffPreflight108(uint logical) -> uint',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.ManagedApEntryAllowed108(uint logical) -> bool'
)
$lines = @($s -split '\r?\n')
$missing = @($required | Where-Object { $lines -cnotcontains $_ })
if ($missing.Count -eq 0) { Write-Host '[SMP] AP managed preflight108 PublicAPI already registered.'; exit 0 }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
if (-not $s.EndsWith("`n")) { $s += $nl }
[IO.File]::WriteAllText($path,$s + ($missing -join $nl) + $nl,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] AP managed preflight108 PublicAPI registered.'
