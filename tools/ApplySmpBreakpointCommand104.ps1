#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) { $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
$path = Join-Path $Repository 'examples\DevKernel\Commands\SmpCommands.cs'
$s = [IO.File]::ReadAllText($path)
$marker = 'private static void LiveBreakpoint104()'
$registration = 'Name = "smpbplive"'
if ($s.Contains($marker) -and $s.Contains($registration)) { Write-Host '[SMP] smpbplive already installed.'; exit 0 }
if ($s.Contains($marker) -or $s.Contains($registration)) { throw 'Partial smpbplive integration.' }
if (-not $s.Contains('private static void LiveIstTest103()')) { throw 'IST103 shell baseline missing.' }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
$reg = @'
        shell.Register("SMP", new ShellCommand
        {
            Name = "smpbplive",
            Usage = "smpbplive",
            Description = "Opt-in nested breakpoint exception with actual IST6 stack-switch proof",
            Execute = static (context, args) => LiveBreakpoint104(),
        });
'@
$method = @'
    /// <summary>
    /// Opt-in real #BP exception nested inside an AP's F2 handler. This tests
    /// an IST5-to-IST6-to-IST5 round trip, not production fault recovery.
    /// </summary>
    private static void LiveBreakpoint104()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        if (count == 0u || count > 64u || bsp >= count ||
            SmpHardwareDiagnostics.OnlineCount != count)
        {
            Write("[SMP BP LIVE] FAIL incomplete CPU topology.");
            return;
        }
        if (count == 1u)
        {
            Write("[SMP BP LIVE] SKIP no application processors.");
            return;
        }
        ulong[] before = new ulong[(int)count];
        for (uint cpu = 0u; cpu < count; cpu++)
        {
            if (cpu == bsp)
            {
                continue;
            }
            uint apic = SmpHardwareDiagnostics.ApicId(cpu);
            ulong top = SmpGsDiagnostics.BreakpointIstTop104(cpu);
            if (apic >= 256u || top < 16384u ||
                SmpGsDiagnostics.TssStatus(cpu) != 1u ||
                SmpGsDiagnostics.Status(cpu) != 1u ||
                SmpGsDiagnostics.TestIstTop103(cpu) < 16384u)
            {
                Write("[SMP BP LIVE] BLOCKED CPU=" + cpu + " invalid GS/TSS/IST6/APIC.");
                return;
            }
            for (uint other = 0u; other < cpu; other++)
            {
                if (other != bsp && SmpHardwareDiagnostics.ApicId(other) == apic)
                {
                    Write("[SMP BP LIVE] BLOCKED duplicate APIC IDs.");
                    return;
                }
            }
            before[(int)cpu] = SmpGsDiagnostics.BreakpointCount104(apic);
        }
        if (!SmpGsDiagnostics.ArmBreakpointProbe104(true))
        {
            Write("[SMP BP LIVE] BLOCKED native probe arm refused.");
            return;
        }
        bool delivered = false;
        try
        {
            // Every AP receives precisely one opt-in software interrupt.
            delivered = SoftwareInterruptTest();
        }
        finally
        {
            SmpGsDiagnostics.ArmBreakpointProbe104(false);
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
            ulong top = SmpGsDiagnostics.BreakpointIstTop104(cpu);
            ulong rsp = SmpGsDiagnostics.BreakpointRsp104(apic);
            ulong after = SmpGsDiagnostics.BreakpointCount104(apic);
            bool ok = delivered && after == before[(int)cpu] + 1u
                && rsp >= top - 16384u && rsp < top;
            if (ok)
            {
                passed++;
            }
            Write("[SMP BP LIVE] " + (ok ? "PASS" : "FAIL") + " CPU=" + cpu
                + " APIC=" + apic + " exceptions=" + (after - before[(int)cpu])
                + " RSP=0x" + rsp.ToString("X16") + " IST6=0x" + top.ToString("X16"));
        }
        Write("[SMP BP LIVE] " + (passed == expected ? "PASS" : "FAIL")
            + " nested breakpoint IST6 exceptions=" + passed + "/" + expected);
        Write("[SMP BP LIVE] Managed AP execution remains disabled.");
    }

'@
$registerAnchor = '        shell.Register("SMP", new ShellCommand'
$methodAnchor = '    private static void Write(string value)'
if (-not $s.Contains($registerAnchor) -or -not $s.Contains($methodAnchor)) { throw 'SMP shell anchors missing.' }
$s = $s.Replace($registerAnchor, $reg.Replace("`n",$nl)+$nl+$registerAnchor)
$s = $s.Replace($methodAnchor, $method.Replace("`n",$nl)+$methodAnchor)
[IO.File]::WriteAllText($path,$s,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed opt-in smpbplive command.'
