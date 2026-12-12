#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) { $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
$path = Join-Path $Repository 'src\Cosmos.Kernel\Bootstrap\smp.c'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing native SMP source: $path" }
$source = [IO.File]::ReadAllText($path)
$token = '/* COSMOS_IST_LIVE103 */'
if ($source.Contains($token)) {
    if (-not $source.Contains('s_softirq_rsp_by_apic103') -or -not $source.Contains('leaq 40(%rsp)')) {
        throw 'Partial IST103 patch detected; refusing build.'
    }
    Write-Host '[SMP] Live IST5 diagnostic already integrated.'
    exit 0
}
if (-not $source.Contains('/* COSMOS_AP_TSS100_INTEGRATED */') -or
    -not $source.Contains('cosmos_ap_apply_ist100(index);')) {
    throw 'TSS100 / native AP IDT foundation missing; refusing IST103 patch.'
}
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$oldHandler = @'
    "cosmos_smp_softirq_handler:\n"
    "lock incq s_softirq_received(%rip)\n"
    "iretq\n"
'@
$newHandler = @'
    "cosmos_smp_softirq_handler:\n"
    /* Save all registers changed by CPUID; interrupt return frame stays on IST5. */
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
    "ja 9f\n"
    "leaq s_softirq_rsp_by_apic103(%rip), %rax\n"
    "movq %r8, (%rax,%rbx,8)\n"
    "9:\n"
    "lock incq s_softirq_received(%rip)\n"
    "popq %r8\n"
    "popq %rdx\n"
    "popq %rcx\n"
    "popq %rbx\n"
    "popq %rax\n"
    "iretq\n"
'@
$oldHandler = $oldHandler.Replace("`n",$nl)
$newHandler = $newHandler.Replace("`n",$nl)
if (-not $source.Contains($oldHandler)) { throw 'Unexpected F2 handler; IST103 patch refused.' }
$declaration = 'uint64_t s_softirq_received;'
if (-not $source.Contains($declaration)) { throw 'Missing native softirq counter.' }
$source = $source.Replace($declaration, $declaration + $nl +
    '/* COSMOS_IST_LIVE103 */' + $nl +
    'uint64_t s_softirq_rsp_by_apic103[256];' + $nl +
    'uint64_t __cosmos_smp_softirq_rsp103(uint32_t apic)' + $nl +
    '{ return apic < 256u ? __atomic_load_n(&s_softirq_rsp_by_apic103[apic], __ATOMIC_ACQUIRE) : 0u; }')
$source = $source.Replace($oldHandler,$newHandler)
# Both the software-only and hardware IPI IDT installers must preserve IST5.
$old = @'
    cosmos_set_idt_gate(&s_ap_test_idt[index][COSMOS_SMP_SOFT_VECTOR],
                        (uintptr_t)cosmos_smp_softirq_handler, selector);
'@
$old = $old.Replace("`n",$nl)
$new = $old + '    /* F2 is opt-in, with its own stack, never a production exception. */' + $nl +
    '    s_ap_test_idt[index][COSMOS_SMP_SOFT_VECTOR].ist =' + $nl +
    '        __cosmos_ap_tss_status100(index) == 1u ? 5u : 0u;' + $nl
$source = $source.Replace($old,$new)
if (-not $source.Contains('    s_ap_test_idt[index][COSMOS_SMP_SOFT_VECTOR].ist =')) { throw 'IST5 IDT gate update missing.' }
$backup = $path + '.pre-ist-live103.bak'
if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { [IO.File]::Copy($path,$backup) }
[IO.File]::WriteAllText($path,$source,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Native F2 interrupt captures live RSP on an isolated IST5 stack.'
