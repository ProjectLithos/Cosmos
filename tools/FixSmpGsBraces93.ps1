#Requires -Version 5.1
# Repair only the two one-line 'if' statements emitted by ApplySmpGs88.
# Does not change kernel logic, and fails if the expected code is not found.
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) {
    $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}
$path = Join-Path $Repository 'examples\DevKernel\Commands\SmpCommands.cs'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing SMP command source: $path" }
$source = [IO.File]::ReadAllText($path)
if (-not $source.Contains('private static void VerifyGsBinding()')) {
    throw 'smpgs command is missing; refusing to modify unrelated SMP code.'
}
$start = $source.IndexOf('    private static void VerifyGsBinding()')
$end = $source.IndexOf('    private static void Write(string value)', $start)
if ($end -lt 0) { throw 'Cannot locate the end of VerifyGsBinding().' }
$head = $source.Substring(0, $start)
$method = $source.Substring($start, $end - $start)
$tail = $source.Substring($end)
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$first = '            if (source == bsp) continue;'
$second = '            if (ok) passed++;'
$firstReplacement = '            if (source == bsp)' + $nl + '            {' + $nl + '                continue;' + $nl + '            }'
$secondReplacement = '            if (ok)' + $nl + '            {' + $nl + '                passed++;' + $nl + '            }'
if ($method.Contains($first)) { $method = $method.Replace($first, $firstReplacement) }
if ($method.Contains($second)) { $method = $method.Replace($second, $secondReplacement) }
if ($method.Contains($first) -or $method.Contains($second)) { throw 'IDE0011 fix incomplete.' }
# Ensure the expected branch actions still exist before reporting success.
if (-not $method.Contains('                continue;') -or -not $method.Contains('                passed++;')) {
    throw 'GS branch layout differs from the expected pattern; no write performed.'
}
$updated = $head + $method + $tail
if ($updated -cne $source) {
    [IO.File]::WriteAllText($path, $updated, [Text.UTF8Encoding]::new($false))
    Write-Host '[SMP] IDE0011 repaired in smpgs command (two braces).' -ForegroundColor Green
} else {
    Write-Host '[SMP] smpgs braces already correct.' -ForegroundColor Green
}
