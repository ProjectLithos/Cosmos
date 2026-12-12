#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository))
{
    $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}
$path = Join-Path $Repository 'src\Cosmos.Kernel\Bootstrap\smp.c'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing native SMP source: $path" }
$s = [IO.File]::ReadAllText($path)
$call = '        (void)__cosmos_runtime_ap_handoff_preflight(index);'
$gs = '        (void)__cosmos_runtime_install_ap_gs(index);'
$decl = 'extern uint32_t __cosmos_runtime_ap_handoff_preflight(uint32_t limine_index);'
if ($s.Contains($call))
{
    if (-not $s.Contains($decl) -or -not $s.Contains($gs)) { throw 'Partial AP preflight108 install' }
    Write-Host '[SMP] AP-managed handoff preflight108 already installed.'
    exit 0
}
if (([regex]::Matches($s,[regex]::Escape($gs))).Count -ne 1) { throw 'Expected one AP GS binding call in worker loop' }
if (-not $s.Contains('static void cosmos_smp_ap_entry(')) { throw 'Native AP entry missing' }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
# Only install the call in the existing AP worker loop, after the per-AP GS bind.
$s = $s.Replace($gs, $gs + $nl + $call)
$include = '#include <stdint.h>'
if (-not $s.Contains($include)) { throw 'stdint.h include missing' }
$s = $s.Replace($include, $include + $nl + $decl)
$backup = $path + '.pre-handoff108.bak'
if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { [IO.File]::Copy($path,$backup) }
[IO.File]::WriteAllText($path,$s,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed native AP-owned managed handoff preflight108 (no managed entry).'
