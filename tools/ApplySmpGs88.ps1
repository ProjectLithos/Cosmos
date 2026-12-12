#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$path = Join-Path $root 'examples\\DevKernel\\Commands\\SmpCommands.cs'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing SMP shell source: $path" }
$source = [IO.File]::ReadAllText($path)
if ($source.Contains('Name = "smpgs"') -and $source.Contains('private static void VerifyGsBinding()')) {
    & (Join-Path $PSScriptRoot 'FixSmpGsBraces93.ps1') -Repository $root
    Write-Host '[SMP] GS command already integrated.'
    exit 0
}
if ($source.Contains('Name = "smpgs"') -or $source.Contains('private static void VerifyGsBinding()')) {
    throw 'Partially integrated GS diagnostics; not overwriting code.'
}
$anchor = '        shell.Register("SMP", new ShellCommand'
$methodAnchor = '    private static void Write(string value)'
if (-not $source.Contains($anchor) -or -not $source.Contains($methodAnchor)) {
    throw 'SMP shell layout changed; refusing automatic integration.'
}
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$registration = @'
        shell.Register("SMP", new ShellCommand
        {
            Name = "smpgs",
            Usage = "smpgs",
            Description = "Verify AP CPU-local GS-relative memory reads",
            Execute = static (context, args) => VerifyGsBinding(),
        });
'@
$method = @'
    private static void VerifyGsBinding()
    {
        uint count = SmpHardwareDiagnostics.DiscoveredCount;
        uint bsp = SmpHardwareDiagnostics.BootstrapCpuIndex;
        uint tested = 0;
        uint passed = 0;
        for (uint source = 0; source < count; ++source)
        {
            if (source == bsp)
            {
                continue;
            }
            uint logical = source < bsp ? source + 1u : source;
            uint state = SmpGsDiagnostics.Status(logical);
            bool online = SmpHardwareDiagnostics.HasStarted(source);
            bool ok = online && state == 1u;
            tested++;
            if (ok)
            {
                passed++;
            }
            Write("[SMP GS] " + (ok ? "PASS" : "FAIL") + " logical=" + logical
                + " APIC=" + SmpHardwareDiagnostics.ApicId(source)
                + " native online=" + online + " GS status=" + state);
        }
        if (tested == 0u)
        {
            Write("[SMP GS] SKIP: no application processors detected; BSP GS untouched.");
        }
        else
        {
            Write("[SMP GS] " + (passed == tested ? "PASS" : "FAIL")
                + " verified=" + passed + "/" + tested
                + "; managed AP execution remains DISABLED.");
        }
    }

'@
$updated = $source.Replace($anchor, $registration.TrimEnd().Replace("`n", $nl) + $nl + $anchor)
$updated = $updated.Replace($methodAnchor, $method.Replace("`n", $nl) + $methodAnchor)
if ($updated -ceq $source) { throw 'SMP GS patch produced no change.' }
[IO.File]::WriteAllText($path, $updated, [Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Added smpgs command to DevKernel.' -ForegroundColor Green
