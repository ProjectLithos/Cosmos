#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) {
    $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}
$path = Join-Path $Repository 'examples\DevKernel\Commands\SmpCommands.cs'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing SMP source: $path" }
$source = [IO.File]::ReadAllText($path)
$marker = 'SMP PREREQ v96'
if ($source.Contains($marker)) {
    Write-Host '[SMP] smpprereq v96 already installed.' -ForegroundColor Green
    exit 0
}
$startToken = '    /// <summary>'
$methodToken = '    private static void AuditNativeCpuPrerequisites()'
$endToken = '    private static void Write(string value)'
$methodIndex = $source.IndexOf($methodToken, [StringComparison]::Ordinal)
$endIndex = $source.IndexOf($endToken, [StringComparison]::Ordinal)
if ($methodIndex -lt 0 -or $endIndex -le $methodIndex -or
    -not $source.Contains('Name = "smpprereq"')) {
    throw 'Existing smpprereq v95 layout not present; refusing uncertain replacement.'
}
# Locate the documentation attached to v95 and leave other methods untouched.
$headerIndex = $source.LastIndexOf($startToken, $methodIndex, [StringComparison]::Ordinal)
if ($headerIndex -lt 0 -or ($methodIndex - $headerIndex) -gt 600) {
    throw 'Cannot locate smpprereq documentation header safely.'
}
$old = $source.Substring($headerIndex, $endIndex - $headerIndex)
if (-not $old.Contains('bool idtr = snapshot && idtrBase != 0u && idtrLimit != 0u;') -or
    -not $old.Contains('[SMP PREREQ]')) {
    throw 'Existing smpprereq method differs from v95; refusing uncertain replacement.'
}
$replacement = @'
    /// <summary>
    /// SMP PREREQ v96: separate the already-working native AP baseline from
    /// IDT readiness. We NEVER accept an absent IDT as interrupt-ready.
    /// This audit is read-only: no IDT installs, IF changes or AP managed entry.
    /// </summary>
    private static void AuditNativeCpuPrerequisites()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        uint online = SmpHardwareDiagnostics.OnlineCount;
        if (count == 0u || bsp >= count)
        {
            Write("[SMP PREREQ] FAIL invalid CPU topology.");
            return;
        }

        uint tested = 0u;
        uint nativePassed = 0u;
        uint idtPresent = 0u;
        for (uint cpu = 0u; cpu < count; cpu++)
        {
            if (cpu == bsp)
            {
                continue;
            }

            // The native Limine record order may differ from BSP-first logical IDs.
            uint logical = cpu < bsp ? cpu + 1u : cpu;
            bool started = SmpHardwareDiagnostics.HasStarted(cpu);
            bool identity = SmpHardwareDiagnostics.ApicId(cpu)
                == SmpHardwareDiagnostics.ObservedApicId(cpu);
            bool gs = SmpGsDiagnostics.Status(logical) == 1u;
            bool snapshot = SmpHardwareDiagnostics.HasInterruptSnapshot(cpu);
            bool apic = SmpHardwareDiagnostics.SupportsLocalApic(cpu);
            bool irqDisabled = snapshot && !SmpHardwareDiagnostics.InterruptFlagAtStartup(cpu);
            ulong idtrBase = SmpHardwareDiagnostics.InterruptTableBase(cpu);
            uint idtrLimit = SmpHardwareDiagnostics.InterruptTableLimit(cpu);
            bool idt = snapshot && idtrBase != 0u && idtrLimit != 0u;

            bool nativeOk = started && identity && gs && snapshot && apic && irqDisabled;
            tested++;
            if (nativeOk)
            {
                nativePassed++;
            }
            if (idt)
            {
                idtPresent++;
            }

            Write("[SMP PREREQ] " + (nativeOk ? "PASS" : "FAIL")
                + " native CPU=" + cpu + " logical=" + logical
                + " online=" + started + " identity=" + identity
                + " GS=" + gs + " LAPIC=" + apic
                + " snapshot=" + snapshot + " IF-disabled=" + irqDisabled);
            Write("[SMP PREREQ] " + (idt ? "PRESENT" : "BLOCKED")
                + " IDTR CPU=" + cpu
                + " base=0x" + idtrBase.ToString("X16")
                + " limit=" + idtrLimit
                + " (presence alone does NOT prove AP-local IDT safety)");
        }

        if (tested == 0u)
        {
            Write("[SMP PREREQ] SKIP no APs discovered (single-CPU configuration).");
        }
        else
        {
            bool nativeAll = nativePassed == tested && online == count;
            Write("[SMP PREREQ] " + (nativeAll ? "PASS" : "FAIL")
                + " native baseline=" + nativePassed + "/" + tested);
            Write("[SMP PREREQ] " + (idtPresent == tested ? "PRESENT" : "BLOCKED")
                + " IDTR snapshots=" + idtPresent + "/" + tested
                + "; independent AP-local IDT/TSS NOT VERIFIED.");
        }
        Write("[SMP PREREQ] Managed AP execution remains DISABLED; interrupt"
            + " handling, exception stacks, scheduler and GC remain unverified.");
    }
'@
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$replacement = $replacement.Replace("`n", $nl)
$updated = $source.Substring(0, $headerIndex) + $replacement + $source.Substring($endIndex)
[IO.File]::WriteAllText($path, $updated, [Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Upgraded smpprereq to separate native baseline from missing IDT.' -ForegroundColor Green
