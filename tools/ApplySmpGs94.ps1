#Requires -Version 5.1
# Move the GS binding attempt from one-shot AP startup into the native AP loop.
# This permits retry after the BSP publishes the per-CPU table. Managed AP
# execution remains disabled. Refuse unfamiliar/partially edited sources.
[CmdletBinding()]
param([string]$Repository = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Repository)) {
    $Repository = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}
$path = Join-Path $Repository 'src\Cosmos.Kernel\Bootstrap\smp.c'
if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing smp.c: $path" }
$source = [IO.File]::ReadAllText($path)
$call = '        (void)__cosmos_runtime_install_ap_gs(index);'
$once = '    uint64_t observed_epoch = 0;'
$loopStart = '    for (;;)'
$expectedOld = $once + "`n" + $call + "`n" + $loopStart
$expectedOldCr = $once + "`r`n" + $call + "`r`n" + $loopStart
$alreadyNew = $once + "`n" + $loopStart + "`n    {`n" + $call
$alreadyNewCr = $once + "`r`n" + $loopStart + "`r`n    {`r`n" + $call
if ($source.Contains($alreadyNew) -or $source.Contains($alreadyNewCr)) {
    Write-Host '[SMP] AP GS retry is already inside the native worker loop.' -ForegroundColor Green
    exit 0
}
if (-not $source.Contains($expectedOld) -and -not $source.Contains($expectedOldCr)) {
    throw 'Expected one-shot AP GS call not found; refusing uncertain edit.'
}
$nl = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
$old = $once + $nl + $call + $nl + $loopStart + $nl + '    {'
$new = $once + $nl + $loopStart + $nl + '    {' + $nl + $call
if (-not $source.Contains($old)) { throw 'AP loop layout changed; refusing uncertain edit.' }
$replacement = $source.Replace($old, $new)
if ($replacement -eq $source) { throw 'AP GS patch produced no change.' }
$backup = $path + '.pre-gs94.bak'
if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) {
    [IO.File]::Copy($path, $backup)
}
[IO.File]::WriteAllText($path, $replacement, [Text.UTF8Encoding]::new($false))
Write-Host '[SMP] Native AP GS binding now retries from the worker loop after BSP publication.' -ForegroundColor Green
