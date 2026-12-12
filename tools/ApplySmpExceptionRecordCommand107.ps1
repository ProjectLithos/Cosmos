#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository))
{
    $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}
$path = Join-Path $Repository 'examples\DevKernel\Commands\SmpCommands.cs'
$s = [IO.File]::ReadAllText($path)
$methodMarker = '    private static void ExceptionRecord107()'
$registration = 'Name = "smpdispatch"'
if ($s.Contains($methodMarker) -and $s.Contains($registration))
{
    Write-Host '[SMP] smpdispatch diagnostic already installed.'
    exit 0
}
if ($s.Contains($methodMarker) -or $s.Contains($registration)) { throw 'Partial smpdispatch107 installation.' }
if (-not $s.Contains('private static void ExceptionFrame105()')) { throw 'Missing smpframe105 prerequisite.' }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
$reg = @'
        shell.Register("SMP", new ShellCommand
        {
            Name = "smpdispatch",
            Usage = "smpdispatch",
            Description = "Verify normalized vector/error-code records from real AP breakpoint exceptions",
            Execute = static (context, args) => ExceptionRecord107(),
        });
'@
$method = @'
    /// <summary>
    /// Tests the first normalized native exception record, vector #BP (3).
    /// #BP has no processor-pushed error code: zero is synthesized by the
    /// native handler. Does not claim page-fault or fatal fault recovery.
    /// </summary>
    private static void ExceptionRecord107()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        if (count == 0u || count > 64u || bsp >= count ||
            SmpHardwareDiagnostics.OnlineCount != count)
        {
            Write("[SMP DISPATCH] FAIL incomplete CPU topology.");
            return;
        }
        if (count == 1u)
        {
            Write("[SMP DISPATCH] SKIP no secondary processors.");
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
                Write("[SMP DISPATCH] BLOCKED CPU=" + cpu + " missing prerequisites.");
                return;
            }
            for (uint other = 0u; other < cpu; other++)
            {
                if (other != bsp && SmpHardwareDiagnostics.ApicId(other) == apic)
                {
                    Write("[SMP DISPATCH] BLOCKED duplicate APIC ID.");
                    return;
                }
            }
            before[(int)cpu] = SmpGsDiagnostics.BreakpointCount104(apic);
        }
        if (!SmpGsDiagnostics.ArmBreakpointProbe104(true))
        {
            Write("[SMP DISPATCH] BLOCKED native breakpoint probe refused.");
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
            ulong vector = SmpGsDiagnostics.BreakpointVector107(apic);
            ulong error = SmpGsDiagnostics.BreakpointError107(apic);
            ulong rip = SmpGsDiagnostics.BreakpointFrameRip105(apic);
            ulong cs = SmpGsDiagnostics.BreakpointFrameCs105(apic);
            ulong flags = SmpGsDiagnostics.BreakpointFrameFlags105(apic);
            ulong oldRsp = SmpGsDiagnostics.BreakpointFramePreviousRsp105(apic);
            ulong ist5 = SmpGsDiagnostics.TestIstTop103(cpu);
            ulong ist6 = SmpGsDiagnostics.BreakpointIstTop104(cpu);
            ulong activeRsp = SmpGsDiagnostics.BreakpointRsp104(apic);
            ulong after = SmpGsDiagnostics.BreakpointCount104(apic);
            bool ok = delivered && after == before[(int)cpu] + 1u &&
                vector == 3u && error == 0u &&
                rip != 0u && cs != 0u && (cs & 3u) == 0u &&
                (flags & 2u) == 2u && (flags & 0x200u) == 0u &&
                oldRsp >= ist5 - 16384u && oldRsp < ist5 &&
                activeRsp >= ist6 - 16384u && activeRsp < ist6;
            if (ok)
            {
                passed++;
            }
            Write("[SMP DISPATCH] " + (ok ? "PASS" : "FAIL") + " CPU=" + cpu +
                " APIC=" + apic + " vector=" + vector + " error=" + error +
                " RIP=0x" + rip.ToString("X16"));
        }
        Write("[SMP DISPATCH] " + (passed == expected ? "PASS" : "FAIL") +
            " native #BP exception records=" + passed + "/" + expected);
        Write("[SMP DISPATCH] Other exception vectors are not routed; managed AP execution disabled.");
    }

'@
$regAnchor = '        shell.Register("SMP", new ShellCommand'
$methodAnchor = '    private static void Write(string value)'
if (-not $s.Contains($regAnchor) -or -not $s.Contains($methodAnchor)) { throw 'SMP command injection anchors missing.' }
$s = $s.Replace($regAnchor, $reg.Replace("`n",$nl) + $nl + $regAnchor)
$s = $s.Replace($methodAnchor, $method.Replace("`n",$nl) + $methodAnchor)
[IO.File]::WriteAllText($path,$s,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed smpdispatch107 native breakpoint record diagnostic.'
