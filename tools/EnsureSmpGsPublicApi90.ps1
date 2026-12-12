#Requires -Version 5.1
# The public diagnostic added in 0.0.88 must be tracked by Cosmos's RS0016
# public API analyzer. Do not disable or suppress the analyzer.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$api = Join-Path $root 'src\Cosmos.Kernel.System\PublicAPI.Unshipped.txt'
if (-not (Test-Path -LiteralPath $api -PathType Leaf)) {
    throw "Missing Cosmos PublicAPI.Unshipped.txt: $api"
}
$required = @(
    'Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics',
    'static Cosmos.Kernel.System.Diagnostics.SmpGsDiagnostics.Status(uint logicalCpu) -> uint'
)
# Get the existing file as UTF-8, preserving any BOM and line endings.
$bytes = [IO.File]::ReadAllBytes($api)
$hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191)
$start = if ($hasBom) { 3 } else { 0 }
$encoding = [Text.UTF8Encoding]::new($false, $true)
$original = $encoding.GetString($bytes, $start, $bytes.Length - $start)
$lines = @($original -split '\r?\n')
$missing = @($required | Where-Object { $lines -cnotcontains $_ })
if ($missing.Count -eq 0) {
    Write-Host '[SMP] GS public API declarations already present.' -ForegroundColor DarkGreen
    exit 0
}
$lineEnding = if ($original.Contains("`r`n")) { "`r`n" } else { "`n" }
$prefix = if ($original.Length -eq 0 -or $original.EndsWith("`n")) { '' } else { $lineEnding }
$updated = $original + $prefix + (($missing | ForEach-Object { [string]$_ }) -join $lineEnding) + $lineEnding
# Atomic replacement avoids leaving a half-written analyzer contract.
$temp = $api + '.cosmos-smp90.tmp'
try {
    [IO.File]::WriteAllText($temp, $updated, [Text.UTF8Encoding]::new($hasBom))
    # Byte-preserving original backup. It can be restored without git.
    $backup = $api + '.cosmos-smp90.bak'
    if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) {
        [IO.File]::WriteAllBytes($backup, $bytes)
    }
    Move-Item -LiteralPath $temp -Destination $api -Force
} finally {
    if (Test-Path -LiteralPath $temp -PathType Leaf) { Remove-Item -LiteralPath $temp -Force }
}
Write-Host ('[SMP] Registered ' + $missing.Count + ' GS public API declaration(s).') -ForegroundColor Green
