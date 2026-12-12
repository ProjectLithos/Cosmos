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
$marker = '    private static void NativeThreadContext109()'
$regname = 'Name = "smpattach"'
if ($s.Contains($marker) -and $s.Contains($regname))
{
    Write-Host '[SMP] smpattach command109 already installed.'
    exit 0
}
if ($s.Contains($marker) -or $s.Contains($regname)) { throw 'Partial smpattach109 installation' }
if (-not $s.Contains('private static void ManagedHandoff108()')) { throw 'Missing smpmanaged108 prerequisite' }
$methodAnchor = '    private static void Write(string value)'
$regAnchor = '        shell.Register("SMP", new ShellCommand'
if (-not $s.Contains($methodAnchor) -or -not $s.Contains($regAnchor)) { throw 'Missing SMP command anchors' }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
$reg = @'
        shell.Register("SMP", new ShellCommand
        {
            Name = "smpattach",
            Usage = "smpattach",
            Description = "Verify AP-owned native thread contexts; managed attachment remains disabled",
            Execute = static (context, args) => NativeThreadContext109(),
        });
'@
$method = @'
    /// <summary>
    /// Validate native AP-owned thread-context snapshots. Not a managed thread attach.
    /// </summary>
    private static void NativeThreadContext109()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        if (count == 0u || count > 64u || bsp >= count ||
            SmpHardwareDiagnostics.OnlineCount != count)
        {
            Write("[SMP ATTACH] FAIL incomplete processor topology.");
            return;
        }
        if (count == 1u)
        {
            Write("[SMP ATTACH] SKIP no APs.");
            return;
        }
        uint passed = 0u;
        ulong[] seen = new ulong[count];
        for (uint cpu = 0u; cpu < count; cpu++)
        {
            if (cpu == bsp)
            {
                continue;
            }
            uint logical = cpu < bsp ? cpu + 1u : cpu;
            uint state = SmpGsDiagnostics.ApThreadContextState109(logical);
            ulong stack = SmpGsDiagnostics.ApThreadStack109(logical);
            ulong gs = SmpGsDiagnostics.ApThreadGs109(logical);
            uint apic = SmpGsDiagnostics.ApThreadApic109(logical);
            bool unique = stack != 0uL;
            for (uint prior = 0u; prior < count; prior++)
            {
                if (seen[prior] != 0uL && seen[prior] == stack)
                {
                    unique = false;
                }
            }
            seen[cpu] = stack;
            bool blocked = !SmpGsDiagnostics.ManagedApEntryAllowed108(logical);
            bool ok = state == 1u && unique && gs != 0uL &&
                apic == SmpHardwareDiagnostics.ApicId(cpu) &&
                SmpGsDiagnostics.ManagedHandoffPreflight108(logical) == 1u && blocked;
            if (ok)
            {
                passed++;
            }
            Write("[SMP ATTACH] " + (ok ? "PASS" : "FAIL") +
                " CPU=" + cpu + " native stack=" + stack + " GS=" + gs +
                " APIC=" + apic + " managed entry BLOCKED=" + blocked);
        }
        uint expected = count - 1u;
        Write("[SMP ATTACH] " + (passed == expected ? "PASS" : "FAIL") +
            " AP native thread-context snapshots=" + passed + "/" + expected);
        Write("[SMP ATTACH] Managed thread attachment and GC safepoints are NOT installed.");
    }

'@
$index = $s.IndexOf($regAnchor, [StringComparison]::Ordinal)
$s = $s.Insert($index, $reg.Replace("`n", $nl) + $nl)
$s = $s.Replace($methodAnchor, $method.Replace("`n", $nl) + $methodAnchor)
[IO.File]::WriteAllText($path, $s, [Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed smpattach native context diagnostic109.'
