#Requires -Version 5.1
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) { $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
$path = Join-Path $Repository 'examples\DevKernel\Commands\SmpCommands.cs'
$s = [IO.File]::ReadAllText($path)
$marker = '    private static void ParkContext110()'
if ($s.Contains($marker) -and $s.Contains('Name = "smpgcboundary"')) { Write-Host '[SMP] smpgcboundary110 already installed.'; exit 0 }
if ($s.Contains($marker) -or $s.Contains('Name = "smpgcboundary"')) { throw 'Partial smpgcboundary110 installation' }
$methodAnchor = '    private static void Write(string value)'
$regAnchor = '        shell.Register("SMP", new ShellCommand'
if (-not $s.Contains($methodAnchor) -or -not $s.Contains($regAnchor)) { throw 'SMP command anchors missing' }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
$reg = @'
        shell.Register("SMP", new ShellCommand
        {
            Name = "smpgcboundary",
            Usage = "smpgcboundary",
            Description = "Verify AP native park-stack rendezvous; does not start managed GC",
            Execute = static (context, args) => ParkContext110(),
        });
'@
$method = @'
    /// <summary>Opt-in native AP stack snapshot at a park boundary; not a GC safepoint.</summary>
    private static void ParkContext110()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        if (count < 2u || count > 64u || bsp >= count ||
            SmpHardwareDiagnostics.OnlineCount != count)
        {
            Write("[SMP GC BOUNDARY] FAIL: incomplete native AP topology.");
            return;
        }
        ulong epoch = SmpHardwareDiagnostics.BeginNativePark();
        if (epoch == 0uL)
        {
            Write("[SMP GC BOUNDARY] FAIL: APs busy or native park gate unavailable.");
            return;
        }
        uint passed = 0u;
        bool releaseSucceeded = false;
        try
        {
            TimerManager.Wait(ProbeWaitMs);
            for (uint cpu = 0u; cpu < count; cpu++)
            {
                if (cpu == bsp)
                {
                    continue;
                }
                uint logical = cpu < bsp ? cpu + 1u : cpu;
                bool arrived = SmpHardwareDiagnostics.NativeParkArrived(cpu) == epoch;
                bool context = SmpGsDiagnostics.ParkState110(logical) == 1u &&
                    SmpGsDiagnostics.ParkEntered110(logical) == epoch &&
                    SmpGsDiagnostics.ParkExited110(logical) == 0uL &&
                    SmpGsDiagnostics.ParkStack110(logical) != 0uL &&
                    !SmpGsDiagnostics.ManagedApEntryAllowed108(logical);
                bool ok = arrived && context;
                if (ok)
                {
                    passed++;
                }
                Write("[SMP GC BOUNDARY] " + (ok ? "PASS" : "FAIL") +
                    " CPU=" + cpu + " epoch=" + epoch + " stack=" +
                    SmpGsDiagnostics.ParkStack110(logical));
            }
        }
        finally
        {
            releaseSucceeded = SmpHardwareDiagnostics.EndNativePark(epoch);
        }
        TimerManager.Wait(ProbeWaitMs);
        uint resumed = 0u;
        for (uint cpu = 0u; cpu < count; cpu++)
        {
            if (cpu == bsp)
            {
                continue;
            }
            uint logical = cpu < bsp ? cpu + 1u : cpu;
            if (SmpGsDiagnostics.ParkState110(logical) == 2u &&
                SmpGsDiagnostics.ParkExited110(logical) == epoch)
            {
                resumed++;
            }
        }
        uint expected = count - 1u;
        bool success = passed == expected && resumed == expected && releaseSucceeded;
        Write("[SMP GC BOUNDARY] " + (success ? "PASS" : "FAIL") +
            " AP native park/resume context=" + passed + "/" + expected +
            " resumed=" + resumed + "/" + expected);
        Write("[SMP GC BOUNDARY] Native only: managed GC root scanning and AP attachment DISABLED.");
    }

'@
$s = $s.Replace($regAnchor, $reg.Replace("`n",$nl) + $nl + $regAnchor)
$s = $s.Replace($methodAnchor, $method.Replace("`n",$nl) + $methodAnchor)
[IO.File]::WriteAllText($path,$s,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed smpgcboundary AP native park/resume test110.'
