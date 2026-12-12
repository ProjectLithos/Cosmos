#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$path = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\src\Cosmos.Kernel.System\PublicAPI.Unshipped.txt'))
$s = [IO.File]::ReadAllText($path)
$lines = @($s -split '\r?\n')
$items = @(
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.ParkEntered110(uint logical) -> ulong',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.ParkExited110(uint logical) -> ulong',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.ParkStack110(uint logical) -> ulong',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.ParkState110(uint logical) -> uint'
)
$missing = @($items | Where-Object { $lines -cnotcontains $_ })
if ($missing.Count -gt 0) {
 $nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
 if (-not $s.EndsWith("`n")) { $s += $nl }
 [IO.File]::WriteAllText($path, $s + ($missing -join $nl) + $nl,[Text.UTF8Encoding]::new($false))
}
Write-Host '[SMP] AP native park-context public API110 verified.'
