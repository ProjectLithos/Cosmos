#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) { $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
$path = Join-Path $Repository 'examples\DevKernel\Commands\SmpCommands.cs'
$s = [IO.File]::ReadAllText($path)
$marker = 'private static void ExceptionFrame105()'
$registration = 'Name = "smpframe"'
if ($s.Contains($marker) -and $s.Contains($registration)) { Write-Host '[SMP] smpframe already installed.'; exit 0 }
if ($s.Contains($marker) -or $s.Contains($registration)) { throw 'Incomplete smpframe105 patch.' }
if (-not $s.Contains('private static void LiveBreakpoint104()')) { throw 'Missing smpbplive prerequisite.' }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
$reg = @'
        shell.Register("SMP", new ShellCommand
        {
            Name = "smpframe",
            Usage = "smpframe",
            Description = "Opt-in capture and verify the actual native AP breakpoint exception return frame",
            Execute = static (context, args) => ExceptionFrame105(),
        });
'@
$method = @'
    /// <summary>
    /// Exercises the proven nested #BP IST6 path and validates its CPU-saved
    /// return context. This is a native snapshot test, not managed exception handling.
    /// </summary>
    private static void ExceptionFrame105()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        if (count == 0u || count > 64u || bsp >= count ||
            SmpHardwareDiagnostics.OnlineCount != count)
        {
            Write("[SMP FRAME] FAIL incomplete CPU topology.");
            return;
        }
        if (count == 1u)
        {
            Write("[SMP FRAME] SKIP no secondary processors.");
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
            if (apic >= 256u || SmpGsDiagnostics.TssStatus(cpu) != 1u ||
                SmpGsDiagnostics.Status(cpu) != 1u ||
                SmpGsDiagnostics.BreakpointIstTop104(cpu) < 16384u ||
                SmpGsDiagnostics.TestIstTop103(cpu) < 16384u)
            {
                Write("[SMP FRAME] BLOCKED CPU=" + cpu + " missing GS/TSS/IST/APIC prerequisites.");
                return;
            }
            for (uint other = 0u; other < cpu; other++)
            {
                if (other != bsp && SmpHardwareDiagnostics.ApicId(other) == apic)
                {
                    Write("[SMP FRAME] BLOCKED duplicate APIC ID.");
                    return;
                }
            }
            before[(int)cpu] = SmpGsDiagnostics.BreakpointCount104(apic);
        }
        if (!SmpGsDiagnostics.ArmBreakpointProbe104(true))
        {
            Write("[SMP FRAME] BLOCKED breakpoint probe refused.");
            return;
        }
        bool delivered;
        try
        {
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
            ulong rip = SmpGsDiagnostics.BreakpointFrameRip105(apic);
            ulong cs = SmpGsDiagnostics.BreakpointFrameCs105(apic);
            ulong flags = SmpGsDiagnostics.BreakpointFrameFlags105(apic);
            ulong previousRsp = SmpGsDiagnostics.BreakpointFramePreviousRsp105(apic);
            ulong ist5 = SmpGsDiagnostics.TestIstTop103(cpu);
            ulong ist6 = SmpGsDiagnostics.BreakpointIstTop104(cpu);
            ulong activeRsp = SmpGsDiagnostics.BreakpointRsp104(apic);
            ulong after = SmpGsDiagnostics.BreakpointCount104(apic);
            bool ok = delivered && after == before[(int)cpu] + 1u &&
                rip != 0u && (cs & 3u) == 0u && cs != 0u &&
                (flags & 2u) == 2u && (flags & 0x200u) == 0u &&
                previousRsp >= ist5 - 16384u && previousRsp < ist5 &&
                activeRsp >= ist6 - 16384u && activeRsp < ist6;
            if (ok)
            {
                passed++;
            }
            Write("[SMP FRAME] " + (ok ? "PASS" : "FAIL") + " CPU=" + cpu +
                " APIC=" + apic + " RIP=0x" + rip.ToString("X16") +
                " CS=0x" + cs.ToString("X4") + " RFLAGS=0x" + flags.ToString("X16") +
                " oldRSP=0x" + previousRsp.ToString("X16"));
        }
        Write("[SMP FRAME] " + (passed == expected ? "PASS" : "FAIL") +
            " native exception frames=" + passed + "/" + expected);
        Write("[SMP FRAME] Managed AP execution remains disabled.");
    }

'@
$regAnchor = '        shell.Register("SMP", new ShellCommand'
$methodAnchor = '    private static void Write(string value)'
if (-not $s.Contains($regAnchor) -or -not $s.Contains($methodAnchor)) { throw 'SMP shell registration anchors missing.' }
$s = $s.Replace($regAnchor,$reg.Replace("`n",$nl) + $nl + $regAnchor)
$s = $s.Replace($methodAnchor,$method.Replace("`n",$nl) + $methodAnchor)
[IO.File]::WriteAllText($path,$s,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed smpframe native exception-context test.'
