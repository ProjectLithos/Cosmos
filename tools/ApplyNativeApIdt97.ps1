#Requires -Version 5.1
# Install the existing, bounded AP-local IDT during native AP startup.
# Preserve the complete existing SMP implementation. Do not enable IF or
# claim a TSS, IST or production-ready exception dispatcher.
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) {
    $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}
$path = Join-Path $Repository 'src\Cosmos.Kernel\Bootstrap\smp.c'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
    throw "Native SMP file missing: $path"
}
$source = [IO.File]::ReadAllText($path)
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$old = '    _native_enable_simd();' + $nl + '    cosmos_capture_interrupt_prerequisites(index);'
$new = '    _native_enable_simd();' + $nl +
    '    /* Cosmos native AP bootstrap: provisional per-AP fault-catching IDT.' + $nl +
    '     * IF stays disabled. No TSS/IST, managed AP or external IRQs. */' + $nl +
    '#if defined(__x86_64__)' + $nl +
    '    cosmos_arm_ap_software_interrupt(index);' + $nl +
    '#endif' + $nl +
    '    cosmos_capture_interrupt_prerequisites(index);'
# Do not tie the already-installed check to adjacency: subsequent milestones
# insert TSS/GDT initialization between SIMD setup and the IDT installation.
# The same source is visited once for x64 and again for ARM64 staging.
$entry = 'static void cosmos_smp_ap_entry(struct limine_smp_cpu *cpu)'
$start = $source.IndexOf($entry, [StringComparison]::Ordinal)
$end = $source.IndexOf('void __cosmos_smp_start(void)', [Math]::Max(0, $start), [StringComparison]::Ordinal)
if ($start -lt 0 -or $end -le $start) {
    throw 'Unable to locate native AP entry and startup boundaries; refusing uncertain SMP patch.'
}
$ap = $source.Substring($start, $end - $start)
$simd = $ap.IndexOf('    _native_enable_simd();', [StringComparison]::Ordinal)
$idt = $ap.IndexOf('    cosmos_arm_ap_software_interrupt(index);', [StringComparison]::Ordinal)
$snapshot = $ap.IndexOf('    cosmos_capture_interrupt_prerequisites(index);', [StringComparison]::Ordinal)
if ($idt -ge 0) {
    # The IDT must be initialized AFTER SIMD and BEFORE the first interrupt
    # snapshot. Do not count the optional worker-loop reconfiguration as proof.
    if ($simd -lt 0 -or $snapshot -lt 0 -or $idt -le $simd -or $idt -ge $snapshot -or
        -not $ap.Contains('/* Cosmos native AP bootstrap: provisional per-AP fault-catching IDT.') -or
        -not $source.Contains('static void cosmos_arm_ap_software_interrupt(uint32_t index)') -or
        -not $source.Contains('cosmos_smp_ipi_fatal_handler')) {
        throw 'Native AP IDT call is present but its bootstrap ordering/prerequisites are unsafe.'
    }
    Write-Host '[SMP] Provisional AP-local IDT already installed at native startup (TSS-compatible layout).' -ForegroundColor Green
    exit 0
}
if (-not $source.Contains($old)) {
    throw 'Unexpected native AP entry layout; refusing uncertain SMP patch.'
}
if (-not $source.Contains('static void cosmos_arm_ap_software_interrupt(uint32_t index)') -or
    -not $source.Contains('cosmos_smp_ipi_fatal_handler') -or
    -not $source.Contains('"cli; lidt %0"') -or
    -not $source.Contains('static void cosmos_smp_ap_entry(struct limine_smp_cpu *cpu)')) {
    throw 'AP-local IDT prerequisites changed; refusing unsafe patch.'
}
$replaced = $source.Replace($old, $new)
if ($replaced -ceq $source) { throw 'Failed to integrate native AP-local IDT.' }
# Only modify one startup call site: anything unexpected fails before writing.
if (($source.Split([string[]]@($old), [StringSplitOptions]::None)).Length -ne 2) {
    throw 'Expected exactly one native AP startup site; refusing patch.'
}
$backup = $path + '.pre-native-idt97.bak'
if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) {
    [IO.File]::Copy($path, $backup)
}
[IO.File]::WriteAllText($path, $replaced, [Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed provisional AP-local IDT before native startup snapshot; IF remains disabled.' -ForegroundColor Green
