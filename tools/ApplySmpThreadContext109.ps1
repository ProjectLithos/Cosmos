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
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Native SMP source missing: $path" }
$s = [IO.File]::ReadAllText($path)
$old = '        (void)__cosmos_runtime_ap_handoff_preflight(index);'
$new = '        (void)__cosmos_runtime_ap_prepare_thread_context109(index);'
$decl = 'extern uint32_t __cosmos_runtime_ap_prepare_thread_context109(uint32_t source);'
if ($s.Contains($new))
{
    if (-not $s.Contains($decl)) { throw 'Partial thread-context109 installation' }
    Write-Host '[SMP] Native AP thread-context109 already installed.'
    exit 0
}
if (([regex]::Matches($s, [regex]::Escape($old))).Count -ne 1) { throw 'Expected one native handoff108 call; refusing ambiguous patch.' }
if (-not $s.Contains('static void cosmos_smp_ap_entry(') -or -not $s.Contains('#include <stdint.h>')) { throw 'Native AP source anchors missing' }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
$s = $s.Replace($old, $old + $nl + $new)
$s = $s.Replace('#include <stdint.h>', '#include <stdint.h>' + $nl + $decl)
$backup = $path + '.pre-thread-context109.bak'
if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { [IO.File]::Copy($path, $backup) }
[IO.File]::WriteAllText($path, $s, [Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Added AP-owned native thread-context publication; managed entry still denied.'
