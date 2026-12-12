#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) { $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
$path = Join-Path $Repository 'examples\DevKernel\Commands\SmpCommands.cs'
$source = [IO.File]::ReadAllText($path)
$marker = 'private static void LiveIstTest103()'
$registration = 'Name = "smpistlive"'
if ($source.Contains($marker) -and $source.Contains($registration)) { Write-Host '[SMP] smpistlive already installed.'; exit 0 }
if ($source.Contains($marker) -or $source.Contains($registration)) { throw 'Partial smpistlive patch; refusing to change source.' }
if (-not $source.Contains('private static void AuditIstIsolation102()')) { throw 'IST102 test missing; install order invalid.' }
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$reg = @'
        shell.Register("SMP", new ShellCommand
        {
            Name = "smpistlive",
            Usage = "smpistlive",
            Description = "Opt-in real INT F2 test on each AP dedicated IST5 exception-test stack",
            Execute = static (context, args) => LiveIstTest103(),
        });
'@
$method = @'
    /// <summary>
    /// A real x86 interrupt stack-switch test. Software INT F2 executes on
    /// each native AP. The handler captures RSP after hardware IST switching;
    /// this method verifies that RSP was inside that AP's dedicated IST5.
    /// No external APIC interrupts or managed secondary threads are enabled.
    /// </summary>
    private static void LiveIstTest103()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        if (count == 0u || count > 64u || bsp >= count ||
            SmpHardwareDiagnostics.OnlineCount != count)
        {
            Write("[SMP IST LIVE] FAIL incomplete processor topology.");
            return;
        }
        if (count == 1u)
        {
            Write("[SMP IST LIVE] SKIP no application processors.");
            return;
        }
        // Fail closed BEFORE issuing any interrupt if the TSS is missing.
        for (uint cpu = 0u; cpu < count; cpu++)
        {
            if (cpu == bsp)
            {
                continue;
            }
            if (SmpGsDiagnostics.TssStatus(cpu) != 1u ||
                SmpGsDiagnostics.TestIstTop103(cpu) < 16384u ||
                SmpHardwareDiagnostics.ApicId(cpu) >= 256u)
            {
                Write("[SMP IST LIVE] BLOCKED CPU=" + cpu + " TSS or APIC indexing unavailable.");
                return;
            }
        }
        // Existing opt-in software interrupt test sends F2 to each AP and
        // requires an incrementing handler counter and completed mailbox.
        if (!SoftwareInterruptTest())
        {
            Write("[SMP IST LIVE] FAIL software interrupt delivery.");
            return;
        }
        uint passed = 0u;
        uint expected = count - 1u;
        for (uint cpu = 0u; cpu < count; cpu++)
        {
            if (cpu == bsp)
            {
                continue;
            }
            uint apic = SmpHardwareDiagnostics.ApicId(cpu);
            ulong top = SmpGsDiagnostics.TestIstTop103(cpu);
            ulong rsp = SmpGsDiagnostics.SoftwareInterruptRsp103(apic);
            bool ok = rsp >= top - 16384u && rsp < top;
            if (ok)
            {
                passed++;
            }
            Write("[SMP IST LIVE] " + (ok ? "PASS" : "FAIL") + " CPU=" + cpu
                + " APIC=" + apic + " captured RSP=0x" + rsp.ToString("X16")
                + " IST5=0x" + top.ToString("X16"));
        }
        Write("[SMP IST LIVE] " + (passed == expected ? "PASS" : "FAIL")
            + " actual interrupt stack switching=" + passed + "/" + expected);
    }

'@
$regAnchor = '        shell.Register("SMP", new ShellCommand'
$methodAnchor = '    private static void Write(string value)'
if (-not $source.Contains($regAnchor) -or -not $source.Contains($methodAnchor)) { throw 'SMP shell layout changed.' }
$source = $source.Replace($regAnchor,$reg.Replace("`n",$nl)+$nl+$regAnchor)
$source = $source.Replace($methodAnchor,$method.Replace("`n",$nl)+$methodAnchor)
[IO.File]::WriteAllText($path,$source,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed opt-in live IST5 switch diagnostic.'
