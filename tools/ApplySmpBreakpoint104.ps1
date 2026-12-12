#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) { $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
$path = Join-Path $Repository 'src\Cosmos.Kernel\Bootstrap\smp.c'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing SMP native source: $path" }
$s = [IO.File]::ReadAllText($path)
$token = '/* COSMOS_BP_LIVE104 */'
if ($s.Contains($token)) {
    foreach ($required in @('cosmos_smp_breakpoint_handler104:', 's_bp_probe_enabled104', '__cosmos_smp_bp_arm104', 'COSMOS_SMP_BP_VECTOR104')) {
        if (-not $s.Contains($required)) { throw "Partial BP104 native patch, missing $required" }
    }
    Write-Host '[SMP] Nested breakpoint test already integrated.'
    exit 0
}
if (-not $s.Contains('/* COSMOS_IST_LIVE103 */') -or -not $s.Contains('/* COSMOS_AP_TSS100_INTEGRATED */')) {
    throw 'Expected IST103/TSS100 prerequisites missing.'
}
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
$declare = 'uint64_t s_softirq_rsp_by_apic103[256];'
if (-not $s.Contains($declare)) { throw 'Missing native F2 stack capture.' }
$addition = @'
/* COSMOS_BP_LIVE104 */
/* Set only by the BSP during an explicit diagnostic. Never enables IF. */
#define COSMOS_SMP_BP_VECTOR104 3u
uint32_t s_bp_probe_enabled104; /* referenced by file-scope assembly: stable ELF symbol */
uint64_t s_bp_rsp104[256];
uint64_t s_bp_count104[256];
uint32_t __cosmos_smp_bp_arm104(uint32_t enabled)
{
    if (enabled > 1u) return 0u;
    __atomic_store_n(&s_bp_probe_enabled104, enabled, __ATOMIC_RELEASE);
    return 1u;
}
uint64_t __cosmos_smp_bp_rsp104(uint32_t apic)
{ return apic < 256u ? __atomic_load_n(&s_bp_rsp104[apic], __ATOMIC_ACQUIRE) : 0u; }
uint64_t __cosmos_smp_bp_count104(uint32_t apic)
{ return apic < 256u ? __atomic_load_n(&s_bp_count104[apic], __ATOMIC_ACQUIRE) : 0u; }
extern uint64_t __cosmos_ap_tss_ist6_top104(uint32_t cpu);
extern void cosmos_smp_breakpoint_handler104(void);
'@
$s = $s.Replace($declare, $declare + $nl + $addition.Replace("`n",$nl))
# Nested breakpoint occurs while executing on IST5. The #BP gate switches to IST6.
$anchor = '    "lock incq s_softirq_received(%rip)\n"'
if (-not $s.Contains($anchor)) { throw 'F2 handler changed; cannot add nested #BP.' }
$inject = @'
    /* Execute #BP only when the BSP arms the explicit diagnostic. */
    "cmpl $0, s_bp_probe_enabled104(%rip)\n"
    "je 8f\n"
    "int3\n"
    "8:\n"
'@
$s = $s.Replace($anchor, $inject.Replace("`n",$nl) + $anchor)
# The handler preserves CPUID-clobbered registers and returns to F2 on IST5.
$anchor = '    ".global cosmos_smp_ipi_handler\n"'
if (-not $s.Contains($anchor)) { throw 'Native interrupt assembler anchor changed.' }
$handler = @'
    /* A real x86 breakpoint exception, nested from the F2 IST5 handler. */
    ".global cosmos_smp_breakpoint_handler104\n"
    ".type cosmos_smp_breakpoint_handler104,@function\n"
    "cosmos_smp_breakpoint_handler104:\n"
    "pushq %rax\n"
    "pushq %rbx\n"
    "pushq %rcx\n"
    "pushq %rdx\n"
    "pushq %r8\n"
    "leaq 40(%rsp), %r8\n"
    "movl $1, %eax\n"
    "xorl %ecx, %ecx\n"
    "cpuid\n"
    "shrl $24, %ebx\n"
    "cmpl $255, %ebx\n"
    "ja 7f\n"
    "leaq s_bp_rsp104(%rip), %rax\n"
    "movq %r8, (%rax,%rbx,8)\n"
    "leaq s_bp_count104(%rip), %rax\n"
    "lock incq (%rax,%rbx,8)\n"
    "7:\n"
    "popq %r8\n"
    "popq %rdx\n"
    "popq %rcx\n"
    "popq %rbx\n"
    "popq %rax\n"
    "iretq\n"
'@
$s = $s.Replace($anchor, $handler.Replace("`n",$nl) + $anchor)
# Must install #BP gate on both software-only and hardware-IPI IDT rebuilding paths.
$anchor = '    struct cosmos_ipi_idtr idtr = {'
$sites = $s.Split([string[]]@($anchor), [StringSplitOptions]::None).Count - 1
if ($sites -ne 2) { throw "Expected two IDT installers; found $sites." }
$gate = @'
    /* Dedicated #BP gate only: no change to normal interrupt-enable state. */
    cosmos_set_idt_gate(&s_ap_test_idt[index][COSMOS_SMP_BP_VECTOR104],
                        (uintptr_t)cosmos_smp_breakpoint_handler104, selector);
    s_ap_test_idt[index][COSMOS_SMP_BP_VECTOR104].ist =
        __cosmos_ap_tss_status100(index) == 1u ? 6u : 0u;
'@
$s = $s.Replace($anchor, $gate.Replace("`n",$nl) + $anchor)
$backup = $path + '.pre-breakpoint104.bak'
if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { [IO.File]::Copy($path,$backup) }
[IO.File]::WriteAllText($path,$s,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Native opt-in nested #BP exception installed on IST6.'
