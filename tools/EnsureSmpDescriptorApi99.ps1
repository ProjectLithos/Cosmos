#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$path = Join-Path $root 'src\Cosmos.Kernel.System\PublicAPI.Unshipped.txt'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw 'Missing public API manifest.' }
$source = [IO.File]::ReadAllText($path)
$required = @(
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.HasDescriptorSnapshot(uint cpu) -> bool',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.GdtBase(uint cpu) -> ulong',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.GdtLimit(uint cpu) -> uint',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.TaskRegister(uint cpu) -> uint',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.InitialStackPointer(uint cpu) -> ulong'
)
$lines = @($source -split '\r?\n')
$missing = @($required | Where-Object { $lines -cnotcontains $_ })
if ($missing.Count -eq 0) { Write-Host '[SMP] Descriptor audit public API declarations present.'; exit 0 }
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$append = ($missing -join $nl) + $nl
if (-not $source.EndsWith("`n")) { $source += $nl }
[IO.File]::WriteAllText($path, $source + $append, [Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Added descriptor audit public API declarations.'
