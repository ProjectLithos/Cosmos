#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) {
    $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}
$path = Join-Path $Repository 'examples\DevKernel\Commands\SmpCommands.cs'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing SMP shell source: $path" }
$source = [IO.File]::ReadAllText($path)
$name = 'Name = "smpprereq"'
$methodName = 'private static void AuditNativeCpuPrerequisites()'
if ($source.Contains($name) -and $source.Contains($methodName)) {
    Write-Host '[SMP] smpprereq already installed.' -ForegroundColor Green
    exit 0
}
if ($source.Contains($name) -or $source.Contains($methodName)) {
    throw 'Partially installed smpprereq; refusing uncertain edit.'
}
$anchor = '        shell.Register("SMP", new ShellCommand'
$methodAnchor = '    private static void Write(string value)'
if (-not $source.Contains($anchor) -or -not $source.Contains($methodAnchor) -or
    -not $source.Contains('private static void VerifyGsBinding()')) {
    throw 'Expected SMP command layout/GS prerequisite missing; refusing to patch.'
}
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$registration = @'
        shell.Register("SMP", new ShellCommand
        {
            Name = "smpprereq",
            Usage = "smpprereq",
            Description = "Audit native AP GS and interrupt snapshots without enabling IRQs",
            Execute = static (context, args) => AuditNativeCpuPrerequisites(),
        });
'@
$method = @'
    /// <summary>
    /// Read-only per-CPU hand-off prerequisites. A PASS does not authorise
    /// managed AP execution, install an AP-local IDT or enable any IRQ.
    /// </summary>
    private static void AuditNativeCpuPrerequisites()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        uint online = SmpHardwareDiagnostics.OnlineCount;
        if (count == 0u || bsp >= count)
        {
            Write("[SMP PREREQ] FAIL invalid discovered CPU topology.");
            return;
        }
        uint tested = 0u;
        uint passed = 0u;
        for (uint cpu = 0u; cpu < count; cpu++)
        {
            if (cpu == bsp)
            {
                continue;
            }
            // GS block IDs are BSP-first; native Limine CPU records are not.
            uint logical = cpu < bsp ? cpu + 1u : cpu;
            bool started = SmpHardwareDiagnostics.HasStarted(cpu);
            bool identity = SmpHardwareDiagnostics.ApicId(cpu) == SmpHardwareDiagnostics.ObservedApicId(cpu);
            bool gs = SmpGsDiagnostics.Status(logical) == 1u;
            bool snapshot = SmpHardwareDiagnostics.HasInterruptSnapshot(cpu);
            bool apic = SmpHardwareDiagnostics.SupportsLocalApic(cpu);
            ulong idtrBase = SmpHardwareDiagnostics.InterruptTableBase(cpu);
            uint idtrLimit = SmpHardwareDiagnostics.InterruptTableLimit(cpu);
            bool idtr = snapshot && idtrBase != 0u && idtrLimit != 0u;
            bool irqDisabled = !SmpHardwareDiagnostics.InterruptFlagAtStartup(cpu);
            bool ok = started && identity && gs && apic && idtr && irqDisabled;
            tested++;
            if (ok)
            {
                passed++;
            }
            Write("[SMP PREREQ] " + (ok ? "PASS" : "FAIL")
                + " CPU=" + cpu + " logical=" + logical
                + " online=" + started + " identity=" + identity
                + " GS=" + gs + " LAPIC=" + apic
                + " IDTR=" + idtr + " IF-disabled=" + irqDisabled);
        }
        if (tested == 0u)
        {
            Write("[SMP PREREQ] SKIP: single detected CPU, no application processor.");
        }
        else
        {
            bool all = passed == tested && online == count;
            Write("[SMP PREREQ] " + (all ? "PASS" : "FAIL")
                + " native snapshots=" + passed + "/" + tested
                + "; managed AP execution DISABLED.");
        }
        Write("[SMP PREREQ] This checks snapshots only; AP-local IDT/TSS,"
            + " interrupt delivery, scheduler and GC rendezvous are NOT verified.");
    }

'@
$updated = $source.Replace($anchor, $registration.TrimEnd().Replace("`n", $nl) + $nl + $anchor)
$updated = $updated.Replace($methodAnchor, $method.Replace("`n", $nl) + $methodAnchor)
if ($updated -ceq $source) { throw 'smpprereq patch produced no change.' }
# Preserve source: only the intended command method and registration are inserted.
[IO.File]::WriteAllText($path, $updated, [Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Added smpprereq read-only native CPU prerequisites command.' -ForegroundColor Green
