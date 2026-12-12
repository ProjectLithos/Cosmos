#Requires -Version 5.1
# Install an additive, read-only cross-processor TSS/IST isolation audit.
# Source patch is idempotent because MSBuild may compile multiple architectures.
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) {
    $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}
$path = Join-Path $Repository 'examples\DevKernel\Commands\SmpCommands.cs'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "SMP command source missing: $path" }
$source = [IO.File]::ReadAllText($path)
$marker = 'private static void AuditIstIsolation102()'
$registration = 'Name = "smpistverify"'
if ($source.Contains($marker) -and $source.Contains($registration)) {
    Write-Host '[SMP] smpistverify already integrated.'
    exit 0
}
if ($source.Contains($marker) -or $source.Contains($registration)) { throw 'Partial SMP IST verification integration; source unchanged.' }
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$reg = @'
        shell.Register("SMP", new ShellCommand
        {
            Name = "smpistverify",
            Usage = "smpistverify",
            Description = "Audit all native AP TSS, distinct GDTs and disjoint IST stack ranges",
            Execute = static (context, args) => AuditIstIsolation102(),
        });
'@
$method = @'
    /// <summary>
    /// Cross-AP TSS/IST isolation audit. This is read-only; it validates
    /// snapshots but does not trigger faults or enable managed AP execution.
    /// </summary>
    private static void AuditIstIsolation102()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint online = SmpHardwareDiagnostics.OnlineCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        if (count == 0u || count > 64u || bsp >= count || online != count)
        {
            Write("[SMP IST VERIFY] FAIL invalid or incomplete native topology.");
            return;
        }
        if (count == 1u)
        {
            Write("[SMP IST VERIFY] SKIP: one CPU; no application processors to audit.");
            return;
        }

        const ulong StackSize = 16384u;
        ulong[] stackTops = new ulong[(int)(count * 4u)];
        uint passed = 0u;
        uint checkedCpus = 0u;
        for (uint cpu = 0u; cpu < count; cpu++)
        {
            if (cpu == bsp)
            {
                continue;
            }
            checkedCpus++;
            uint state = SmpGsDiagnostics.TssStatus(cpu);
            uint selector = SmpGsDiagnostics.TssSelector(cpu);
            ulong gdt = SmpGsDiagnostics.TssGdtBase(cpu);
            ulong idt = SmpHardwareDiagnostics.InterruptTableBase(cpu);
            uint limit = SmpHardwareDiagnostics.InterruptTableLimit(cpu);
            bool valid = state == 1u && SmpGsDiagnostics.Status(cpu) == 1u
                && SmpHardwareDiagnostics.HasStarted(cpu)
                && SmpHardwareDiagnostics.ObservedApicId(cpu) == SmpHardwareDiagnostics.ApicId(cpu)
                && selector >= 8u && (selector & 7u) == 0u
                && gdt != 0u && idt != 0u && limit == 4095u
                && !SmpHardwareDiagnostics.InterruptFlagAtStartup(cpu);

            for (uint previous = 0u; previous < cpu; previous++)
            {
                if (previous != bsp && gdt == SmpGsDiagnostics.TssGdtBase(previous))
                {
                    valid = false;
                }
            }
            for (uint slot = 0u; slot < 4u; slot++)
            {
                ulong top = SmpGsDiagnostics.IstStackTop(cpu, slot);
                stackTops[(int)(cpu * 4u + slot)] = top;
                if (top < StackSize || (top & 15u) != 0u)
                {
                    valid = false;
                    continue;
                }
                // Enforce non-overlap across ALL four ISTs on ALL APs.
                // The source declares 16KiB per stack, ending at 'top'.
                for (uint earlierCpu = 0u; earlierCpu <= cpu; earlierCpu++)
                {
                    if (earlierCpu == bsp)
                    {
                        continue;
                    }
                    uint earlierSlots = earlierCpu == cpu ? slot : 4u;
                    for (uint earlierSlot = 0u; earlierSlot < earlierSlots; earlierSlot++)
                    {
                        ulong earlierTop = stackTops[(int)(earlierCpu * 4u + earlierSlot)];
                        if (earlierTop < StackSize)
                        {
                            valid = false;
                            continue;
                        }
                        // Two half-open 16KiB ranges overlap iff each end
                        // exceeds the other's start. Subtract only after the
                        // preceding lower-bound checks to avoid underflow.
                        if (top > earlierTop - StackSize && earlierTop > top - StackSize)
                        {
                            valid = false;
                        }
                    }
                }
            }
            if (valid)
            {
                passed++;
            }
            Write("[SMP IST VERIFY] " + (valid ? "PASS" : "FAIL") + " CPU=" + cpu
                + " TSS=" + state + " TR=0x" + selector.ToString("X4")
                + " GDT=0x" + gdt.ToString("X16")
                + " IDT=0x" + idt.ToString("X16") + " limit=" + limit);
        }
        Write("[SMP IST VERIFY] " + (passed == checkedCpus ? "PASS" : "FAIL")
            + " disjoint TSS/GDT/IST snapshots=" + passed + "/" + checkedCpus);
        Write("[SMP IST VERIFY] This does not verify live exception stack switching or managed GC.");
    }

'@
$anchor='    private static void Write(string value)'
$registerAnchor='        shell.Register("SMP", new ShellCommand'
if (-not $source.Contains($anchor) -or -not $source.Contains($registerAnchor) -or
    -not $source.Contains('private static void AuditInstalledTss100()')) {
    throw 'Expected v0.0.100 SMP command baseline missing; refusing patch.'
}
$source=$source.Replace($registerAnchor, $reg.Replace("`n",$nl)+$nl+$registerAnchor)
$source=$source.Replace($anchor, $method.Replace("`n",$nl)+$anchor)
[IO.File]::WriteAllText($path,$source,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed cross-AP TSS/GDT/IST isolation audit command.'
