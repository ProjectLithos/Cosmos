#Requires -Version 5.1
# Read-only AP-local IDT ownership/layout verification (v0.0.98).
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) {
    $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}
$path = Join-Path $Repository 'examples\DevKernel\Commands\SmpCommands.cs'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing SMP commands source: $path" }
$source = [IO.File]::ReadAllText($path)
$registrationMarker = 'Name = "smpidt"'
$methodMarker = 'private static void AuditNativeApIdt()'
if ($source.Contains($registrationMarker) -and $source.Contains($methodMarker)) {
    Write-Host '[SMP] smpidt diagnostic already installed.' -ForegroundColor Green
    exit 0
}
if ($source.Contains($registrationMarker) -or $source.Contains($methodMarker)) {
    throw 'Partial smpidt installation detected. Refusing an uncertain edit.'
}
$anchor = '        shell.Register("SMP", new ShellCommand'
$methodAnchor = '    private static void Write(string value)'
if (-not $source.Contains($anchor) -or -not $source.Contains($methodAnchor) -or
    -not $source.Contains('private static void AuditNativeCpuPrerequisites()') -or
    -not $source.Contains('private static void VerifyGsBinding()')) {
    throw 'Unexpected SMP shell layout or missing prerequisites.'
}
if (($source.Split([string[]]@($methodAnchor), [StringSplitOptions]::None)).Length -ne 2) {
    throw 'Unexpected duplicate method insertion points.'
}
$registration = @'
        shell.Register("SMP", new ShellCommand
        {
            Name = "smpidt",
            Usage = "smpidt",
            Description = "Read-only AP-local IDT ownership and layout audit (not exception delivery)",
            Execute = static (context, args) => AuditNativeApIdt(),
        });
'@
$method = @'
    /// <summary>
    /// Audit each native AP's startup IDTR snapshot, including distinct ownership
    /// and the expected full 256-entry x64 descriptor-table footprint.
    /// Presence and separation do not prove valid gates, TSS/IST or exception delivery.
    /// Never changes IF, IDTR or any AP's execution state.
    /// </summary>
    private static void AuditNativeApIdt()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        if (count == 0u || bsp >= count || count > 64u)
        {
            Write("[SMP IDT] FAIL invalid or unsupported CPU topology.");
            return;
        }

        ulong[] bases = new ulong[(int)count];
        uint[] limits = new uint[(int)count];
        for (uint cpu = 0u; cpu < count; cpu++)
        {
            // Read only. Do not inspect memory at IDTR.base, because one bad
            // snapshot must never trigger a page fault from the diagnostic.
            bases[(int)cpu] = SmpHardwareDiagnostics.InterruptTableBase(cpu);
            limits[(int)cpu] = SmpHardwareDiagnostics.InterruptTableLimit(cpu);
        }

        uint total = 0u;
        uint passed = 0u;
        for (uint cpu = 0u; cpu < count; cpu++)
        {
            if (cpu == bsp)
            {
                continue;
            }
            uint logical = cpu < bsp ? cpu + 1u : cpu;
            bool online = SmpHardwareDiagnostics.HasStarted(cpu);
            bool identity = SmpHardwareDiagnostics.ApicId(cpu) == SmpHardwareDiagnostics.ObservedApicId(cpu);
            bool gs = SmpGsDiagnostics.Status(logical) == 1u;
            bool snapshot = SmpHardwareDiagnostics.HasInterruptSnapshot(cpu);
            bool disabled = snapshot && !SmpHardwareDiagnostics.InterruptFlagAtStartup(cpu);
            ulong address = bases[(int)cpu];
            uint limit = limits[(int)cpu];
            // 256 x 16-byte x86-64 IDT gates, limit is size minus one.
            bool layout = address != 0u && limit == 4095u && (address & 15u) == 0u;
            bool separate = address != 0u;
            for (uint other = 0u; other < count; other++)
            {
                if (other != cpu && other != bsp && bases[(int)other] == address)
                {
                    separate = false;
                }
            }
            bool ok = online && identity && gs && disabled && layout && separate;
            total++;
            if (ok)
            {
                passed++;
            }
            Write("[SMP IDT] " + (ok ? "PASS" : "FAIL") + " CPU=" + cpu
                + " logical=" + logical + " GS=" + gs + " identity=" + identity
                + " IF-disabled=" + disabled + " unique=" + separate
                + " layout=" + layout + " base=0x" + address.ToString("X16")
                + " limit=" + limit);
        }
        if (total == 0u)
        {
            Write("[SMP IDT] SKIP single-CPU configuration; no AP-local IDT to check.");
            return;
        }
        bool all = passed == total && SmpHardwareDiagnostics.OnlineCount == count;
        Write("[SMP IDT] " + (all ? "PASS" : "FAIL") + " AP-local IDT snapshots="
            + passed + "/" + total);
        Write("[SMP IDT] TSS/IST, exception delivery, handler correctness and managed APs remain UNVERIFIED/DISABLED.");
    }

'@
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$registration = $registration.TrimEnd().Replace("`n", $nl)
$method = $method.Replace("`n", $nl)
$updated = $source.Replace($anchor, $registration + $nl + $anchor)
$updated = $updated.Replace($methodAnchor, $method + $methodAnchor)
if ($updated -ceq $source) { throw 'smpidt integration made no change.' }
[IO.File]::WriteAllText($path, $updated, [Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Added read-only AP-local IDT ownership/layout audit.' -ForegroundColor Green
