#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) { $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
$path = Join-Path $Repository 'src\Cosmos.Kernel\Bootstrap\smp.c'
$s = [IO.File]::ReadAllText($path)
$token = '/* COSMOS_EXCEPTION_FRAME105 */'
if ($s.Contains($token)) {
    foreach ($required in @('__cosmos_smp_bp_frame_rip105', '__cosmos_smp_bp_frame_flags105', '__cosmos_smp_bp_frame_previous_rsp105', 's_bp_frame_cs105')) {
        if (-not $s.Contains($required)) { throw "Incomplete exception frame105 patch: $required" }
    }
    Write-Host '[SMP] Native exception frame105 already installed.'
    exit 0
}
if (-not $s.Contains('/* COSMOS_BP_LIVE104 */')) { throw 'Missing native breakpoint104 prerequisite.' }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
$anchor = 'uint64_t s_bp_count104[256];'
if (-not $s.Contains($anchor)) { throw 'Native breakpoint count anchor missing.' }
$declaration = @'
/* COSMOS_EXCEPTION_FRAME105 */
/* Written by the actual #BP handler; indexed by the executing APIC ID. */
uint64_t s_bp_frame_rip105[256];
uint64_t s_bp_frame_cs105[256];
uint64_t s_bp_frame_flags105[256];
uint64_t s_bp_frame_previous_rsp105[256];
uint64_t __cosmos_smp_bp_frame_rip105(uint32_t apic)
{ return apic < 256u ? __atomic_load_n(&s_bp_frame_rip105[apic], __ATOMIC_ACQUIRE) : 0u; }
uint64_t __cosmos_smp_bp_frame_cs105(uint32_t apic)
{ return apic < 256u ? __atomic_load_n(&s_bp_frame_cs105[apic], __ATOMIC_ACQUIRE) : 0u; }
uint64_t __cosmos_smp_bp_frame_flags105(uint32_t apic)
{ return apic < 256u ? __atomic_load_n(&s_bp_frame_flags105[apic], __ATOMIC_ACQUIRE) : 0u; }
uint64_t __cosmos_smp_bp_frame_previous_rsp105(uint32_t apic)
{ return apic < 256u ? __atomic_load_n(&s_bp_frame_previous_rsp105[apic], __ATOMIC_ACQUIRE) : 0u; }
'@
$s = $s.Replace($anchor,$anchor + $nl + $declaration.Replace("`n",$nl))
$anchor = '    "leaq s_bp_count104(%rip), %rax\n"' + $nl + '    "lock incq (%rax,%rbx,8)\n"'
if (-not $s.Contains($anchor)) { throw 'Nested breakpoint assembly layout changed; refusing unsafe frame capture.' }
$save = @'
    /* r8 points to the CPU-pushed frame, before our five saved registers.
       IST delivery pushes RIP, CS, RFLAGS, previous RSP, previous SS. */
    "leaq s_bp_frame_rip105(%rip), %rax\n"
    "movq 0(%r8), %rdx\n"
    "movq %rdx, (%rax,%rbx,8)\n"
    "leaq s_bp_frame_cs105(%rip), %rax\n"
    "movq 8(%r8), %rdx\n"
    "movq %rdx, (%rax,%rbx,8)\n"
    "leaq s_bp_frame_flags105(%rip), %rax\n"
    "movq 16(%r8), %rdx\n"
    "movq %rdx, (%rax,%rbx,8)\n"
    "leaq s_bp_frame_previous_rsp105(%rip), %rax\n"
    "movq 24(%r8), %rdx\n"
    "movq %rdx, (%rax,%rbx,8)\n"
'@
# Ensure record is published before incrementing the completion count.
$s = $s.Replace($anchor,$save.Replace("`n",$nl) + $anchor)
$backup = $path + '.pre-frame105.bak'
if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { [IO.File]::Copy($path,$backup) }
[IO.File]::WriteAllText($path,$s,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Native breakpoint exception frame capture installed.'
