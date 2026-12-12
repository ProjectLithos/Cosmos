#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) { $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
$path = Join-Path $Repository 'src\Cosmos.Kernel\Bootstrap\smp.c'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing native SMP source: $path" }
$source = [IO.File]::ReadAllText($path)
$token = '/* COSMOS_AP_TSS100_INTEGRATED */'
if ($source.Contains($token)) { Write-Host '[SMP] Native per-AP TSS/IST integration already present.'; exit 0 }
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$api = @'
/* COSMOS_AP_TSS100_INTEGRATED */
extern void __cosmos_ap_tss_install100(uint32_t cpu);
extern uint32_t __cosmos_ap_tss_status100(uint32_t cpu);
/* Exception IST slots: 1=double fault; 2=NMI; 3=machine check; 4=page fault.
 * The native fatal handler halts on unexpected vectors; no managed exception
 * handling is attempted on APs. */
static void cosmos_ap_apply_ist100(uint32_t cpu)
{
#if defined(__x86_64__)
    if (cpu >= COSMOS_SMP_MAX_CPUS || __cosmos_ap_tss_status100(cpu) != 1u) return;
    s_ap_test_idt[cpu][8u].ist = 1u;
    s_ap_test_idt[cpu][2u].ist = 2u;
    s_ap_test_idt[cpu][18u].ist = 3u;
    s_ap_test_idt[cpu][14u].ist = 4u;
#else
    (void)cpu;
#endif
}
'@
$api = $api.Replace("`n",$nl)
$anchor = '/* Installs a complete IDT but keeps IF clear; the only invoked vector is'
if (-not $source.Contains($anchor) -or -not $source.Contains('static struct cosmos_idt_gate s_ap_test_idt')) { throw 'Native IDT layout changed; refusing TSS integration.' }
$source = $source.Replace($anchor, $api + $nl + $anchor)
# Preflight is before first native AP IDT install and before its later snapshots.
$old = '    _native_enable_simd();' + $nl + '    /* Cosmos native AP bootstrap: provisional per-AP fault-catching IDT.'
$new = '    _native_enable_simd();' + $nl + '    __cosmos_ap_tss_install100(index);' + $nl + '    /* Cosmos native AP bootstrap: provisional per-AP fault-catching IDT.'
if (-not $source.Contains($old)) { throw 'Expected AP bootstrap sequence not found.' }
$source = $source.Replace($old,$new)
# Both native software-IDT and hardware IPI reinstallation need IST indices
# before lidt, so the invariant survives a later diagnostic reconfiguration.
$idtr = '    struct cosmos_ipi_idtr idtr = {'
$hits = @($source.Split([string[]]@($idtr),[StringSplitOptions]::None)).Count-1
if ($hits -ne 2) { throw "Expected exactly two IDT installation sites, found $hits." }
$source = $source.Replace($idtr,'    cosmos_ap_apply_ist100(index);' + $nl + $idtr)
$backup = $path + '.pre-native-tss100.bak'
if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { [IO.File]::Copy($path,$backup) }
[IO.File]::WriteAllText($path,$source,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed per-CPU TSS and four dedicated IST stacks; IF remains unchanged.' -ForegroundColor Green
