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
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing $path" }
$s = [IO.File]::ReadAllText($path)
$token = '/* COSMOS_EXCEPTION_RECORD107 */'
if ($s.Contains($token))
{
    foreach ($needed in @('s_bp_frame_vector107', 's_bp_frame_error107', '__cosmos_smp_bp_vector107', '__cosmos_smp_bp_error107'))
    {
        if (-not $s.Contains($needed)) { throw "Partial exception record107 patch: $needed" }
    }
    Write-Host '[SMP] Native exception record107 already installed.'
    exit 0
}
if (-not $s.Contains('/* COSMOS_EXCEPTION_FRAME105 */')) { throw 'Exception-frame105 prerequisite missing.' }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
$anchor = 'uint64_t s_bp_frame_previous_rsp105[256];'
if (-not $s.Contains($anchor)) { throw 'Exception-frame105 record anchor missing.' }
$declaration = @'
/* COSMOS_EXCEPTION_RECORD107 */
/* Vector 3 has NO processor-pushed error code. The zero below is an
 * explicitly synthesized normalization value, not a value read from a CPU frame.
 * These records are diagnostic-only until a full exception dispatcher exists. */
uint64_t s_bp_frame_vector107[256];
uint64_t s_bp_frame_error107[256];
uint64_t __cosmos_smp_bp_vector107(uint32_t apic)
{ return apic < 256u ? __atomic_load_n(&s_bp_frame_vector107[apic], __ATOMIC_ACQUIRE) : 0u; }
uint64_t __cosmos_smp_bp_error107(uint32_t apic)
{ return apic < 256u ? __atomic_load_n(&s_bp_frame_error107[apic], __ATOMIC_ACQUIRE) : UINT64_MAX; }
'@
$s = $s.Replace($anchor, $anchor + $nl + $declaration.Replace("`n",$nl))
# Publish vector/error before the existing release signal (atomic handler count).
$anchor = '    "leaq s_bp_count104(%rip), %rax\n"' + $nl + '    "lock incq (%rax,%rbx,8)\n"'
$occurrences = ([regex]::Matches($s, [regex]::Escape($anchor))).Count
if ($occurrences -ne 1) { throw "Unexpected breakpoint-handler count publication anchors: $occurrences" }
$record = @'
    /* #BP has no hardware error code; synthesize zero for the record. */
    "leaq s_bp_frame_vector107(%rip), %rax\n"
    "movq $3, (%rax,%rbx,8)\n"
    "leaq s_bp_frame_error107(%rip), %rax\n"
    "movq $0, (%rax,%rbx,8)\n"
'@
$s = $s.Replace($anchor, $record.Replace("`n",$nl) + $anchor)
$backup = $path + '.pre-record107.bak'
if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { [IO.File]::Copy($path,$backup) }
[IO.File]::WriteAllText($path,$s,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed native breakpoint exception vector/error record107.'
