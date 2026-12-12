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
if (-not (Test-Path -LiteralPath $path)) { throw "Missing $path" }
$s = [IO.File]::ReadAllText($path)
$startMarker = '    private static void ExceptionFrame105()'
$endMarker = '    private static void Write(string value)'
$start = $s.IndexOf($startMarker, [StringComparison]::Ordinal)
if ($start -lt 0) { throw 'smpframe105 method missing after prerequisite patch.' }
$end = $s.IndexOf($endMarker, $start, [StringComparison]::Ordinal)
if ($end -lt 0) { throw 'smpframe105 method boundary missing.' }
$part = $s.Substring($start, $end - $start)
$nl = if ($part.Contains("`r`n")) { "`r`n" } else { "`n" }
$changes = 0
$replacements = @(
    @('            if (cpu == bsp) continue;', @'
            if (cpu == bsp)
            {
                continue;
            }
'@),
    @(@'
            for (uint other = 0u; other < cpu; other++)
                if (other != bsp && SmpHardwareDiagnostics.ApicId(other) == apic)
                {
                    Write("[SMP FRAME] BLOCKED duplicate APIC ID.");
                    return;
                }
'@, @'
            for (uint other = 0u; other < cpu; other++)
            {
                if (other != bsp && SmpHardwareDiagnostics.ApicId(other) == apic)
                {
                    Write("[SMP FRAME] BLOCKED duplicate APIC ID.");
                    return;
                }
            }
'@),
    @('            if (ok) passed++;', @'
            if (ok)
            {
                passed++;
            }
'@)
)
foreach ($pair in $replacements)
{
    $old = [string]$pair[0]
    $new = [string]$pair[1]
    # Normalize newline conventions for Windows PowerShell-generated sources.
    $old = $old.Replace("`n", $nl)
    $new = $new.Replace("`n", $nl)
    if ($part.Contains($old))
    {
        $part = $part.Replace($old, $new)
        $changes++
    }
}
# Explicitly refuse the build when any old unbraced construction survives.
if ($part.Contains('if (cpu == bsp) continue;') -or
    $part.Contains('if (ok) passed++;') -or
    $part.Contains('for (uint other = 0u; other < cpu; other++)' + $nl + '                if ('))
{
    throw 'smpframe105 unbraced code remains; cannot certify IDE0011 repair.'
}
if (-not $part.Contains('for (uint other = 0u; other < cpu; other++)' + $nl + '            {') -or
    -not $part.Contains('                passed++;'))
{
    throw 'smpframe105 source layout unexpected; refusing blind replacement.'
}
if ($changes -ne 0)
{
    $s = $s.Substring(0,$start) + $part + $s.Substring($end)
    [IO.File]::WriteAllText($path,$s,[Text.UTF8Encoding]::new($false))
    Write-Host "[SMP] Repaired smpframe105 IDE0011 braces ($changes source patterns)."
}
else
{
    Write-Host '[SMP] smpframe105 brace repair already applied.'
}
