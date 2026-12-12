#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$path = Join-Path $root 'src\Cosmos.Kernel.System\PublicAPI.Unshipped.txt'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw 'Missing public API manifest.' }
$source=[IO.File]::ReadAllText($path)
$required=@(
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.TssStatus(uint cpu) -> uint',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.TssSelector(uint cpu) -> uint',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.TssGdtBase(uint cpu) -> ulong',
 'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.IstStackTop(uint cpu, uint slot) -> ulong'
)
$lines=@($source -split '\r?\n')
$missing=@($required | Where-Object { $lines -cnotcontains $_ })
if ($missing.Count -eq 0) { Write-Host '[SMP] TSS public API entries already present.'; exit 0 }
$nl=if($source.Contains("`r`n")){"`r`n"}else{"`n"}
if(-not $source.EndsWith("`n")){$source+=$nl}
[IO.File]::WriteAllText($path,$source+($missing -join $nl)+$nl,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Registered native TSS diagnostics public API.'
