#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) { $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
$path = Join-Path $Repository 'src\Cosmos.Kernel\Bootstrap\smp.c'
$s = [IO.File]::ReadAllText($path)
$enter = '                uint32_t park110 = __cosmos_runtime_ap_park_enter110(index, park_epoch);'
$exit = '                (void)__cosmos_runtime_ap_park_exit110(index, park_epoch);'
$decl = 'extern uint32_t __cosmos_runtime_ap_park_enter110(uint32_t source, uint64_t epoch);'
if ($s.Contains($enter) -and $s.Contains($exit) -and $s.Contains($decl)) { Write-Host '[SMP] AP park-context110 already installed.'; exit 0 }
if ($s.Contains($enter) -or $s.Contains($exit) -or $s.Contains($decl)) { throw 'Partial park-context110 integration; refusing duplicate patch' }
$old1 = '                __atomic_store_n(&s_park_arrived[index], park_epoch, __ATOMIC_RELEASE);'
$old2 = '                while (__atomic_load_n(&s_park_requested, __ATOMIC_ACQUIRE) == park_epoch)'
if (([regex]::Matches($s, [regex]::Escape($old1))).Count -ne 1 -or ([regex]::Matches($s,[regex]::Escape($old2))).Count -ne 1) { throw 'Unexpected native park loop: refusing patch' }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
# A failed preflight may still acknowledge the existing native park, but
# the additional context stays absent and diagnostics explicitly FAIL.
$s = $s.Replace($old1, $enter + $nl + $old1)
$oldLoop = '                    cosmos_pause();' + $nl + '                continue;'
if (([regex]::Matches($s,[regex]::Escape($oldLoop))).Count -ne 1) { throw 'Native park exit anchor not unique' }
$s = $s.Replace($oldLoop, '                    cosmos_pause();' + $nl + '                if (park110 != 0u)' + $nl + '                {' + $nl + $exit + $nl + '                }' + $nl + '                continue;')
$s = $s.Replace('#include <stdint.h>', '#include <stdint.h>' + $nl + $decl + $nl + 'extern uint32_t __cosmos_runtime_ap_park_exit110(uint32_t source, uint64_t epoch);')
$bak = $path + '.pre-park-context110.bak'
if (-not (Test-Path -LiteralPath $bak -PathType Leaf)) { [IO.File]::Copy($path,$bak) }
[IO.File]::WriteAllText($path,$s,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] AP native rendezvous context110 integrated; no managed GC safepoint.'
