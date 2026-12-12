#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) { $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
$path = Join-Path $Repository 'src\Cosmos.Kernel\Bootstrap\smp.c'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing native SMP source: $path" }
$source = [IO.File]::ReadAllText($path)
$token = '/* COSMOS_AP_DESCRIPTOR_SNAPSHOT_99 */'
if ($source.Contains($token)) {
    Write-Host '[SMP] AP GDT/TR/native-stack snapshots already installed.' -ForegroundColor Green
    exit 0
}
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$anchor = 'static void cosmos_capture_interrupt_prerequisites(uint32_t index)'
$call = '    cosmos_capture_interrupt_prerequisites(index);'
$guard = '    __atomic_store_n(&s_cpus[index].started, 1u, __ATOMIC_RELEASE);'
if (-not $source.Contains($anchor) -or -not $source.Contains($call) -or -not $source.Contains($guard)) { throw 'Unexpected AP startup; snapshot patch refused.' }
if (@($source.Split([string[]]@($anchor), [StringSplitOptions]::None)).Count -ne 2 -or
    @($source.Split([string[]]@($call), [StringSplitOptions]::None)).Count -ne 2) { throw 'Expected one native AP snapshot site.' }
$block = @'
/* COSMOS_AP_DESCRIPTOR_SNAPSHOT_99 */
/* Read-only AP startup audit. Never loads a GDT, TR, or TSS and never changes IF. */
static uint32_t s_ap_descriptor_snapshot[ COSMOS_SMP_MAX_CPUS ];
static uint64_t s_ap_gdtr_base[ COSMOS_SMP_MAX_CPUS ];
static uint32_t s_ap_gdtr_limit[ COSMOS_SMP_MAX_CPUS ];
static uint32_t s_ap_tr_selector[ COSMOS_SMP_MAX_CPUS ];
static uint64_t s_ap_initial_rsp[ COSMOS_SMP_MAX_CPUS ];
#if defined(__x86_64__)
struct cosmos_ap_gdtr99 { uint16_t limit; uint64_t base; } __attribute__((packed));
#endif
static void cosmos_capture_ap_descriptors99(uint32_t index)
{
    if (index >= COSMOS_SMP_MAX_CPUS) return;
#if defined(__x86_64__)
    struct cosmos_ap_gdtr99 gdtr = { 0u, 0u };
    uint16_t tr = 0u;
    uintptr_t rsp = 0u;
    __asm__ __volatile__("sgdt %0" : "=m"(gdtr));
    __asm__ __volatile__("str %0" : "=r"(tr));
    __asm__ __volatile__("movq %%rsp, %0" : "=r"(rsp));
    __atomic_store_n(&s_ap_gdtr_base[index], gdtr.base, __ATOMIC_RELAXED);
    __atomic_store_n(&s_ap_gdtr_limit[index], (uint32_t)gdtr.limit, __ATOMIC_RELAXED);
    __atomic_store_n(&s_ap_tr_selector[index], (uint32_t)tr, __ATOMIC_RELAXED);
    __atomic_store_n(&s_ap_initial_rsp[index], (uint64_t)rsp, __ATOMIC_RELAXED);
#endif
    __atomic_store_n(&s_ap_descriptor_snapshot[index], 1u, __ATOMIC_RELEASE);
}
uint32_t __cosmos_smp_ap_descriptor_snapshot(uint32_t i)
{ return i < COSMOS_SMP_MAX_CPUS ? __atomic_load_n(&s_ap_descriptor_snapshot[i], __ATOMIC_ACQUIRE) : 0u; }
uint64_t __cosmos_smp_ap_gdtr_base(uint32_t i)
{ return i < COSMOS_SMP_MAX_CPUS && __cosmos_smp_ap_descriptor_snapshot(i) ? __atomic_load_n(&s_ap_gdtr_base[i], __ATOMIC_RELAXED) : 0u; }
uint32_t __cosmos_smp_ap_gdtr_limit(uint32_t i)
{ return i < COSMOS_SMP_MAX_CPUS && __cosmos_smp_ap_descriptor_snapshot(i) ? __atomic_load_n(&s_ap_gdtr_limit[i], __ATOMIC_RELAXED) : 0u; }
uint32_t __cosmos_smp_ap_tr_selector(uint32_t i)
{ return i < COSMOS_SMP_MAX_CPUS && __cosmos_smp_ap_descriptor_snapshot(i) ? __atomic_load_n(&s_ap_tr_selector[i], __ATOMIC_RELAXED) : 0u; }
uint64_t __cosmos_smp_ap_initial_rsp(uint32_t i)
{ return i < COSMOS_SMP_MAX_CPUS && __cosmos_smp_ap_descriptor_snapshot(i) ? __atomic_load_n(&s_ap_initial_rsp[i], __ATOMIC_RELAXED) : 0u; }
'@
$block = $block.Replace("`n", $nl)
$source = $source.Replace($anchor, $block + $nl + $anchor)
$old = $call + $nl + '    __atomic_store_n(&s_cpus[index].observed_lapic_id,'
$new = $call + $nl + '    cosmos_capture_ap_descriptors99(index);' + $nl + '    __atomic_store_n(&s_cpus[index].observed_lapic_id,'
if (-not $source.Contains($old)) { throw 'AP startup sequence unexpected: snapshot was not installed.' }
$source = $source.Replace($old, $new)
$backup = $path + '.pre-descriptor99.bak'
if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { [IO.File]::Copy($path, $backup) }
[IO.File]::WriteAllText($path, $source, [Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed read-only AP GDT/TR/native-stack snapshot (no CPU register changes).' -ForegroundColor Green
