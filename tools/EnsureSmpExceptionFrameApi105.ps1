#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$path = Join-Path $root 'src\Cosmos.Kernel.System\PublicAPI.Unshipped.txt'
$s = [IO.File]::ReadAllText($path)
$required = @(
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.BreakpointFrameRip105(uint apic) -> ulong',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.BreakpointFrameCs105(uint apic) -> ulong',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.BreakpointFrameFlags105(uint apic) -> ulong',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.BreakpointFramePreviousRsp105(uint apic) -> ulong'
)
$lines = @($s -split '\r?\n')
$missing = @($required | Where-Object { $lines -cnotcontains $_ })
if ($missing.Count -eq 0) { Write-Host '[SMP] Exception frame API105 already registered.'; exit 0 }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
if (-not $s.EndsWith("`n")) { $s += $nl }
[IO.File]::WriteAllText($path,$s + ($missing -join $nl) + $nl,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Exception frame API105 registered.'
