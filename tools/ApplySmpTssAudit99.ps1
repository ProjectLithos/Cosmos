#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) { $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
$path = Join-Path $Repository 'examples\DevKernel\Commands\SmpCommands.cs'
$source = [IO.File]::ReadAllText($path)
if ($source.Contains('private static void AuditNativeTssPrerequisites()') -and $source.Contains('Name = "smptss"')) {
    Write-Host '[SMP] smptss command already installed.'
    exit 0
}
if ($source.Contains('private static void AuditNativeTssPrerequisites()') -or $source.Contains('Name = "smptss"')) { throw 'Partial smptss installation.' }
$registrationAnchor = '        shell.Register("SMP", new ShellCommand'
$methodAnchor = '    private static void Write(string value)'
if (-not $source.Contains($registrationAnchor) -or -not $source.Contains($methodAnchor)) { throw 'Unknown DevKernel shell source.' }
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$registration = @'
        shell.Register("SMP", new ShellCommand
        {
            Name = "smptss",
            Usage = "smptss",
            Description = "Inspect AP GDT, task register and stack prerequisites (read-only)",
            Execute = static (context, args) => AuditNativeTssPrerequisites(),
        });
'@
$method = @'
    /// <summary>
    /// Read-only GDT, task-register and native stack snapshots. No claim of
    /// working TSS, IST, exception stacks or interrupt delivery is made.
    /// </summary>
    private static void AuditNativeTssPrerequisites()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        if (count == 0u || bsp >= count || count > 64u)
        {
            Write("[SMP TSS] FAIL unsupported topology.");
            return;
        }
        uint total = 0u;
        uint snapshots = 0u;
        uint withTaskRegister = 0u;
        for (uint cpu = 0u; cpu < count; cpu++)
        {
            if (cpu == bsp)
            {
                continue;
            }
            ulong baseAddress = SmpGsDiagnostics.GdtBase(cpu);
            uint limit = SmpGsDiagnostics.GdtLimit(cpu);
            uint taskRegister = SmpGsDiagnostics.TaskRegister(cpu);
            ulong stackPointer = SmpGsDiagnostics.InitialStackPointer(cpu);
            bool snapshot = SmpGsDiagnostics.HasDescriptorSnapshot(cpu);
            bool gdt = snapshot && baseAddress != 0u && limit >= 7u;
            bool stack = snapshot && stackPointer != 0u;
            bool trLoaded = snapshot && (taskRegister & 0xfff8u) != 0u;
            bool ready = SmpHardwareDiagnostics.HasStarted(cpu) && gdt && stack;
            total++;
            if (ready)
            {
                snapshots++;
            }
            if (trLoaded)
            {
                withTaskRegister++;
            }
            Write("[SMP TSS] " + (ready ? "PASS" : "FAIL") + " snapshot CPU=" + cpu
                + " GDT=0x" + baseAddress.ToString("X16") + " limit=" + limit
                + " TR=0x" + taskRegister.ToString("X4")
                + " RSP=0x" + stackPointer.ToString("X16")
                + " TR-loaded=" + trLoaded);
        }
        if (total == 0u)
        {
            Write("[SMP TSS] SKIP single-CPU guest: no secondary CPU.");
            return;
        }
        bool all = snapshots == total && SmpHardwareDiagnostics.OnlineCount == count;
        Write("[SMP TSS] " + (all ? "PASS" : "FAIL")
            + " native descriptor/stack snapshots=" + snapshots + "/" + total);
        Write("[SMP TSS] Task register selectors loaded=" + withTaskRegister + "/" + total
            + "; valid TSS descriptors and IST stacks NOT verified.");
        Write("[SMP TSS] Managed AP execution remains DISABLED.");
    }

'@
$registration = $registration.Replace("`n", $nl)
$method = $method.Replace("`n", $nl)
$source = $source.Replace($registrationAnchor, $registration + $nl + $registrationAnchor)
$source = $source.Replace($methodAnchor, $method + $methodAnchor)
[IO.File]::WriteAllText($path, $source, [Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed smptss read-only audit.'
