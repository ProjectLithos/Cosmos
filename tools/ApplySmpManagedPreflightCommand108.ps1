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
$methodMarker = '    private static void ManagedHandoff108()'
$registration = 'Name = "smpmanaged"'
if ($s.Contains($methodMarker) -and $s.Contains($registration))
{
    Write-Host '[SMP] smpmanaged command already installed.'
    exit 0
}
if ($s.Contains($methodMarker) -or $s.Contains($registration)) { throw 'Partial smpmanaged108 installation' }
if (-not $s.Contains('private static void ExceptionRecord107()')) { throw 'smpdispatch107 prerequisite missing' }
$nl = if ($s.Contains("`r`n")) { "`r`n" } else { "`n" }
$reg = @'
        shell.Register("SMP", new ShellCommand
        {
            Name = "smpmanaged",
            Usage = "smpmanaged",
            Description = "Inspect native AP handoff ownership and managed-runtime entry gates",
            Execute = static (context, args) => ManagedHandoff108(),
        });
'@
$method = @'
    /// <summary>
    /// AP-owned native preflight only. Does not start managed AP threads.
    /// A successful preflight is not sufficient for NativeAOT runtime entry.
    /// </summary>
    private static void ManagedHandoff108()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        if (count == 0u || count > 64u || bsp >= count ||
            SmpHardwareDiagnostics.OnlineCount != count)
        {
            Write("[SMP MANAGED] FAIL incomplete processor topology.");
            return;
        }
        if (count == 1u)
        {
            Write("[SMP MANAGED] SKIP no secondary processors; BSP is managed.");
            return;
        }
        uint passed = 0u;
        for (uint cpu = 0u; cpu < count; cpu++)
        {
            if (cpu == bsp)
            {
                continue;
            }
            uint logical = cpu < bsp ? cpu + 1u : cpu;
            uint state = SmpGsDiagnostics.ManagedHandoffPreflight108(logical);
            bool blocked = !SmpGsDiagnostics.ManagedApEntryAllowed108(logical);
            bool ok = state == 1u && blocked &&
                SmpGsDiagnostics.Status(cpu) == 1u &&
                SmpGsDiagnostics.TssStatus(cpu) == 1u;
            if (ok)
            {
                passed++;
            }
            Write("[SMP MANAGED] " + (ok ? "PASS" : "FAIL") +
                " CPU=" + cpu + " logical=" + logical +
                " native preflight=" + state + " managed entry BLOCKED=" + blocked);
        }
        uint expected = count - 1u;
        Write("[SMP MANAGED] " + (passed == expected ? "PASS" : "FAIL") +
            " AP native handoff preflight=" + passed + "/" + expected);
        Write("[SMP MANAGED] Managed AP threads remain BLOCKED: runtime attach, GC rendezvous and scheduler integration required.");
    }

'@
$regAnchor = '        shell.Register("SMP", new ShellCommand'
$methodAnchor = '    private static void Write(string value)'
if (-not $s.Contains($regAnchor) -or -not $s.Contains($methodAnchor)) { throw 'SMP command insertion anchors missing' }
$s = $s.Replace($regAnchor,$reg.Replace("`n",$nl)+$nl+$regAnchor)
$s = $s.Replace($methodAnchor,$method.Replace("`n",$nl)+$methodAnchor)
[IO.File]::WriteAllText($path,$s,[Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Installed smpmanaged108 AP-owned preflight diagnostic.'
